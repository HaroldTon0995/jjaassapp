import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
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

  /// Encodes focused order ID + active route mode + ordered stop IDs into a
  /// backward-compatible string stored in `driver_locations.active_order_id`.
  static String? encodeActiveRoute({
    String? focusedOrderId,
    List<String> orderedOrderIds = const [],
    bool isOptimized = true,
  }) {
    final cleanIds = orderedOrderIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final primary = (focusedOrderId != null && focusedOrderId.trim().isNotEmpty)
        ? focusedOrderId.trim()
        : (cleanIds.isNotEmpty ? cleanIds.first : null);
    if (primary == null) return null;
    if (cleanIds.isEmpty) return primary;
    final mode = isOptimized ? 'opt' : 'orig';
    return '$primary|$mode:${cleanIds.join(',')}';
  }

  String? get primaryOrderId {
    final raw = activeOrderId?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw.split('|').first.trim();
  }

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
      return '${distanceMeters.round()} m away';
    }
    return '${(distanceMeters / 1000).toStringAsFixed(1)} km away';
  }

  String get formattedEta {
    if (distanceMeters <= 150) {
      return 'Arriving now (< 1 min)';
    }
    if (durationMinutes <= 1) {
      return 'Arriving in ~1 min';
    }
    return 'Arriving in ~$durationMinutes mins';
  }
}

class DriverLocationService {
  DriverLocationService._();
  static final DriverLocationService instance = DriverLocationService._();

  StreamSubscription<Position>? _positionSub;
  Timer? _heartbeatTimer;
  String? _broadcastDriverId;
  String _broadcastDriverName = '';
  String? _activeOrderId;
  DateTime? _lastUpsertAt;
  DateTime? _lastGpsFixAt;
  Position? _lastPosition;
  bool _isStarting = false;

  // Mapbox Directions cache to avoid excessive API calls
  final Map<String, ({DateTime fetchedAt, RouteEtaEstimate estimate})>
  _etaCache = {};

  final ValueNotifier<({bool ok, String message})?> broadcastStatusNotifier =
      ValueNotifier<({bool ok, String message})?>(null);

  bool get isBroadcasting => _positionSub != null && _broadcastDriverId != null;
  Position? get lastPosition => _lastPosition;

