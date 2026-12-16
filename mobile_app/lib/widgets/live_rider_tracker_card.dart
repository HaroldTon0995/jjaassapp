import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../models/order_model.dart';
import '../services/driver_location_service.dart';

/// Displays the assigned rider's live GPS location on a Mapbox map along with
/// live proximity distance ("how near") and estimated wait time in minutes.
class LiveRiderTrackerCard extends StatefulWidget {
  final OrderModel order;

  const LiveRiderTrackerCard({
    super.key,
    required this.order,
  });

  @override
  State<LiveRiderTrackerCard> createState() => _LiveRiderTrackerCardState();
}

class _LiveRiderTrackerCardState extends State<LiveRiderTrackerCard> {
  DriverLocationRecord? _driverLoc;
  RouteEtaEstimate? _eta;
  StreamSubscription<DriverLocationRecord?>? _sub;
  Timer? _pollTimer;

  double get _destLat => widget.order.latitude ?? AppConstants.stationLat;
  double get _destLng => widget.order.longitude ?? AppConstants.stationLng;

  @override
  void initState() {
    super.initState();
    _initTracking();
  }

  @override
  void didUpdateWidget(covariant LiveRiderTrackerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.driverId != widget.order.driverId ||
        oldWidget.order.id != widget.order.id) {
      _disposeTracking();
      _initTracking();
    }
  }

  void _initTracking() {
    final driverId = widget.order.driverId ?? '';
    if (driverId.isEmpty) return;

    _sub = DriverLocationService.instance
        .watchDriverLocation(driverId)
        .listen(_onDriverLoc);
    _pollOnce();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _pollOnce(),
    );
  }

  Future<void> _pollOnce() async {
    final driverId = widget.order.driverId ?? '';
    if (driverId.isEmpty) return;
    final rec = await DriverLocationService.instance.fetchDriverLocation(driverId);
    if (rec != null) {
      _onDriverLoc(rec);
    }
  }

  Future<void> _onDriverLoc(DriverLocationRecord? rec) async {
    if (!mounted || rec == null) return;
    setState(() => _driverLoc = rec);
    final est = await DriverLocationService.instance.computeRouteEta(
      fromLat: rec.lat,
      fromLng: rec.lng,
      toLat: _destLat,
      toLng: _destLng,
    );
    if (!mounted) return;
    setState(() => _eta = est);
  }

  void _disposeTracking() {
    _sub?.cancel();
    _sub = null;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  @override
  void dispose() {
    _disposeTracking();
    super.dispose();
  }

  String _updatedAgoText(DateTime? dt) {
    if (dt == null) return 'Waiting for rider GPS...';
    final secs = DateTime.now().difference(dt).inSeconds;
    if (secs < 10) return 'Live GPS • Just now';
    if (secs < 60) return 'Live GPS • ${secs}s ago';
    final mins = (secs / 60).floor();
    return 'Live GPS • ${mins}m ago';
  }

  void _openExpandedMap() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surfaceOf(ctx),
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SizedBox(
          width: 680,
          height: 500,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.two_wheeler_rounded,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _eta?.formattedEta ?? 'Live Rider Map',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.headingOf(ctx),
                            ),
                          ),
                          Text(
                            '${_eta?.formattedDistance ?? 'Calculating distance...'} • ${_updatedAgoText(_driverLoc?.updatedAt)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedOf(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: _MiniMapboxView(
                      driverLat: _driverLoc?.lat ?? AppConstants.stationLat,
                      driverLng: _driverLoc?.lng ?? AppConstants.stationLng,
                      destLat: _destLat,
                      destLng: _destLng,
                      driverName:
                          widget.order.driverName ?? _driverLoc?.driverName ?? 'Rider',
                      polylinePoints: _eta?.polylinePoints ?? const [],
                      hasLiveGps: _driverLoc != null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDriver = (widget.order.driverId ?? '').isNotEmpty;
    if (!hasDriver) return const SizedBox.shrink();

    final isDark = AppTheme.isDark(context);
    final driverLat = _driverLoc?.lat ?? AppConstants.stationLat;
    final driverLng = _driverLoc?.lng ?? AppConstants.stationLng;

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.subtleBgOf(context),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.two_wheeler_rounded,
                  color: AppTheme.primaryColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _eta != null
                          ? '${_eta!.formattedEta} • ${_eta!.formattedDistance}'
                          : 'Connecting to Rider GPS...',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.order.driverName ?? 'Assigned Rider'} • ${_updatedAgoText(_driverLoc?.updatedAt)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _openExpandedMap,
                icon: const Icon(Icons.open_in_full_rounded, size: 14),
                label: const Text('Expand', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor:
                      isDark ? const Color(0xFF38BDF8) : AppTheme.primaryColor,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 185,
            width: double.infinity,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _MiniMapboxView(
                driverLat: driverLat,
                driverLng: driverLng,
                destLat: _destLat,
                destLng: _destLng,
                driverName:
                    widget.order.driverName ?? _driverLoc?.driverName ?? 'Rider',
                polylinePoints: _eta?.polylinePoints ?? const [],
                hasLiveGps: _driverLoc != null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniMapboxView extends StatelessWidget {
  final double driverLat;
  final double driverLng;
  final double destLat;
  final double destLng;
  final String driverName;
  final List<List<double>> polylinePoints;
  final bool hasLiveGps;

  const _MiniMapboxView({
    required this.driverLat,
    required this.driverLng,
    required this.destLat,
    required this.destLng,
    required this.driverName,
    required this.polylinePoints,
    required this.hasLiveGps,
  });

  static double _lngToWorldX(double lng, int zoom) {
    final worldSize = 256.0 * (1 << zoom);
    return (lng + 180.0) / 360.0 * worldSize;
  }

  static double _latToWorldY(double lat, int zoom) {
    final worldSize = 256.0 * (1 << zoom);
    final sinLat = sin(lat * pi / 180.0).clamp(-0.9999, 0.9999);
    return (0.5 - log((1.0 + sinLat) / (1.0 - sinLat)) / (4.0 * pi)) *
        worldSize;
  }

  int _computeZoom() {
    final dist = DriverLocationService.haversineMeters(
      driverLat,
      driverLng,
      destLat,
      destLng,
    );
    if (dist < 400) return 16;
    if (dist < 1400) return 15;
    if (dist < 3500) return 14;
    if (dist < 8000) return 13;
    return 12;
  }

  @override
  Widget build(BuildContext context) {
    final zoom = _computeZoom();
    final centerLat = (driverLat + destLat) / 2.0;
    final centerLng = (driverLng + destLng) / 2.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth > 0 ? constraints.maxWidth : 320.0;
        final h = constraints.maxHeight > 0 ? constraints.maxHeight : 185.0;

        final cWx = _lngToWorldX(centerLng, zoom);
        final cWy = _latToWorldY(centerLat, zoom);
        final leftWx = cWx - w / 2.0;
        final topWy = cWy - h / 2.0;

        final maxTile = (1 << zoom) - 1;
        final minTx = (leftWx / 256.0).floor().clamp(0, maxTile);
        final maxTx = ((leftWx + w) / 256.0).floor().clamp(0, maxTile);
        final minTy = (topWy / 256.0).floor().clamp(0, maxTile);
        final maxTy = ((topWy + h) / 256.0).floor().clamp(0, maxTile);

        final tiles = <Widget>[];
        for (int tx = minTx; tx <= maxTx; tx++) {
          for (int ty = minTy; ty <= maxTy; ty++) {
            tiles.add(
              Positioned(
                left: tx * 256.0 - leftWx,
                top: ty * 256.0 - topWy,
                width: 256,
                height: 256,
                child: Image.network(
                  AppConstants.mapboxTileUrl(zoom, tx, ty),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: const Color(0xFFE2E8F0),
                  ),
                ),
              ),
            );
          }
        }

        Offset toOffset(double lat, double lng) {
          return Offset(
            _lngToWorldX(lng, zoom) - leftWx,
            _latToWorldY(lat, zoom) - topWy,
          );
        }

        final riderPt = toOffset(driverLat, driverLng);
        final destPt = toOffset(destLat, destLng);
        final routeOffsets = polylinePoints.isNotEmpty
            ? polylinePoints.map((p) => toOffset(p[0], p[1])).toList()
            : [riderPt, destPt];

        return Stack(
          children: [
            ...tiles,
            Positioned.fill(
              child: CustomPaint(
                painter: _RouteLinePainter(routeOffsets),
              ),
            ),
            // Customer Pin
            Positioned(
              left: destPt.dx - 16,
              top: destPt.dy - 30,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.success,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Your Pin',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.location_on_rounded,
                    color: AppTheme.success,
                    size: 26,
                  ),
                ],
              ),
            ),
            // Live Rider Pin
            Positioned(
              left: riderPt.dx - 22,
              top: riderPt.dy - 30,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.navyColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      hasLiveGps
                          ? driverName.split(' ').first
                          : 'Station',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(
                      Icons.two_wheeler_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RouteLinePainter extends CustomPainter {
  final List<Offset> points;

  _RouteLinePainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    final borderPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final routePaint = Paint()
      ..color = AppTheme.primaryColor
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, borderPaint);
    canvas.drawPath(path, routePaint);
  }

  @override
  bool shouldRepaint(covariant _RouteLinePainter oldDelegate) => true;
}
