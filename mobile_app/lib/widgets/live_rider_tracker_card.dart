import 'dart:async';
import 'dart:math';
import 'package:flutter/gestures.dart';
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
  final ValueNotifier<({DriverLocationRecord? loc, RouteEtaEstimate? eta})>
      _liveStateNotifier = ValueNotifier((loc: null, eta: null));
  StreamSubscription<List<DriverLocationRecord>>? _sub;
  Timer? _pollTimer;

  ({double lat, double lng})? get _parsedAddressCoords =>
      OrderModel.parseCoordsFromAddress(widget.order.deliveryAddress);

  double get _destLat =>
      widget.order.latitude ??
      _parsedAddressCoords?.lat ??
      AppConstants.stationLat;

  double get _destLng =>
      widget.order.longitude ??
      _parsedAddressCoords?.lng ??
      AppConstants.stationLng;

  /// Privacy-safe stop status derived only from the driver's synced order ID
  /// sequence — never exposes any other customer's name, pin, or address.
  ({int stopNumber, int totalStops, bool isNext})? get _stopQueueInfo {
    final loc = _driverLoc;
    if (loc == null) return null;
    final ids = loc.syncedRouteOrderIds;
    if (ids.isNotEmpty) {
      final idx = ids.indexOf(widget.order.id);
      if (idx >= 0) {
        return (
          stopNumber: idx + 1,
          totalStops: ids.length,
          isNext: idx == 0,
        );
      }
    }
    if (loc.primaryOrderId == widget.order.id) {
      return (stopNumber: 1, totalStops: 1, isNext: true);
    }
    return null;
  }

  Widget _buildStopPositionBadge(
    BuildContext context, {
    EdgeInsetsGeometry margin = const EdgeInsets.only(top: 8),
  }) {
    final info = _stopQueueInfo;
    if (info == null) return const SizedBox.shrink();
    final isDark = AppTheme.isDark(context);
    final accent = info.isNext
        ? const Color(0xFF10B981)
        : (isDark ? const Color(0xFF38BDF8) : AppTheme.primaryColor);
    final ahead = info.stopNumber - 1;
    final label = info.isNext
        ? "You're Next! • Heading to your pin"
        : 'Stop #${info.stopNumber} of ${info.totalStops} • '
            '$ahead stop${ahead == 1 ? '' : 's'} ahead of you';

    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.40 : 0.30),
        ),
      ),
      child: Row(
        children: [
          Icon(
            info.isNext
                ? Icons.navigation_rounded
                : Icons.alt_route_rounded,
            size: 15,
            color: accent,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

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
    final hasDriver = (widget.order.driverId ?? '').isNotEmpty ||
        (widget.order.driverName ?? '').trim().isNotEmpty;
    if (!hasDriver) return;

    _sub = DriverLocationService.instance
        .watchAllDriverLocations()
        .listen(_onDriverRows);
    _pollOnce();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => _pollOnce(),
    );
  }

  Future<void> _pollOnce() async {
    final rows = await DriverLocationService.instance
        .fetchAllDriverLocations();
    _onDriverRows(rows);
  }

  void _onDriverRows(List<DriverLocationRecord> rows) {
    final match = DriverLocationService.findForOrder(
      rows,
      driverId: widget.order.driverId,
      driverName: widget.order.driverName,
      orderId: widget.order.id,
    );
    if (match != null && match.lat != 0 && match.lng != 0) {
      _onDriverLoc(match);
    }
  }

  Future<void> _onDriverLoc(DriverLocationRecord? rec) async {
    if (!mounted || rec == null) return;
    setState(() => _driverLoc = rec);
    _liveStateNotifier.value = (loc: rec, eta: _eta);
    final est = await DriverLocationService.instance.computeRouteEta(
      fromLat: rec.lat,
      fromLng: rec.lng,
      toLat: _destLat,
      toLng: _destLng,
    );
    if (!mounted) return;
    setState(() => _eta = est);
    _liveStateNotifier.value = (loc: _driverLoc, eta: est);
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
    _liveStateNotifier.dispose();
    super.dispose();
  }

  bool _isGpsFresh(DateTime? dt) {
    if (dt == null) return false;
    return DateTime.now().difference(dt).inSeconds < 45;
  }

  String _updatedAgoText(DateTime? dt) {
    if (dt == null) return 'Waiting for rider GPS...';
    final secs = DateTime.now().difference(dt).inSeconds;
    if (secs < 10) return 'Live GPS • Just now';
    if (secs < 45) return 'Live GPS • ${secs}s ago';
    if (secs < 60) return 'Signal stale • ${secs}s ago';
    final mins = (secs / 60).floor();
    return 'Signal stale • ${mins}m ago';
  }

  void _openExpandedMap() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => ValueListenableBuilder<
          ({DriverLocationRecord? loc, RouteEtaEstimate? eta})
        >(
          valueListenable: _liveStateNotifier,
          builder: (ctx, live, _) {
            final loc = live.loc;
            final eta = live.eta;
            return Scaffold(
              backgroundColor: AppTheme.bgOf(ctx),
              appBar: AppBar(
                backgroundColor: AppTheme.surfaceOf(ctx),
                foregroundColor: AppTheme.headingOf(ctx),
                iconTheme: IconThemeData(color: AppTheme.headingOf(ctx)),
                elevation: 0.5,
                titleSpacing: 0,
                leading: IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: Icon(
                    Icons.close_rounded,
                    color: AppTheme.headingOf(ctx),
                  ),
                  tooltip: 'Close Map',
                ),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eta?.formattedEta ?? 'Live Rider Map',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(ctx),
                      ),
                    ),
                    Text(
                      '${eta?.formattedDistance ?? 'Calculating distance...'} • ${_updatedAgoText(loc?.updatedAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedOf(ctx),
                      ),
                    ),
                  ],
                ),
              ),
              body: Column(
                children: [
                  _buildStopPositionBadge(
                    ctx,
                    margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: SafeArea(
                        top: false,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: _MiniMapboxView(
                            driverLat: loc?.lat ?? _destLat,
                            driverLng: loc?.lng ?? _destLng,
                            destLat: _destLat,
                            destLng: _destLng,
                            destAddressLabel: widget.order.displayAddress,
                            driverName: widget.order.driverName ??
                                loc?.driverName ??
                                'Rider',
                            polylinePoints: eta?.polylinePoints ?? const [],
                            hasLiveGps: loc != null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasDriver = (widget.order.driverId ?? '').isNotEmpty ||
        (widget.order.driverName ?? '').trim().isNotEmpty;
    if (!hasDriver) return const SizedBox.shrink();

    final isDark = AppTheme.isDark(context);
    final driverLat = _driverLoc?.lat ?? _destLat;
    final driverLng = _driverLoc?.lng ?? _destLng;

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
                          : "Waiting for Driver's Live GPS...",
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _driverLoc == null
                                ? Colors.grey
                                : (_isGpsFresh(_driverLoc?.updatedAt)
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFFD97706)),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '${widget.order.driverName ?? 'Assigned Rider'} • ${_updatedAgoText(_driverLoc?.updatedAt)}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.mutedOf(context),
                            ),
                          ),
                        ),
                      ],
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
          _buildStopPositionBadge(context),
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
                destAddressLabel: widget.order.displayAddress,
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

