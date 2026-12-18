import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';

class DriverLocationRecord {
  final String driverId;
  final String driverName;
  final double lat;
  final double lng;
  final double heading;
  final double speed;
  final bool isOnline;
  final String? activeOrderId;
  final DateTime updatedAt;

  const DriverLocationRecord({
    required this.driverId,
    required this.driverName,
    required this.lat,
    required this.lng,
    this.heading = 0,
    this.speed = 0,
    this.isOnline = true,
    this.activeOrderId,
    required this.updatedAt,
  });

  String? get primaryOrderId {
    final raw = activeOrderId?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw.split('|').first.trim();
  }

  bool get hasSyncedRoute => syncedRouteOrderIds.isNotEmpty;

  bool get isOptimizedRoute {
    final raw = activeOrderId ?? '';
    return !raw.contains('|orig:');
  }

  List<String> get syncedRouteOrderIds {
    final raw = activeOrderId?.trim();
    if (raw == null || !raw.contains('|')) return const [];
    final idx = raw.indexOf('|');
    final meta = raw.substring(idx + 1);
    final colonIdx = meta.indexOf(':');
    if (colonIdx == -1) return const [];
    return meta
        .substring(colonIdx + 1)
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  factory DriverLocationRecord.fromJson(Map<String, dynamic> json) {
    return DriverLocationRecord(
      driverId: (json['driver_id'] ?? '').toString(),
      driverName: (json['driver_name'] ?? '').toString(),
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      heading: (json['heading'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as num?)?.toDouble() ?? 0.0,
      isOnline: json['is_online'] == true,
      activeOrderId: json['active_order_id']?.toString(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
    );
  }
}

class RouteEtaEstimate {
  final double distanceMeters;
  final int durationMinutes;
  final List<List<double>> polylinePoints;
  final bool isMapboxRoadRoute;

  const RouteEtaEstimate({
    required this.distanceMeters,
    required this.durationMinutes,
    this.polylinePoints = const [],
    this.isMapboxRoadRoute = false,
  });

  String get formattedDistance {
    if (distanceMeters < 1000) {
      return '${distanceMeters.round()} m';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km';
  }
}

class DriverLocationService {
  DriverLocationService._();
  static final DriverLocationService instance = DriverLocationService._();

  final Map<String, ({DateTime fetchedAt, RouteEtaEstimate estimate})>
  _etaCache = {};
  String? lastError;

  static String formatAge(DateTime updatedAt) {
    final secs = DateTime.now().difference(updatedAt).inSeconds;
    if (secs <= 3) return 'Just now';
    if (secs < 60) return '${secs}s ago';
    final mins = secs ~/ 60;
    if (mins < 60) return '${mins}m ago';
    return '${mins ~/ 60}h ago';
  }

  Stream<List<DriverLocationRecord>> watchAllDriverLocations() {
    if (!AppConstants.isSupabaseConfigured) {
      return const Stream.empty();
    }
    return Supabase.instance.client
        .from('driver_locations')
        .stream(primaryKey: ['driver_id'])
        .map((rows) {
          lastError = null;
          return rows.map(DriverLocationRecord.fromJson).toList();
        });
  }

  Future<List<DriverLocationRecord>> fetchAllDriverLocations() async {
    if (!AppConstants.isSupabaseConfigured) return [];
    try {
      final rows = await Supabase.instance.client
          .from('driver_locations')
          .select();
      lastError = null;
      return (rows as List)
          .map((e) => DriverLocationRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      lastError = e.toString();
      return [];
    }
  }

  static DriverLocationRecord? findForOrder(
    Map<String, DriverLocationRecord> drivers, {
    String? driverId,
    String? driverName,
    String? orderId,
  }) {
    if (drivers.isEmpty) return null;
    if (driverId != null &&
        driverId.isNotEmpty &&
        drivers.containsKey(driverId)) {
      final rec = drivers[driverId]!;
      if (rec.lat != 0 && rec.lng != 0) return rec;
    }
    if (orderId != null && orderId.isNotEmpty) {
      for (final d in drivers.values) {
        if ((d.primaryOrderId == orderId ||
                d.syncedRouteOrderIds.contains(orderId)) &&
            d.lat != 0 &&
            d.lng != 0) {
          return d;
        }
      }
    }
    final normalizedName = (driverName ?? '').trim().toLowerCase();
    if (normalizedName.isNotEmpty) {
      for (final d in drivers.values) {
        if (d.driverName.trim().toLowerCase() == normalizedName &&
            d.lat != 0 &&
            d.lng != 0) {
          return d;
        }
      }
    }
    return null;
  }

  static double haversineMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadius = 6371000.0;
    final dLat = (lat2 - lat1) * pi / 180.0;
    final dLng = (lng2 - lng1) * pi / 180.0;
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180.0) *
            cos(lat2 * pi / 180.0) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadius * c;
  }

  Future<RouteEtaEstimate> computeRouteEta({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  }) async {
    final straightMeters = haversineMeters(fromLat, fromLng, toLat, toLng);
    final fallbackMins = max(1, (straightMeters / 400.0).ceil());
    final fallback = RouteEtaEstimate(
      distanceMeters: straightMeters,
      durationMinutes: fallbackMins,
      polylinePoints: [
        [fromLat, fromLng],
        [toLat, toLng],
      ],
      isMapboxRoadRoute: false,
    );

    final token = AppConstants.mapboxAccessToken;
    if (token.isEmpty) return fallback;

    final cacheKey =
        '${fromLat.toStringAsFixed(3)},${fromLng.toStringAsFixed(3)}->${toLat.toStringAsFixed(3)},${toLng.toStringAsFixed(3)}';
    final cached = _etaCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt).inSeconds < 18) {
      return cached.estimate;
    }

    try {
      final url =
          'https://api.mapbox.com/directions/v5/mapbox/driving/$fromLng,$fromLat;$toLng,$toLat?geometries=geojson&overview=full&access_token=$token';
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>? ?? [];
        if (routes.isNotEmpty) {
          final r = routes.first as Map<String, dynamic>;
          final dist = (r['distance'] as num?)?.toDouble() ?? straightMeters;
          final durSec =
              (r['duration'] as num?)?.toDouble() ?? (fallbackMins * 60);
          final mins = max(1, (durSec / 60.0).ceil());
          final coords =
              (r['geometry']?['coordinates'] as List<dynamic>? ?? []);
          final pts = coords
              .map(
                (c) => [
                  ((c as List)[1] as num).toDouble(),
                  (c[0] as num).toDouble(),
                ],
              )
              .toList();
          final est = RouteEtaEstimate(
            distanceMeters: dist,
            durationMinutes: mins,
            polylinePoints: pts.isNotEmpty ? pts : fallback.polylinePoints,
            isMapboxRoadRoute: true,
          );
          _etaCache[cacheKey] = (fetchedAt: DateTime.now(), estimate: est);
          return est;
        }
      }
    } catch (_) {}

    return fallback;
  }
}
