import 'dart:math';
import '../core/constants/app_constants.dart';
import '../models/order_model.dart';

class OptimizedRouteStop {
  final OrderModel order;
  final double lat;
  final double lng;
  final int stopNumber;
  final double legDistanceKm;
  final int legEtaMins;

  const OptimizedRouteStop({
    required this.order,
    required this.lat,
    required this.lng,
    required this.stopNumber,
    required this.legDistanceKm,
    required this.legEtaMins,
  });
}

class OptimizedRouteResult {
  final double startLat;
  final double startLng;
  final List<OptimizedRouteStop> stops;
  final List<OptimizedRouteStop> unoptimizedStops;
  final double unoptimizedDistanceKm;
  final double optimizedDistanceKm;
  final double distanceSavedKm;
  final double percentSaved;
  final int estimatedTotalMins;
  final int estimatedTimeSavedMins;
  final bool wasReordered;
  final bool twoOptImproved;

  const OptimizedRouteResult({
    required this.startLat,
    required this.startLng,
    required this.stops,
    required this.unoptimizedStops,
    required this.unoptimizedDistanceKm,
    required this.optimizedDistanceKm,
    required this.distanceSavedKm,
    required this.percentSaved,
    required this.estimatedTotalMins,
    required this.estimatedTimeSavedMins,
    required this.wasReordered,
    required this.twoOptImproved,
  });

  bool get hasSavings => distanceSavedKm >= 0.01;
}

/// Multi-stop delivery route optimizer using:
/// 1. Great-circle Haversine distance matrix from live start origin (Driver GPS or Station HQ)
/// 2. Nearest-Neighbor greedy TSP construction (open path from fixed origin)
/// 3. 2-Opt local search refinement to eliminate crossing route segments
class RouteOptimizerService {
  static const String algorithmLabel = 'Nearest-Neighbor + 2-Opt TSP';