class _MiniMapboxView extends StatefulWidget {
  final double driverLat;
  final double driverLng;
  final double destLat;
  final double destLng;
  final String destAddressLabel;
  final String driverName;
  final List<List<double>> polylinePoints;
  final bool hasLiveGps;

  const _MiniMapboxView({
    required this.driverLat,
    required this.driverLng,
    required this.destLat,
    required this.destLng,
    required this.destAddressLabel,
    required this.driverName,
    required this.polylinePoints,
    required this.hasLiveGps,
  });

  @override
  State<_MiniMapboxView> createState() => _MiniMapboxViewState();
}

class _MiniMapboxViewState extends State<_MiniMapboxView>
    with SingleTickerProviderStateMixin {
  late double _centerLat;
  late double _centerLng;
  late int _zoom;
  double _baseZoom = 14.0;
  bool _userMoved = false;
  bool _followRider = false;
  late final AnimationController _pulseController;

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

  static double _worldXToLng(double wx, int zoom) {
    final worldSize = 256.0 * (1 << zoom);
    return (wx / worldSize) * 360.0 - 180.0;
  }

  static double _worldYToLat(double wy, int zoom) {
    final worldSize = 256.0 * (1 << zoom);
    final n = pi - 2.0 * pi * wy / worldSize;
    return 180.0 / pi * atan(0.5 * (exp(n) - exp(-n)));
  }

  int _computeFitZoom() {
    final dist = DriverLocationService.haversineMeters(
      widget.driverLat,
      widget.driverLng,
      widget.destLat,
      widget.destLng,
    );
    if (dist > 40000) return 9;
    if (dist > 20000) return 10;
    if (dist > 10000) return 11;
    if (dist > 5000) return 12;
    if (dist > 2200) return 13;
    if (dist > 900) return 14;
    if (dist > 400) return 15;
    return 16;
  }

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _fitBoth(notify: false);
  }

  @override
  void didUpdateWidget(covariant _MiniMapboxView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final driverMoved = oldWidget.driverLat != widget.driverLat ||
        oldWidget.driverLng != widget.driverLng ||
        oldWidget.hasLiveGps != widget.hasLiveGps;
    final destMoved = oldWidget.destLat != widget.destLat ||
        oldWidget.destLng != widget.destLng;
    if (_followRider && driverMoved) {
      _centerLat = widget.driverLat;
      _centerLng = widget.driverLng;
    } else if (!_userMoved && (driverMoved || destMoved)) {
      _fitBoth(notify: false);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _fitBoth({bool notify = true}) {
    final double nextLat;
    final double nextLng;
    final int nextZoom;
    if (!widget.hasLiveGps) {
      nextLat = widget.destLat;
      nextLng = widget.destLng;
      nextZoom = 15;
    } else {
      nextLat = (widget.driverLat + widget.destLat) / 2.0;
      nextLng = (widget.driverLng + widget.destLng) / 2.0;
      nextZoom = _computeFitZoom();
    }
    if (notify) {
      setState(() {
        _centerLat = nextLat;
        _centerLng = nextLng;
        _zoom = nextZoom;
        _userMoved = false;
        _followRider = false;
      });
    } else {
      _centerLat = nextLat;
      _centerLng = nextLng;
      _zoom = nextZoom;
    }
  }

  void _centerOnRider() {
    setState(() {
      _centerLat = widget.hasLiveGps ? widget.driverLat : widget.destLat;
      _centerLng = widget.hasLiveGps ? widget.driverLng : widget.destLng;
      if (_zoom < 14) _zoom = 15;
      _userMoved = true;
      _followRider = widget.hasLiveGps;
    });
  }

  void _zoomIn() {
    if (_zoom < 18) {
      setState(() {
        _zoom++;
        _userMoved = true;
      });
    }
  }

  void _zoomOut() {
    if (_zoom > 9) {
      setState(() {
        _zoom--;
        _userMoved = true;
      });
    }
  }

  Widget _mapBtn({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? AppTheme.primaryColor
            : Colors.white.withValues(alpha: 0.94),
        elevation: 2,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(
              icon,
              size: 17,
              color: active ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth > 0 ? constraints.maxWidth : 320.0;
        final h = constraints.maxHeight > 0 ? constraints.maxHeight : 185.0;

        final cWx = _lngToWorldX(_centerLng, _zoom);
        final cWy = _latToWorldY(_centerLat, _zoom);
        final leftWx = cWx - w / 2.0;
        final topWy = cWy - h / 2.0;

        final maxTile = (1 << _zoom) - 1;
        final minTx = (leftWx / 256.0).floor().clamp(0, maxTile);
        final maxTx = ((leftWx + w) / 256.0).floor().clamp(0, maxTile);
        final minTy = (topWy / 256.0).floor().clamp(0, maxTile);
        final maxTy = ((topWy + h) / 256.0).floor().clamp(0, maxTile);

        final tiles = <Widget>[];
        for (int tx = minTx; tx <= maxTx; tx++) {
          for (int ty = minTy; ty <= maxTy; ty++) {
            tiles.add(
              Positioned(
                key: ValueKey('cust_mb_${_zoom}_${tx}_$ty'),
                left: tx * 256.0 - leftWx,
                top: ty * 256.0 - topWy,
                width: 256,
                height: 256,
                child: Image.network(
                  AppConstants.mapboxTileUrl(_zoom, tx, ty),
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
            _lngToWorldX(lng, _zoom) - leftWx,
            _latToWorldY(lat, _zoom) - topWy,
          );
        }

        final riderPt = toOffset(widget.driverLat, widget.driverLng);
        final destPt = toOffset(widget.destLat, widget.destLng);
        final routeOffsets = widget.polylinePoints.isNotEmpty
            ? widget.polylinePoints.map((p) => toOffset(p[0], p[1])).toList()
            : [riderPt, destPt];

        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            ScaleGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<ScaleGestureRecognizer>(
              () => ScaleGestureRecognizer(),
              (ScaleGestureRecognizer instance) {
                instance
                  ..onStart = (_) {
                    _baseZoom = _zoom.toDouble();
                  }
                  ..onUpdate = (details) {
                    final delta = details.focalPointDelta;
                    int nextZoom = _zoom;
                    if (details.pointerCount >= 2 ||
                        (details.scale - 1.0).abs() > 0.02) {
                      nextZoom = (_baseZoom + (log(details.scale) / ln2))
                          .round()
                          .clamp(9, 18);
                    }
                    if (delta.dx == 0 &&
                        delta.dy == 0 &&
                        nextZoom == _zoom) {
                      return;
                    }
                    final newWx = _lngToWorldX(_centerLng, _zoom) - delta.dx;
                    final newWy = _latToWorldY(_centerLat, _zoom) - delta.dy;
                    setState(() {
                      _zoom = nextZoom;
                      _userMoved = true;
                      if (delta.dx != 0 || delta.dy != 0) {
                        _followRider = false;
                        _centerLat = _worldYToLat(newWy, _zoom).clamp(
                          12.5,
                          14.2,
                        );
                        _centerLng = _worldXToLng(newWx, _zoom).clamp(
                          122.8,
                          124.5,
                        );
                      }
                    });
                  };
              },
            ),
          },
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              ...tiles,
              if (widget.hasLiveGps)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _RouteLinePainter(routeOffsets),
                    ),
                  ),
                ),
              // Customer Pin
              Positioned(
                left: destPt.dx - 24,
                top: destPt.dy - 42,
                child: Tooltip(
                  message: 'Your Pin • ${widget.destAddressLabel}',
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
              ),
              // Live Rider Pin with pulsing GPS ring (only once real GPS arrives)
              if (widget.hasLiveGps)
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  left: riderPt.dx - 28,
                  top: riderPt.dy - 40,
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
                          widget.driverName.split(' ').first,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        height: 44,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _pulseController,
                              builder: (_, _) {
                                final v = _pulseController.value;
                                return Container(
                                  width: 28 + (v * 16),
                                  height: 28 + (v * 16),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF10B981).withValues(
                                      alpha: (1.0 - v) * 0.45,
                                    ),
                                  ),
                                );
                              },
                            ),
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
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
                  ),
                )
              else
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceOf(context).withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderOf(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 10,
                          height: 10,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          "Waiting for Driver's Live GPS...",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              // Interactive Map Controls (+, -, Fit Both, Center on Rider)
              Positioned(
                top: 8,
                right: 8,
                child: Column(
                  children: [
                    _mapBtn(
                      icon: Icons.add_rounded,
                      tooltip: 'Zoom In',
                      onTap: _zoomIn,
                    ),
                    const SizedBox(height: 5),
                    _mapBtn(
                      icon: Icons.remove_rounded,
                      tooltip: 'Zoom Out',
                      onTap: _zoomOut,
                    ),
                    const SizedBox(height: 5),
                    _mapBtn(
                      icon: Icons.fit_screen_rounded,
                      tooltip: 'Fit Rider & Your Pin',
                      onTap: _fitBoth,
                    ),
                    const SizedBox(height: 5),
                    _mapBtn(
                      icon: Icons.two_wheeler_rounded,
                      tooltip: 'Follow Rider',
                      active: _followRider,
                      onTap: _centerOnRider,
                    ),
                  ],
                ),
              ),
            ],
          ),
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