  Future<void> startBroadcasting({
    required String driverId,
    required String driverName,
    String? activeOrderId,
  }) async {
    if (driverId.isEmpty || _isStarting) return;
    _broadcastDriverName = driverName;
    _activeOrderId = activeOrderId;

    if (_broadcastDriverId == driverId && _positionSub != null) {
      if (_lastPosition != null) {
        await _upsertPosition(_lastPosition!, isOnline: true, force: true);
      }
      return;
    }

    _isStarting = true;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      await stopBroadcasting(markOffline: false);
      final authUid = Supabase.instance.client.auth.currentUser?.id;
      _broadcastDriverId = (authUid != null && authUid.isNotEmpty)
          ? authUid
          : driverId;
      _broadcastDriverName = driverName;
      _activeOrderId = activeOrderId;

      // Require a fresh, accurate GPS fix (ignore stale getLastKnownPosition and
      // coarse cell-tower fixes > 80m that often jump to distant hubs).
      try {
        final initial = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.best,
            timeLimit: Duration(seconds: 12),
          ),
        );
        if (_isAccurateFix(initial)) {
          _lastPosition = initial;
          _lastGpsFixAt = DateTime.now();
          await _upsertPosition(initial, isOnline: true, force: true);
        } else {
          broadcastStatusNotifier.value = (
            ok: false,
            message: 'Weak GPS (±${initial.accuracy.round()}m) — move outdoors',
          );
        }
      } catch (_) {
        broadcastStatusNotifier.value = (
          ok: false,
          message: 'Acquiring accurate GPS signal...',
        );
      }

      _positionSub =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.best,
              distanceFilter: 3,
            ),
          ).listen((pos) {
            if (!_isAccurateFix(pos)) {
              broadcastStatusNotifier.value = (
                ok: false,
                message: 'Weak GPS (±${pos.accuracy.round()}m)',
              );
              return;
            }
            if (!_isPlausibleFix(pos)) return;
            _lastPosition = pos;
            _lastGpsFixAt = DateTime.now();
            _upsertPosition(pos, isOnline: true);
          }, onError: (e) => debugPrint('Driver GPS stream error: $e'));

      _heartbeatTimer?.cancel();
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 8), (_) async {
        if (_broadcastDriverId == null) return;
        final stale = _lastGpsFixAt == null ||
            DateTime.now().difference(_lastGpsFixAt!).inSeconds >= 12;
        if (stale) {
          // Re-query the GPS sensor instead of re-stamping an old coordinate.
          try {
            final fresh = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.best,
                timeLimit: Duration(seconds: 8),
              ),
            );
            if (_isAccurateFix(fresh) && _isPlausibleFix(fresh)) {
              _lastPosition = fresh;
              _lastGpsFixAt = DateTime.now();
              await _upsertPosition(fresh, isOnline: true, force: true);
            } else {
              broadcastStatusNotifier.value = (
                ok: false,
                message: 'Weak GPS (±${fresh.accuracy.round()}m)',
              );
            }
          } catch (_) {
            broadcastStatusNotifier.value = (
              ok: false,
              message: 'GPS signal stale — retrying...',
            );
          }
          return;
        }
        if (_lastPosition != null && _isAccurateFix(_lastPosition!)) {
          await _upsertPosition(_lastPosition!, isOnline: true, force: true);
        }
      });
    } finally {
      _isStarting = false;
    }
  }

  static bool _isAccurateFix(Position pos) =>
      pos.accuracy <= 0 || pos.accuracy <= 80.0;

  bool _isPlausibleFix(Position pos) {
    final prev = _lastPosition;
    final prevAt = _lastGpsFixAt;
    if (prev == null || prevAt == null) return true;
    final secs = DateTime.now().difference(prevAt).inSeconds;
    if (secs <= 0 || secs > 5) return true;
    final meters = Geolocator.distanceBetween(
      prev.latitude,
      prev.longitude,
      pos.latitude,
      pos.longitude,
    );
    // Reject impossible cell-tower teleports (> 500m in <= 5s with worse accuracy)
    if (meters > 500 && pos.accuracy >= prev.accuracy) {
      return false;
    }
    return true;
  }

  void reportPosition(Position pos, {String? activeOrderId}) {
    if (!_isAccurateFix(pos) || !_isPlausibleFix(pos)) return;
    _lastPosition = pos;
    _lastGpsFixAt = DateTime.now();
    if (activeOrderId != null && activeOrderId.isNotEmpty) {
      _activeOrderId = activeOrderId;
    }
    if (_broadcastDriverId == null) {
      final authUser = Supabase.instance.client.auth.currentUser;
      if (authUser != null) {
        _broadcastDriverId = authUser.id;
        final metaName = (authUser.userMetadata?['name'] ??
                authUser.userMetadata?['full_name'] ??
                '')
            .toString();
        if (_broadcastDriverName.isEmpty && metaName.isNotEmpty) {
          _broadcastDriverName = metaName;
        }
      }
    }
    if (_broadcastDriverId != null) {
      _upsertPosition(pos, isOnline: true);
    }
  }

  void updateActiveOrder(String? orderId) {
    if (_activeOrderId == orderId) return;
    _activeOrderId = orderId;
    if (_lastPosition != null && _broadcastDriverId != null) {
      _upsertPosition(_lastPosition!, isOnline: true, force: true);
    }
  }

  /// Syncs the driver's exact active multi-stop sequence (Optimized or Original)
  /// alongside live GPS telemetry so the Admin Fleet Map displays the exact same route.
  void updateActiveRoute({
    String? focusedOrderId,
    required List<String> orderedOrderIds,
    required bool isOptimized,
  }) {
    final encoded = DriverLocationRecord.encodeActiveRoute(
      focusedOrderId: focusedOrderId,
      orderedOrderIds: orderedOrderIds,
      isOptimized: isOptimized,
    );
    if (_activeOrderId == encoded) return;
    _activeOrderId = encoded;
    if (_lastPosition != null && _broadcastDriverId != null) {
      _upsertPosition(_lastPosition!, isOnline: true, force: true);
    }
  }

  Future<void> stopBroadcasting({bool markOffline = true}) async {
    final prevId = _broadcastDriverId;
    final prevPos = _lastPosition;
    await _positionSub?.cancel();
    _positionSub = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    if (markOffline && prevId != null && AppConstants.isSupabaseConfigured) {
      try {
        if (prevPos != null) {
          await Supabase.instance.client.from('driver_locations').upsert({
            'driver_id': prevId,
            'driver_name': _broadcastDriverName,
            'lat': prevPos.latitude,
            'lng': prevPos.longitude,
            'is_online': false,
            'active_order_id': null,
            'updated_at': prevPos.timestamp.toUtc().toIso8601String(),
          });
        } else {
          // Never overwrite a real stored location with Station HQ coordinates.
          await Supabase.instance.client
              .from('driver_locations')
              .update({
                'is_online': false,
                'active_order_id': null,
              })
              .eq('driver_id', prevId);
        }
      } catch (_) {}
    }
    _broadcastDriverId = null;
  }

  Future<void> _upsertPosition(
    Position pos, {
    required bool isOnline,
    bool force = false,
  }) async {
    if (_broadcastDriverId == null || !AppConstants.isSupabaseConfigured) {
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastUpsertAt != null &&
        now.difference(_lastUpsertAt!).inSeconds < 2) {
      return;
    }
    _lastUpsertAt = now;

    final fixTime = pos.timestamp.toUtc().toIso8601String();
    final accLabel = pos.accuracy > 0 ? ' (±${pos.accuracy.round()}m)' : '';
    try {
      await Supabase.instance.client.from('driver_locations').upsert({
        'driver_id': _broadcastDriverId,
        'driver_name': _broadcastDriverName,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'heading': pos.heading.isFinite ? pos.heading : 0.0,
        'speed': pos.speed.isFinite ? pos.speed : 0.0,
        'is_online': isOnline,
        'active_order_id': _activeOrderId,
        'updated_at': fixTime,
      });
      broadcastStatusNotifier.value = (
        ok: true,
        message: 'Live GPS$accLabel',
      );
    } catch (e) {
      debugPrint('driver_locations upsert skipped: $e');
      broadcastStatusNotifier.value = (
        ok: false,
        message: 'GPS Sync Error: ${e.toString().split('\n').first}',
      );
    }
  }

  Stream<DriverLocationRecord?> watchDriverLocation(String driverId) {
    if (!AppConstants.isSupabaseConfigured || driverId.isEmpty) {
      return const Stream.empty();
    }
    return Supabase.instance.client
        .from('driver_locations')
        .stream(primaryKey: ['driver_id'])
        .eq('driver_id', driverId)
        .map((rows) {
          if (rows.isEmpty) return null;
          return DriverLocationRecord.fromJson(rows.first);
        });
  }

  Future<DriverLocationRecord?> fetchDriverLocation(String driverId) async {
    if (!AppConstants.isSupabaseConfigured || driverId.isEmpty) return null;
    try {
      final row = await Supabase.instance.client
          .from('driver_locations')
          .select()
          .eq('driver_id', driverId)
          .maybeSingle();
      if (row == null) return null;
      return DriverLocationRecord.fromJson(row);
    } catch (_) {
      return null;
    }
  }

  Stream<List<DriverLocationRecord>> watchAllDriverLocations() {
    if (!AppConstants.isSupabaseConfigured) {
      return Stream<List<DriverLocationRecord>>.value(const []);
    }
    return Supabase.instance.client
        .from('driver_locations')
        .stream(primaryKey: ['driver_id'])
        .map((rows) => rows.map(DriverLocationRecord.fromJson).toList());
  }

  Future<List<DriverLocationRecord>> fetchAllDriverLocations() async {
    if (!AppConstants.isSupabaseConfigured) return const [];
    try {
      final rows = await Supabase.instance.client
          .from('driver_locations')
          .select();
      return (rows as List<dynamic>)
          .map((e) => DriverLocationRecord.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static DriverLocationRecord? findForOrder(
    Iterable<DriverLocationRecord> rows, {
    String? driverId,
    String? driverName,
    String? orderId,
  }) {
    final list = rows.toList();
    if (list.isEmpty) return null;

    final cleanId = (driverId ?? '').trim();
    if (cleanId.isNotEmpty) {
      for (final r in list) {
        if (r.driverId == cleanId) return r;
      }
    }

    final cleanOrderId = (orderId ?? '').trim();
    if (cleanOrderId.isNotEmpty) {
      for (final r in list) {
        if (r.primaryOrderId == cleanOrderId ||
            r.syncedRouteOrderIds.contains(cleanOrderId)) {
          return r;
        }
      }
    }

    final cleanName = (driverName ?? '').trim().toLowerCase();
    if (cleanName.isNotEmpty) {
      for (final r in list) {
        final rName = r.driverName.trim().toLowerCase();
        if (rName == cleanName ||
            (rName.isNotEmpty &&
                (rName.contains(cleanName) || cleanName.contains(rName)))) {
          return r;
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
    // ~24 km/h urban water-delivery rider speed fallback (~400 m/min)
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