  /// Great-circle Haversine distance in kilometers.
  static double haversineKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadiusKm = 6371.0;
    final double dLat = (lat2 - lat1) * pi / 180.0;
    final double dLng = (lng2 - lng1) * pi / 180.0;
    final double a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1 * pi / 180.0) *
            cos(lat2 * pi / 180.0) *
            sin(dLng / 2) *
            sin(dLng / 2);
    final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  /// Resolves deterministic coordinates for an order (uses pinned GPS when present).
  static ({double lat, double lng}) resolveOrderCoords(OrderModel order) {
    if (order.latitude != null && order.longitude != null) {
      return (lat: order.latitude!, lng: order.longitude!);
    }
    final cleanAddr = order.deliveryAddress.toLowerCase();
    final coordMatch = RegExp(
      r'\((?:gps:\s*)?(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\)',
      caseSensitive: false,
    ).firstMatch(cleanAddr);
    if (coordMatch != null) {
      final parsedLat = double.tryParse(coordMatch.group(1)!);
      final parsedLng = double.tryParse(coordMatch.group(2)!);
      if (parsedLat != null && parsedLng != null) {
        return (lat: parsedLat, lng: parsedLng);
      }
    }
    if (cleanAddr.contains('bacacay')) {
      return (lat: 13.2925, lng: 123.7917);
    }
    final int hash = order.deliveryAddress.hashCode;
    final double latOffset = ((hash % 40) - 20) / 1000.0;
    final double lngOffset = (((hash >> 4) % 40) - 20) / 1000.0;
    return (
      lat: AppConstants.stationLat + latOffset,
      lng: AppConstants.stationLng + lngOffset,
    );
  }

  static double _openPathDistanceKm(
    double startLat,
    double startLng,
    List<({OrderModel order, double lat, double lng})> seq,
  ) {
    if (seq.isEmpty) return 0.0;
    double total = 0.0;
    double curLat = startLat;
    double curLng = startLng;
    for (final stop in seq) {
      total += haversineKm(curLat, curLng, stop.lat, stop.lng);
      curLat = stop.lat;
      curLng = stop.lng;
    }
    return total;
  }

  static List<OptimizedRouteStop> _buildStopsWithMetrics(
    double startLat,
    double startLng,
    List<({OrderModel order, double lat, double lng})> seq,
  ) {
    final result = <OptimizedRouteStop>[];
    double curLat = startLat;
    double curLng = startLng;
    for (int i = 0; i < seq.length; i++) {
      final item = seq[i];
      final legKm = haversineKm(curLat, curLng, item.lat, item.lng);
      // Average urban/barangay motorcycle delivery speed (~20 km/h = 3 mins/km) + 4 min drop-off
      final legMins = max(2, (legKm * 3.0).round() + 4);
      result.add(
        OptimizedRouteStop(
          order: item.order,
          lat: item.lat,
          lng: item.lng,
          stopNumber: i + 1,
          legDistanceKm: legKm,
          legEtaMins: legMins,
        ),
      );
      curLat = item.lat;
      curLng = item.lng;
    }
    return result;
  }

  /// Runs Nearest-Neighbor + 2-Opt TSP refinement on [orders] starting from
  /// ([startLat], [startLng]). Always guarantees `optimizedDistanceKm <= unoptimizedDistanceKm`.
  static OptimizedRouteResult optimize({
    required List<OrderModel> orders,
    double? startLat,
    double? startLng,
  }) {
    final originLat = startLat ?? AppConstants.stationLat;
    final originLng = startLng ?? AppConstants.stationLng;

    if (orders.isEmpty) {
      return OptimizedRouteResult(
        startLat: originLat,
        startLng: originLng,
        stops: const [],
        unoptimizedStops: const [],
        unoptimizedDistanceKm: 0.0,
        optimizedDistanceKm: 0.0,
        distanceSavedKm: 0.0,
        percentSaved: 0.0,
        estimatedTotalMins: 0,
        estimatedTimeSavedMins: 0,
        wasReordered: false,
        twoOptImproved: false,
      );
    }

    final originalNodes = orders.map((o) {
      final c = resolveOrderCoords(o);
      return (order: o, lat: c.lat, lng: c.lng);
    }).toList();

    final unoptimizedDist = _openPathDistanceKm(
      originLat,
      originLng,
      originalNodes,
    );
    final unoptimizedStops = _buildStopsWithMetrics(
      originLat,
      originLng,
      originalNodes,
    );

    if (originalNodes.length <= 1) {
      final totalMins = unoptimizedStops.fold<int>(
        0,
        (sum, s) => sum + s.legEtaMins,
      );
      return OptimizedRouteResult(
        startLat: originLat,
        startLng: originLng,
        stops: unoptimizedStops,
        unoptimizedStops: unoptimizedStops,
        unoptimizedDistanceKm: unoptimizedDist,
        optimizedDistanceKm: unoptimizedDist,
        distanceSavedKm: 0.0,
        percentSaved: 0.0,
        estimatedTotalMins: totalMins,
        estimatedTimeSavedMins: 0,
        wasReordered: false,
        twoOptImproved: false,
      );
    }

    // Step 1: Nearest-Neighbor greedy construction from fixed origin
    final remaining = List<({OrderModel order, double lat, double lng})>.from(
      originalNodes,
    );
    final route = <({OrderModel order, double lat, double lng})>[];
    double curLat = originLat;
    double curLng = originLng;

    while (remaining.isNotEmpty) {
      int bestIdx = 0;
      double bestDist = double.infinity;
      for (int i = 0; i < remaining.length; i++) {
        final d = haversineKm(curLat, curLng, remaining[i].lat, remaining[i].lng);
        if (d < bestDist) {
          bestDist = d;
          bestIdx = i;
        }
      }
      final picked = remaining.removeAt(bestIdx);
      route.add(picked);
      curLat = picked.lat;
      curLng = picked.lng;
    }

    // Step 2: 2-Opt local search refinement for open-path TSP
    bool twoOptImproved = false;
    bool improved = true;
    int guard = 0;
    while (improved && guard < 100) {
      improved = false;
      guard++;
      final currentBestDist = _openPathDistanceKm(originLat, originLng, route);
      for (int i = 0; i < route.length - 1; i++) {
        for (int j = i + 1; j < route.length; j++) {
          final candidate = List<({OrderModel order, double lat, double lng})>.from(
            route,
          );
          // Reverse sub-segment [i..j]
          int left = i;
          int right = j;
          while (left < right) {
            final tmp = candidate[left];
            candidate[left] = candidate[right];
            candidate[right] = tmp;
            left++;
            right--;
          }
          final candidateDist = _openPathDistanceKm(
            originLat,
            originLng,
            candidate,
          );
          if (candidateDist + 1e-6 < currentBestDist) {
            route
              ..clear()
              ..addAll(candidate);
            improved = true;
            twoOptImproved = true;
            break;
          }
        }
        if (improved) break;
      }
    }

    // Step 3: Guarantee optimized route is never longer than original order
    var finalNodes = route;
    var finalDist = _openPathDistanceKm(originLat, originLng, finalNodes);
    if (finalDist >= unoptimizedDist - 1e-6) {
      finalNodes = originalNodes;
      finalDist = unoptimizedDist;
      twoOptImproved = false;
    }

    final optimizedStops = _buildStopsWithMetrics(
      originLat,
      originLng,
      finalNodes,
    );

    bool wasReordered = false;
    for (int i = 0; i < originalNodes.length; i++) {
      if (originalNodes[i].order.id != finalNodes[i].order.id) {
        wasReordered = true;
        break;
      }
    }

    final savedKm = max(0.0, unoptimizedDist - finalDist);
    final pctSaved = unoptimizedDist > 0.001
        ? (savedKm / unoptimizedDist) * 100.0
        : 0.0;
    final totalMins = optimizedStops.fold<int>(
      0,
      (sum, s) => sum + s.legEtaMins,
    );
    final savedMins = savedKm >= 0.05 ? max(1, (savedKm * 3.0).round()) : 0;

    return OptimizedRouteResult(
      startLat: originLat,
      startLng: originLng,
      stops: optimizedStops,
      unoptimizedStops: unoptimizedStops,
      unoptimizedDistanceKm: unoptimizedDist,
      optimizedDistanceKm: finalDist,
      distanceSavedKm: savedKm,
      percentSaved: pctSaved,
      estimatedTotalMins: totalMins,
      estimatedTimeSavedMins: savedMins,
      wasReordered: wasReordered,
      twoOptImproved: twoOptImproved,
    );
  }
}
