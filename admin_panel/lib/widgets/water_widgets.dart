import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../models/order_model.dart';
import '../models/user_model.dart';
import '../services/driver_location_service.dart';
import '../services/route_optimizer_service.dart';

/// Renders the JJAASS Water Market logo emblem.
class WaterDropletLogo extends StatelessWidget {
  final double size;
  final bool rounded;
  final bool showShadow;

  const WaterDropletLogo({
    super.key,
    this.size = 64,
    this.rounded = true,
    this.showShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget imageWidget = ClipRRect(
      borderRadius: BorderRadius.circular(rounded ? size / 2 : 12),
      child: Image.asset(
        'assets/images/logo_icon.jpg',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _WaterDropletPainter()),
        ),
      ),
    );

    if (showShadow) {
      return Container(
        decoration: BoxDecoration(
          shape: rounded ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: rounded ? null : BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: imageWidget,
      );
    }
    return imageWidget;
  }
}

/// Renders the full horizontal banner logo of JJAASS Water Market.
class JjaassFullLogo extends StatelessWidget {
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  const JjaassFullLogo({
    super.key,
    this.width,
    this.height = 50,
    this.fit = BoxFit.contain,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    Widget image = Image.asset(
      'assets/images/logo_full.jpg',
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WaterDropletLogo(size: height ?? 40),
          const SizedBox(width: 10),
          Text(
            'JJAASS',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 22,
              letterSpacing: 1.2,
              color: AppTheme.headingOf(context),
            ),
          ),
        ],
      ),
    );

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: image);
    }
    return image;
  }
}

class _WaterDropletPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Offset.zero & size)
      ..style = PaintingStyle.fill;

    final path = Path();
    // Drop shape: top point at center top, curves down-left and down-right, rounded bottom
    path.moveTo(size.width / 2, size.height * 0.08);
    // Left shoulder / curve
    path.cubicTo(
      size.width * 0.22,
      size.height * 0.45,
      size.width * 0.08,
      size.height * 0.65,
      size.width * 0.5,
      size.height * 0.95,
    );
    // Right shoulder / curve
    path.cubicTo(
      size.width * 0.92,
      size.height * 0.65,
      size.width * 0.78,
      size.height * 0.45,
      size.width / 2,
      size.height * 0.08,
    );
    path.close();

    canvas.drawPath(path, paint);

    // Dynamic inner reflection
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    final highlightPath = Path();
    highlightPath.moveTo(size.width * 0.46, size.height * 0.28);
    highlightPath.quadraticBezierTo(
      size.width * 0.25,
      size.height * 0.48,
      size.width * 0.32,
      size.height * 0.68,
    );
    highlightPath.quadraticBezierTo(
      size.width * 0.36,
      size.height * 0.48,
      size.width * 0.46,
      size.height * 0.28,
    );
    canvas.drawPath(highlightPath, highlightPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Sticker illustration removed for a clean, professional layout.
class WaterJugIllustration extends StatelessWidget {
  final double width;
  final double height;
  const WaterJugIllustration({super.key, this.width = 0, this.height = 0});

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}

/// A wrapper widget that paints double overlapping waves at the bottom.
class WaveBackground extends StatelessWidget {
  final Widget child;
  const WaveBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: CustomPaint(painter: WaveBackgroundPainter())),
        child,
      ],
    );
  }
}

class WaveBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // First wave (Logo Deep Navy tint)
    final paint1 = Paint()
      ..color = const Color(0xFF0F2B5C).withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;

    final path1 = Path();
    path1.moveTo(0, size.height * 0.86);
    path1.quadraticBezierTo(
      size.width * 0.25,
      size.height * 0.80,
      size.width * 0.55,
      size.height * 0.89,
    );
    path1.quadraticBezierTo(
      size.width * 0.8,
      size.height * 0.95,
      size.width,
      size.height * 0.88,
    );
    path1.lineTo(size.width, size.height);
    path1.lineTo(0, size.height);
    path1.close();
    canvas.drawPath(path1, paint1);

    // Second wave (Logo Cornflower/Azure Blue tint)
    final paint2 = Paint()
      ..color = const Color(0xFF4788D7).withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    final path2 = Path();
    path2.moveTo(0, size.height * 0.92);
    path2.quadraticBezierTo(
      size.width * 0.35,
      size.height * 0.97,
      size.width * 0.65,
      size.height * 0.89,
    );
    path2.quadraticBezierTo(
      size.width * 0.85,
      size.height * 0.84,
      size.width,
      size.height * 0.92,
    );
    path2.lineTo(size.width, size.height);
    path2.lineTo(0, size.height);
    path2.close();
    canvas.drawPath(path2, paint2);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Renders a beautiful curve/line chart matching the screenshot.
/// Renders an interactive, auto-scaling curve/line chart matching live transactions.
class SalesOverviewLineChart extends StatefulWidget {
  final List<double> dataPoints;
  final List<String> labels;
  final int? selectedIndex;
  final ValueChanged<int>? onPointSelected;
  final bool isDark;

  const SalesOverviewLineChart({
    super.key,
    required this.dataPoints,
    this.labels = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
    this.selectedIndex,
    this.onPointSelected,
    this.isDark = false,
  });

  @override
  State<SalesOverviewLineChart> createState() => _SalesOverviewLineChartState();
}

class _SalesOverviewLineChartState extends State<SalesOverviewLineChart> {
  int? _hoveredIndex;

  @override
  Widget build(BuildContext context) {
    final activeIndex = _hoveredIndex ?? widget.selectedIndex;

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onTapDown: (details) {
            if (widget.dataPoints.isEmpty) return;
            final double width = constraints.maxWidth;
            final double stepX = widget.dataPoints.length > 1
                ? width / (widget.dataPoints.length - 1)
                : width;
            final int tappedIndex = (details.localPosition.dx / stepX)
                .round()
                .clamp(0, widget.dataPoints.length - 1);
            setState(() {
              _hoveredIndex = tappedIndex;
            });
            widget.onPointSelected?.call(tappedIndex);
          },
          child: CustomPaint(
            size: Size(constraints.maxWidth, constraints.maxHeight),
            painter: _SalesOverviewPainter(
              data: widget.dataPoints,
              labels: widget.labels,
              selectedIndex: activeIndex,
              isDark: widget.isDark,
            ),
          ),
        );
      },
    );
  }
}

class _SalesOverviewPainter extends CustomPainter {
  final List<double> data;
  final List<String> labels;
  final int? selectedIndex;
  final bool isDark;

  _SalesOverviewPainter({
    required this.data,
    required this.labels,
    this.selectedIndex,
    this.isDark = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final double gridHeight = size.height;
    final double gridWidth = size.width;

    // Draw background grid lines (horizontal)
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.grey).withValues(alpha: 0.08)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final y = gridHeight * (i / 4);
      canvas.drawLine(Offset(0, y), Offset(gridWidth, y), gridPaint);
    }

    double minVal = data.reduce(min);
    double maxVal = data.reduce(max);
    if (maxVal == minVal) {
      if (maxVal == 0) {
        maxVal = 1000;
        minVal = 0;
      } else {
        maxVal = maxVal * 1.25;
        minVal = minVal * 0.75;
      }
    }
    final double valRange = maxVal - minVal;

    final double stepX = data.length > 1
        ? gridWidth / (data.length - 1)
        : gridWidth;

    double getX(int index) => index * stepX;
    double getY(double val) {
      final double normalized = (val - minVal) / valRange;
      // Keep within comfortable padding bounds
      return gridHeight -
          (normalized * gridHeight * 0.60) -
          (gridHeight * 0.15);
    }

    final path = Path();
    final fillPath = Path();

    path.moveTo(getX(0), getY(data[0]));
    fillPath.moveTo(getX(0), gridHeight);
    fillPath.lineTo(getX(0), getY(data[0]));

    for (int i = 1; i < data.length; i++) {
      final double prevX = getX(i - 1);
      final double prevY = getY(data[i - 1]);
      final double currX = getX(i);
      final double currY = getY(data[i]);

      // Smooth cubic bezier control points
      final double cpX1 = prevX + (currX - prevX) / 2;
      final double cpY1 = prevY;
      final double cpX2 = prevX + (currX - prevX) / 2;
      final double cpY2 = currY;

      path.cubicTo(cpX1, cpY1, cpX2, cpY2, currX, currY);
      fillPath.cubicTo(cpX1, cpY1, cpX2, cpY2, currX, currY);
    }

    fillPath.lineTo(getX(data.length - 1), gridHeight);
    fillPath.close();

    // Fill paint with cyan/blue gradient
    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          const Color(0xFF0284C7).withValues(alpha: 0.22),
          const Color(0xFF0284C7).withValues(alpha: 0.0),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, gridWidth, gridHeight))
      ..style = PaintingStyle.fill;

    canvas.drawPath(fillPath, fillPaint);

    // Line paint
    final linePaint = Paint()
      ..color = const Color(0xFF0284C7)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(path, linePaint);

    // Draw marker dots
    final dotPaint = Paint()
      ..color = const Color(0xFF0284C7)
      ..style = PaintingStyle.fill;

    final dotOuterPaint = Paint()
      ..color = const Color(0xFF0284C7).withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    // Determine which point to highlight (default to peak index or last non-zero)
    int highlightIdx = selectedIndex ?? 0;
    if (selectedIndex == null) {
      double highest = -1;
      for (int i = 0; i < data.length; i++) {
        if (data[i] >= highest) {
          highest = data[i];
          highlightIdx = i;
        }
      }
    }

    for (int i = 0; i < data.length; i++) {
      final Offset pt = Offset(getX(i), getY(data[i]));
      canvas.drawCircle(pt, 6, dotOuterPaint);
      canvas.drawCircle(pt, 3.5, dotPaint);

      if (i == highlightIdx) {
        // Highlight active point
        canvas.drawCircle(
          pt,
          11,
          Paint()
            ..color = const Color(0xFF0284C7).withValues(alpha: 0.2)
            ..style = PaintingStyle.fill,
        );

        // Draw Dynamic Tooltip Box above the point
        final double boxWidth = 92;
        final double boxHeight = 38;
        double boxLeft = (pt.dx - boxWidth / 2).clamp(
          4.0,
          gridWidth - boxWidth - 4.0,
        );
        double boxTop = pt.dy - boxHeight - 12;
        if (boxTop < 2) boxTop = pt.dy + 12;

        final boxRect = Rect.fromLTWH(boxLeft, boxTop, boxWidth, boxHeight);
        final boxPaint = Paint()
          ..color = isDark ? const Color(0xFF1E293B) : Colors.white
          ..style = PaintingStyle.fill;
        final borderPaint = Paint()
          ..color = isDark ? Colors.white24 : const Color(0xFFE2E8F0)
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke;

        final RRect rrect = RRect.fromRectAndRadius(
          boxRect,
          const Radius.circular(8),
        );
        canvas.drawRRect(rrect, boxPaint);
        canvas.drawRRect(rrect, borderPaint);

        // Day label and formatted Revenue
        final String dayText = i < labels.length ? labels[i] : 'Day ${i + 1}';
        final String valText =
            '₱${data[i].toStringAsFixed(data[i] % 1 == 0 ? 0 : 2)}';

        final textStyleDay = TextStyle(
          color: isDark ? Colors.white60 : Colors.grey.shade600,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        );
        final textStyleVal = TextStyle(
          color: isDark ? Colors.white : const Color(0xFF0F172A),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        );

        final textPainterDay = TextPainter(
          text: TextSpan(text: dayText, style: textStyleDay),
          textDirection: TextDirection.ltr,
        )..layout();

        final textPainterVal = TextPainter(
          text: TextSpan(text: valText, style: textStyleVal),
          textDirection: TextDirection.ltr,
        )..layout();

        textPainterDay.paint(
          canvas,
          Offset(boxLeft + (boxWidth - textPainterDay.width) / 2, boxTop + 4),
        );
        textPainterVal.paint(
          canvas,
          Offset(boxLeft + (boxWidth - textPainterVal.width) / 2, boxTop + 18),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SalesOverviewPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.isDark != isDark;
}

/// Renders a live, real-time Order Status donut chart.
class OrderStatusDonutChart extends StatelessWidget {
  final int completedCount;
  final int onDeliveryCount;
  final int pendingCount;
  final int cancelledCount;
  final bool isDark;

  const OrderStatusDonutChart({
    super.key,
    this.completedCount = 0,
    this.onDeliveryCount = 0,
    this.pendingCount = 0,
    this.cancelledCount = 0,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final int total =
        completedCount + onDeliveryCount + pendingCount + cancelledCount;

    final double pctCompleted = total > 0 ? completedCount / total : 0.0;
    final double pctOnDelivery = total > 0 ? onDeliveryCount / total : 0.0;
    final double pctPending = total > 0 ? pendingCount / total : 0.0;
    final double pctCancelled = total > 0 ? cancelledCount / total : 0.0;

    return Center(
      child: SizedBox(
        width: 160,
        height: 160,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DonutChartPainter(
                  percentages: [
                    pctCompleted,
                    pctOnDelivery,
                    pctPending,
                    pctCancelled,
                  ],
                  total: total,
                  isDark: isDark,
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$total',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                  Text(
                    'Total Orders',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white60 : Colors.grey.shade500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<double> percentages;
  final int total;
  final bool isDark;

  _DonutChartPainter({
    required this.percentages,
    required this.total,
    this.isDark = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double strokeWidth = 22.0;
    final Rect rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    // Colors matching theme:
    // Completed: Teal / Sky Blue
    // On Delivery: Bright Blue
    // Pending: Amber / Orange
    // Cancelled: Rose / Red
    final List<Color> colors = [
      const Color(0xFF0284C7), // Completed (Teal/Sky)
      const Color(0xFF38BDF8), // On Delivery (Cyan/Blue)
      const Color(0xFFF59E0B), // Pending (Amber)
      const Color(0xFFEF4444), // Cancelled (Red)
    ];

    if (total == 0) {
      // Draw placeholder empty ring
      final emptyPaint = Paint()
        ..color = (isDark ? Colors.white12 : const Color(0xFFE2E8F0))
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke;
      canvas.drawArc(rect, 0, 2 * pi, false, emptyPaint);
      return;
    }

    double startAngle = -pi / 2; // Start at the top

    for (int i = 0; i < percentages.length; i++) {
      final double sweepAngle = 2 * pi * percentages[i];
      if (sweepAngle <= 0.001) continue;

      final paint = Paint()
        ..color = colors[i]
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square;

      canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) =>
      oldDelegate.percentages != percentages ||
      oldDelegate.total != total ||
      oldDelegate.isDark != isDark;
}

/// Live Interactive Fleet GPS Route Monitor with Real Google Map & Telemetry
class LiveFleetGpsMapWidget extends StatefulWidget {
  final List<OrderModel> orders;
  final List<UserModel> drivers;
  final OrderModel? selectedOrder;
  final ValueChanged<OrderModel>? onSelectOrder;
  final VoidCallback? onChatTap;
  final VoidCallback? onHelpTap;
  final bool isDark;
  final bool satelliteMode;
  final bool useOptimizedRoute;

  const LiveFleetGpsMapWidget({
    super.key,
    required this.orders,
    required this.drivers,
    this.selectedOrder,
    this.onSelectOrder,
    this.onChatTap,
    this.onHelpTap,
    this.isDark = false,
    this.satelliteMode = false,
    this.useOptimizedRoute = true,
  });

  @override
  State<LiveFleetGpsMapWidget> createState() => _LiveFleetGpsMapWidgetState();
}

class _LiveFleetGpsMapWidgetState extends State<LiveFleetGpsMapWidget>
    with SingleTickerProviderStateMixin {
  // Exact Business Origin: 7R96+J8H, Bacacay, Albay (13.269063, 123.810859)
  LatLng get _stationHQ =>
      LatLng(AppConstants.stationLat, AppConstants.stationLng);

  LatLng _mapCenter = LatLng(AppConstants.stationLat, AppConstants.stationLng);
  int _zoom = 14;
  bool _followRider = false;
  bool _hasAutoFramed = false;
  String? _selectedIdleDriverId;
  final Map<String, List<LatLng>> _mapboxRouteCache = {};
  final Map<String, LatLng> _mapboxOriginCache = {};
  final Map<String, int> _mapboxEtaCache = {};
  final Set<String> _fetchingRouteIds = {};
  final Map<String, DriverLocationRecord> _liveDrivers = {};
  StreamSubscription<List<DriverLocationRecord>>? _liveDriversSub;
  Timer? _liveDriversTimer;
  Timer? _ageRefreshTimer;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _liveDriversSub = DriverLocationService.instance
        .watchAllDriverLocations()
        .listen((rows) {
          if (!mounted) return;
          setState(() {
            _liveDrivers
              ..clear()
              ..addEntries(rows.map((r) => MapEntry(r.driverId, r)));
            if (!_hasAutoFramed && !_followRider && rows.isNotEmpty) {
              _applyFitRouteBounds();
              _hasAutoFramed = true;
            }
            _syncFollowCamera();
          });
        });
    _pollLiveDrivers();
    _liveDriversTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) => _pollLiveDrivers(),
    );
    _ageRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _liveDrivers.isNotEmpty) setState(() {});
    });
  }

  DriverLocationRecord? _resolveIdleLiveRider() {
    final valid = _liveDrivers.values
        .where((d) => d.lat != 0 && d.lng != 0)
        .toList();
    if (valid.isEmpty) return null;
    if (_selectedIdleDriverId != null) {
      for (final d in valid) {
        if (d.driverId == _selectedIdleDriverId) return d;
      }
    }
    for (final d in valid) {
      if (d.isOnline) return d;
    }
    return valid.first;
  }

  void _syncFollowCamera() {
    if (!_followRider) return;
    final activeDispatches = widget.orders
        .where((o) =>
            !o.isWalkIn &&
            (o.orderStatus == OrderStatus.onDelivery ||
                o.orderStatus == OrderStatus.assigned))
        .toList();
    final tracked = widget.selectedOrder ??
        (activeDispatches.isNotEmpty ? activeDispatches.first : null);
    if (tracked == null) {
      final idle = _resolveIdleLiveRider();
      if (idle != null) {
        _mapCenter = LatLng(idle.lat, idle.lng);
        if (_zoom < 14) _zoom = 15;
      }
      return;
    }
    final live = DriverLocationService.findForOrder(
      _liveDrivers,
      driverId: tracked.driverId,
      driverName: tracked.driverName,
      orderId: tracked.id,
    );
    if (live != null) {
      _mapCenter = LatLng(live.lat, live.lng);
      if (_zoom < 14) _zoom = 15;
    }
  }

  Future<void> _pollLiveDrivers() async {
    final rows = await DriverLocationService.instance.fetchAllDriverLocations();
    if (!mounted) return;
    setState(() {
      if (rows.isNotEmpty) {
        _liveDrivers
          ..clear()
          ..addEntries(rows.map((r) => MapEntry(r.driverId, r)));
        if (!_hasAutoFramed && !_followRider) {
          _applyFitRouteBounds();
          _hasAutoFramed = true;
        }
        _syncFollowCamera();
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _liveDriversSub?.cancel();
    _liveDriversTimer?.cancel();
    _ageRefreshTimer?.cancel();
    super.dispose();
  }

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

  LatLng _getOrderCoord(OrderModel order, int index) {
    if (order.latitude != null && order.longitude != null) {
      return LatLng(order.latitude!, order.longitude!);
    }
    final parsed = OrderModel.parseCoordsFromAddress(order.deliveryAddress);
    if (parsed != null) {
      return LatLng(parsed.lat, parsed.lng);
    }
    final hash = order.id.hashCode;
    final latOffset = ((hash % 100) / 10000.0) - 0.005 + (index * 0.0018);
    final lngOffset =
        (((hash >> 4) % 100) / 10000.0) - 0.005 - (index * 0.0016);
    return LatLng(
      _stationHQ.latitude + latOffset,
      _stationHQ.longitude + lngOffset,
    );
  }

  List<LatLng> _buildStreetRouteWaypoints(LatLng start, LatLng end) {
    final dLat = end.latitude - start.latitude;
    final dLng = end.longitude - start.longitude;
    return [
      start,
      LatLng(start.latitude + dLat * 0.32, start.longitude + dLng * 0.12),
      LatLng(start.latitude + dLat * 0.72, start.longitude + dLng * 0.28),
      LatLng(start.latitude + dLat * 0.88, start.longitude + dLng * 0.68),
      LatLng(start.latitude + dLat * 1.04, start.longitude + dLng * 0.94),
      end,
    ];
  }

  LatLng _getRouteOrigin(OrderModel order) {
    final did = order.driverId;
    if (did != null && _liveDrivers.containsKey(did)) {
      final live = _liveDrivers[did]!;
      if (live.lat != 0 && live.lng != 0) {
        return LatLng(live.lat, live.lng);
      }
    }
    return _stationHQ;
  }

  Future<void> _ensureMapboxRoute(
    String orderId,
    LatLng originCoord,
    LatLng destCoord,
  ) async {
    final prevOrigin = _mapboxOriginCache[orderId];
    final originMoved =
        prevOrigin == null ||
        DriverLocationService.haversineMeters(
              prevOrigin.latitude,
              prevOrigin.longitude,
              originCoord.latitude,
              originCoord.longitude,
            ) >=
            100.0;
    if ((!originMoved && _mapboxRouteCache.containsKey(orderId)) ||
        _fetchingRouteIds.contains(orderId) ||
        AppConstants.mapboxAccessToken.isEmpty) {
      return;
    }
    _fetchingRouteIds.add(orderId);
    _mapboxOriginCache[orderId] = originCoord;
    try {
      final url = Uri.parse(
        'https://api.mapbox.com/directions/v5/mapbox/driving/'
        '${originCoord.longitude},${originCoord.latitude};${destCoord.longitude},${destCoord.latitude}'
        '?geometries=geojson&overview=full&access_token=${AppConstants.mapboxAccessToken}',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200 && mounted) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final firstRoute = routes.first as Map<String, dynamic>;
          final coords =
              (firstRoute['geometry'] as Map<String, dynamic>?)?['coordinates']
                  as List<dynamic>?;
          final durationSecs = (firstRoute['duration'] as num?)?.toDouble();
          if (coords != null && coords.length >= 2) {
            setState(() {
              _mapboxRouteCache[orderId] = coords.map((c) {
                final pair = c as List<dynamic>;
                return LatLng(
                  (pair[1] as num).toDouble(),
                  (pair[0] as num).toDouble(),
                );
              }).toList();
              if (durationSecs != null && durationSecs > 0) {
                _mapboxEtaCache[orderId] = max(
                  2,
                  (durationSecs / 60.0).round(),
                );
              }
            });
          }
        }
      }
    } catch (_) {
      // Keep street-grid fallback
    } finally {
      _fetchingRouteIds.remove(orderId);
    }
  }

  Future<void> _ensureMultiStopMapboxRoute(
    String routeKey,
    LatLng originCoord,
    List<LatLng> stopCoords,
  ) async {
    if (stopCoords.isEmpty) return;
    if (_fetchingRouteIds.contains(routeKey)) return;
    final prevOrigin = _mapboxOriginCache[routeKey];
    if (_mapboxRouteCache.containsKey(routeKey) &&
        prevOrigin != null &&
        DriverLocationService.haversineMeters(
              prevOrigin.latitude,
              prevOrigin.longitude,
              originCoord.latitude,
              originCoord.longitude,
            ) <
            80) {
      return;
    }

    _fetchingRouteIds.add(routeKey);
    _mapboxOriginCache[routeKey] = originCoord;

    final capped = stopCoords.take(24).toList();
    final waypoints = [
      '${originCoord.longitude},${originCoord.latitude}',
      ...capped.map((p) => '${p.longitude},${p.latitude}'),
    ].join(';');

    try {
      if (AppConstants.mapboxAccessToken.isNotEmpty) {
        final url = Uri.parse(
          'https://api.mapbox.com/directions/v5/mapbox/driving/'
          '$waypoints'
          '?geometries=geojson&overview=full&access_token=${AppConstants.mapboxAccessToken}',
        );
        final res = await http.get(url).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200 && mounted) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final routes = data['routes'] as List<dynamic>?;
          if (routes != null && routes.isNotEmpty) {
            final firstRoute = routes.first as Map<String, dynamic>;
            final coords =
                (firstRoute['geometry'] as Map<String, dynamic>?)?['coordinates']
                    as List<dynamic>?;
            final durationSecs = (firstRoute['duration'] as num?)?.toDouble();
            if (coords != null && coords.length >= 2) {
              setState(() {
                _mapboxRouteCache[routeKey] = coords.map((c) {
                  final pair = c as List<dynamic>;
                  return LatLng(
                    (pair[1] as num).toDouble(),
                    (pair[0] as num).toDouble(),
                  );
                }).toList();
                if (durationSecs != null && durationSecs > 0) {
                  _mapboxEtaCache[routeKey] = max(
                    2,
                    (durationSecs / 60.0).round(),
                  );
                }
              });
              return;
            }
          }
        }
      }

      // Fallback: OSRM multi-waypoint driving route
      final osrmUrl = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '$waypoints?overview=full&geometries=geojson',
      );
      final osrmRes = await http.get(osrmUrl).timeout(const Duration(seconds: 5));
      if (osrmRes.statusCode == 200 && mounted) {
        final data = jsonDecode(osrmRes.body) as Map<String, dynamic>;
        final routes = data['routes'] as List<dynamic>?;
        if (routes != null && routes.isNotEmpty) {
          final coords =
              (routes.first['geometry'] as Map<String, dynamic>?)?['coordinates']
                  as List<dynamic>?;
          if (coords != null && coords.length >= 2) {
            setState(() {
              _mapboxRouteCache[routeKey] = coords.map((c) {
                final pair = c as List<dynamic>;
                return LatLng(
                  (pair[1] as num).toDouble(),
                  (pair[0] as num).toDouble(),
                );
              }).toList();
            });
          }
        }
      }
    } catch (_) {
      // Keep fallback chained coordinates
    } finally {
      _fetchingRouteIds.remove(routeKey);
    }
  }

  /// Resolves the exact ordered stops for a driver's active deliveries:
  /// 1. Uses the driver's live synced stop sequence from `driver_locations` when available.
  /// 2. Otherwise uses Nearest-Neighbor + 2-Opt TSP from the driver's live GPS (or Station HQ).
  List<OrderModel> _resolveOrderedStopsForGroup(
    List<OrderModel> groupOrders,
    DriverLocationRecord? liveDriver,
  ) {
    if (groupOrders.length <= 1) return groupOrders;

    if (liveDriver != null && liveDriver.hasSyncedRoute) {
      final byId = {for (final o in groupOrders) o.id: o};
      final ordered = <OrderModel>[];
      for (final id in liveDriver.syncedRouteOrderIds) {
        final match = byId.remove(id);
        if (match != null) ordered.add(match);
      }
      if (ordered.isNotEmpty) {
        ordered.addAll(byId.values);
        return ordered;
      }
    }

    final originLat = (liveDriver != null && liveDriver.lat != 0)
        ? liveDriver.lat
        : AppConstants.stationLat;
    final originLng = (liveDriver != null && liveDriver.lng != 0)
        ? liveDriver.lng
        : AppConstants.stationLng;
    final opt = RouteOptimizerService.optimize(
      orders: groupOrders,
      startLat: originLat,
      startLng: originLng,
    );
    final stops = widget.useOptimizedRoute ? opt.stops : opt.unoptimizedStops;
    return stops.map((s) => s.order).toList();
  }

  LatLng _getDriverCoord(OrderModel order, List<LatLng> routePts) {
    final did = order.driverId;
    if (did != null && _liveDrivers.containsKey(did)) {
      final live = _liveDrivers[did]!;
      if (live.lat != 0 && live.lng != 0) {
        return LatLng(live.lat, live.lng);
      }
    }
    if (routePts.length < 2) return _stationHQ;
    if (order.orderStatus == OrderStatus.onDelivery) {
      return routePts[(routePts.length * 0.68).floor().clamp(
        0,
        routePts.length - 1,
      )];
    } else if (order.orderStatus == OrderStatus.assigned) {
      return routePts[(routePts.length * 0.30).floor().clamp(
        0,
        routePts.length - 1,
      )];
    }
    return _stationHQ;
  }

  void _zoomIn() {
    if (_zoom < 18) {
      setState(() {
        _zoom++;
        _hasAutoFramed = true;
      });
    }
  }

  void _zoomOut() {
    if (_zoom > 10) {
      setState(() {
        _zoom--;
        _hasAutoFramed = true;
      });
    }
  }

  void _applyFitRouteBounds() {
    final pts = <LatLng>[];
    for (final d in _liveDrivers.values) {
      if (d.isOnline && d.lat != 0 && d.lng != 0) {
        pts.add(LatLng(d.lat, d.lng));
      }
    }
    final visibleOrders = widget.orders.where((o) {
      if (o.isWalkIn) return false;
      final isLiveOrPending =
          o.orderStatus == OrderStatus.onDelivery ||
          o.orderStatus == OrderStatus.assigned ||
          o.orderStatus == OrderStatus.pending ||
          o.orderStatus == OrderStatus.confirmed;
      final isExplicitlySelected =
          widget.selectedOrder != null && o.id == widget.selectedOrder!.id;
      return isLiveOrPending || isExplicitlySelected;
    }).toList();

    for (int i = 0; i < visibleOrders.length; i++) {
      pts.add(_getOrderCoord(visibleOrders[i], i));
    }

    if (pts.isEmpty) {
      _mapCenter = _stationHQ;
      _zoom = 14;
      return;
    }

    if (pts.length == 1) {
      _mapCenter = pts.first;
      _zoom = 14;
      return;
    }

    double minLat = pts.first.latitude;
    double maxLat = pts.first.latitude;
    double minLng = pts.first.longitude;
    double maxLng = pts.first.longitude;
    for (final p in pts.skip(1)) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    final latSpan = (maxLat - minLat).abs();
    final lngSpan = (maxLng - minLng).abs();
    final effectiveSpan = max(latSpan * 1.4, lngSpan);
    final int nextZoom;
    if (effectiveSpan < 0.015) {
      nextZoom = 15;
    } else if (effectiveSpan < 0.038) {
      nextZoom = 14;
    } else if (effectiveSpan < 0.085) {
      nextZoom = 13;
    } else if (effectiveSpan < 0.19) {
      nextZoom = 12;
    } else if (effectiveSpan < 0.38) {
      nextZoom = 11;
    } else {
      nextZoom = 10;
    }

    // Offset slightly south so pins stay visible above the bottom tracker overlay
    final southBias = max(0.0012, latSpan * 0.16);
    _mapCenter = LatLng(
      (minLat + maxLat) / 2.0 - southBias,
      (minLng + maxLng) / 2.0,
    );
    _zoom = nextZoom;
  }

  void _resetView() {
    setState(() {
      _applyFitRouteBounds();
      _hasAutoFramed = true;
    });
  }

  @override
  void didUpdateWidget(covariant LiveFleetGpsMapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedOrder != null &&
        widget.selectedOrder != oldWidget.selectedOrder) {
      final dest = _getOrderCoord(widget.selectedOrder!, 0);
      final origin = _getRouteOrigin(widget.selectedOrder!);
      setState(() {
        _mapCenter = LatLng(
          (dest.latitude + origin.latitude) / 2.0 - 0.001,
          (dest.longitude + origin.longitude) / 2.0,
        );
        _zoom = 15;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final activeOrders = widget.orders.where((o) {
      if (o.isWalkIn) return false;
      final isLiveOrPending =
          o.orderStatus == OrderStatus.onDelivery ||
          o.orderStatus == OrderStatus.assigned ||
          o.orderStatus == OrderStatus.pending ||
          o.orderStatus == OrderStatus.confirmed;
      final isExplicitlySelected =
          widget.selectedOrder != null && o.id == widget.selectedOrder!.id;
      return isLiveOrPending || isExplicitlySelected;
    }).toList();
    final activeDispatches = activeOrders
        .where(
          (o) =>
              o.orderStatus == OrderStatus.onDelivery ||
              o.orderStatus == OrderStatus.assigned,
        )
        .toList();
    final OrderModel? trackedOrder =
        widget.selectedOrder ??
        (activeDispatches.isNotEmpty ? activeDispatches.first : null);

    // Group active dispatches by assigned driver and build each driver's exact
    // chained multi-stop route (matching the Driver App's live synced sequence).
    final Map<String, List<OrderModel>> dispatchesByDriver = {};
    for (final o in activeDispatches) {
      final key = (o.driverId != null && o.driverId!.trim().isNotEmpty)
          ? o.driverId!.trim()
          : ((o.driverName != null && o.driverName!.trim().isNotEmpty)
                ? 'name:${o.driverName!.trim().toLowerCase()}'
                : 'unassigned');
      dispatchesByDriver.putIfAbsent(key, () => []).add(o);
    }

    final Map<String, int> activeStopNumberByOrderId = {};
    final List<({
      String driverKey,
      String routeCacheKey,
      LatLng origin,
      List<OrderModel> orderedOrders,
      List<LatLng> stopCoords,
      bool containsTracked,
      DriverLocationRecord? liveDriver,
    })> driverRouteChains = [];

    for (final entry in dispatchesByDriver.entries) {
      final groupOrders = entry.value;
      final sample = groupOrders.first;
      final liveDrv = DriverLocationService.findForOrder(
        _liveDrivers,
        driverId: sample.driverId,
        driverName: sample.driverName,
        orderId: sample.id,
      );
      final orderedOrders = _resolveOrderedStopsForGroup(groupOrders, liveDrv);
      final origin = (liveDrv != null && liveDrv.lat != 0 && liveDrv.lng != 0)
          ? LatLng(liveDrv.lat, liveDrv.lng)
          : _stationHQ;
      final stopCoords = <LatLng>[];
      for (int idx = 0; idx < orderedOrders.length; idx++) {
        final ord = orderedOrders[idx];
        activeStopNumberByOrderId[ord.id] = idx + 1;
        stopCoords.add(_getOrderCoord(ord, idx));
      }
      final routeCacheKey =
          'chain:${entry.key}:${orderedOrders.map((o) => o.id).join(',')}';
      final containsTracked =
          trackedOrder != null &&
          orderedOrders.any((o) => o.id == trackedOrder.id);

      driverRouteChains.add((
        driverKey: entry.key,
        routeCacheKey: routeCacheKey,
        origin: origin,
        orderedOrders: orderedOrders,
        stopCoords: stopCoords,
        containsTracked: containsTracked,
        liveDriver: liveDrv,
      ));

      if (stopCoords.length >= 2) {
        _ensureMultiStopMapboxRoute(routeCacheKey, origin, stopCoords);
      } else if (stopCoords.length == 1) {
        _ensureMapboxRoute(orderedOrders.first.id, origin, stopCoords.first);
      }
    }

    final double routeProgress = trackedOrder == null
        ? 0.0
        : (trackedOrder.orderStatus == OrderStatus.completed
              ? 1.0
              : (trackedOrder.orderStatus == OrderStatus.onDelivery
                    ? 0.68
                    : 0.32));
    final String driverLabel =
        (trackedOrder?.driverName != null &&
            trackedOrder!.driverName!.trim().isNotEmpty)
        ? trackedOrder.driverName!.trim()
        : 'Assigned JJAASS Rider';
    final DriverLocationRecord? trackedLiveDriver =
        (trackedOrder?.driverId != null)
        ? _liveDrivers[trackedOrder!.driverId!]
        : null;
    final int? trackedEta = () {
      if (trackedOrder == null) return null;
      if (trackedLiveDriver != null &&
          trackedOrder.latitude != null &&
          trackedOrder.longitude != null) {
        final meters = DriverLocationService.haversineMeters(
          trackedLiveDriver.lat,
          trackedLiveDriver.lng,
          trackedOrder.latitude!,
          trackedOrder.longitude!,
        );
        return max(1, (meters / 400.0).ceil());
      }
      return _mapboxEtaCache[trackedOrder.id];
    }();
    final String etaRangeLabel =
        trackedOrder?.orderStatus == OrderStatus.completed
        ? 'Delivered'
        : (trackedEta != null
              ? (trackedLiveDriver != null
                    ? 'Live GPS • ~$trackedEta min${trackedEta == 1 ? '' : 's'}'
                    : '${max(2, trackedEta - 2)} – ${trackedEta + 3} mins')
              : '5 – 10 mins');

    return Container(
      height: 460,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131D2D) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          width: 1.5,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth > 0 ? constraints.maxWidth : 800.0;
          final height = constraints.maxHeight > 0
              ? constraints.maxHeight
              : 460.0;
          final mapViewportHeight = trackedOrder != null
              ? height * 0.64
              : height;

          final centerWx = _lngToWorldX(_mapCenter.longitude, _zoom);
          final centerWy = _latToWorldY(_mapCenter.latitude, _zoom);
          final leftWx = centerWx - width / 2.0;
          final topWy = centerWy - mapViewportHeight / 2.0;

          final maxTile = (1 << _zoom) - 1;
          final minTx = (leftWx / 256.0).floor().clamp(0, maxTile);
          final maxTx = ((leftWx + width) / 256.0).floor().clamp(0, maxTile);
          final minTy = (topWy / 256.0).floor().clamp(0, maxTile);
          final maxTy = ((topWy + height) / 256.0).floor().clamp(0, maxTile);

          final tiles = <Widget>[];
          for (int tx = minTx; tx <= maxTx; tx++) {
            for (int ty = minTy; ty <= maxTy; ty++) {
              final tileLeft = tx * 256.0 - leftWx;
              final tileTop = ty * 256.0 - topWy;
              tiles.add(
                Positioned(
                  key: ValueKey(
                    'admin_mb_${widget.satelliteMode}_${_zoom}_${tx}_$ty',
                  ),
                  left: tileLeft,
                  top: tileTop,
                  width: 256,
                  height: 256,
                  child: Image.network(
                    AppConstants.mapboxAccessToken.isNotEmpty
                        ? AppConstants.mapboxTileUrl(
                            _zoom,
                            tx,
                            ty,
                            satellite: widget.satelliteMode,
                          )
                        : 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/$_zoom/$ty/$tx',
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return Image.network(
                        'https://tile.openstreetmap.org/$_zoom/$tx/$ty.png',
                        headers: const {
                          'User-Agent':
                              'JJAASSWaterMarket/1.0 (water delivery app)',
                        },
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => Container(
                          color: isDark
                              ? const Color(0xFF1E293B)
                              : const Color(0xFFE2E8F0),
                        ),
                      );
                    },
                  ),
                ),
              );
            }
          }

          Offset toScreen(LatLng pt) => Offset(
            _lngToWorldX(pt.longitude, _zoom) - leftWx,
            _latToWorldY(pt.latitude, _zoom) - topWy,
          );

          final routeOverlays = <Map<String, dynamic>>[];
          final pinWidgets = <Widget>[];

          // 1. Station HQ Pin
          final hqPt = toScreen(_stationHQ);
          pinWidgets.add(
            Positioned(
              left: hqPt.dx - 18,
              top: hqPt.dy - 18,
              child: Tooltip(
                message: 'JJAASS Water Market HQ • Albay 1st District',
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.navyColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.store_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
          );

          // 2a. Add ONE chained multi-stop road polyline per active driver
          // (exact match to the route the driver is following on their phone)
          for (final chain in driverRouteChains) {
            final List<LatLng> chainCoords;
            if (chain.stopCoords.length >= 2) {
              chainCoords =
                  _mapboxRouteCache[chain.routeCacheKey] ??
                  [chain.origin, ...chain.stopCoords];
            } else {
              final singleOrder = chain.orderedOrders.first;
              chainCoords =
                  _mapboxRouteCache[singleOrder.id] ??
                  _buildStreetRouteWaypoints(
                    chain.origin,
                    chain.stopCoords.first,
                  );
            }
            routeOverlays.add({
              'points': chainCoords.map(toScreen).toList(),
              'isSelected': chain.containsTracked || driverRouteChains.length == 1,
            });
          }

          // 2b. Active & Pending Orders + Riders
          final Set<String> renderedDriverIds = {};
          for (int i = 0; i < activeOrders.length; i++) {
            final o = activeOrders[i];
            final isSelected = trackedOrder?.id == o.id;
            final destCoord = _getOrderCoord(o, i);
            final originCoord = _getRouteOrigin(o);
            final routeCoords =
                _mapboxRouteCache[o.id] ??
                _buildStreetRouteWaypoints(originCoord, destCoord);
            final driverCoord = _getDriverCoord(o, routeCoords);
            final isActive =
                o.orderStatus == OrderStatus.onDelivery ||
                o.orderStatus == OrderStatus.assigned;
            final isCompleted = o.orderStatus == OrderStatus.completed;
            final int? stopNumber = activeStopNumberByOrderId[o.id];

            final destPt = toScreen(destCoord);
            pinWidgets.add(
              Positioned(
                left: destPt.dx - 15,
                top: destPt.dy - 30,
                child: GestureDetector(
                  onTap: () => widget.onSelectOrder?.call(o),
                  child: Tooltip(
                    message: stopNumber != null
                        ? 'Stop #$stopNumber • ${o.customerName} • ${o.displayAddress} (${o.orderStatus.displayName})'
                        : '${o.customerName} • ${o.displayAddress} (${o.orderStatus.displayName})',
                    child: Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF0F172A)
                            : (isCompleted
                                  ? const Color(0xFF10B981)
                                  : (isActive
                                        ? const Color(0xFF0284C7)
                                        : const Color(0xFFF59E0B))),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white,
                          width: isSelected ? 2.5 : 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.24),
                            blurRadius: 5,
                          ),
                        ],
                      ),
                      child: stopNumber != null
                          ? Text(
                              '$stopNumber',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            )
                          : const Icon(
                              Icons.water_drop_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                    ),
                  ),
                ),
              ),
            );

            if (isActive && o.driverName != null) {
              final matchedLive = DriverLocationService.findForOrder(
                _liveDrivers,
                driverId: o.driverId,
                driverName: o.driverName,
                orderId: o.id,
              );
              final driverKey = matchedLive?.driverId ??
                  ((o.driverId != null && o.driverId!.isNotEmpty)
                      ? o.driverId!
                      : 'name:${o.driverName!.trim().toLowerCase()}');
              final nameKey = 'name:${o.driverName!.trim().toLowerCase()}';
              if (renderedDriverIds.contains(driverKey) ||
                  renderedDriverIds.contains(nameKey)) {
                continue;
              }
              renderedDriverIds.add(driverKey);
              renderedDriverIds.add(nameKey);
              if (matchedLive != null) {
                renderedDriverIds.add(matchedLive.driverId);
              }
              final drvPt = toScreen(driverCoord);
              final ageText = matchedLive != null
                  ? DriverLocationService.formatAge(matchedLive.updatedAt)
                  : 'Estimated';
              pinWidgets.add(
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  left: drvPt.dx - 46,
                  top: drvPt.dy - 24,
                  child: GestureDetector(
                    onTap: () => widget.onSelectOrder?.call(o),
                    child: Tooltip(
                      message: matchedLive != null
                          ? '🛵 ${o.driverName} • Live GPS ($ageText)'
                          : '🛵 Rider: ${o.driverName}',
                      child: SizedBox(
                        width: 92,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 48,
                              height: 48,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  if (matchedLive != null)
                                    AnimatedBuilder(
                                      animation: _pulseController,
                                      builder: (_, _) {
                                        final v = _pulseController.value;
                                        return Container(
                                          width: 34 + (v * 14),
                                          height: 34 + (v * 14),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(0xFF10B981)
                                                .withValues(alpha: (1.0 - v) * 0.45),
                                          ),
                                        );
                                      },
                                    ),
                                  Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: matchedLive != null
                                            ? const [Color(0xFF059669), Color(0xFF10B981)]
                                            : const [Color(0xFF0284C7), Color(0xFF1D63B8)],
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: (matchedLive != null
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFF0284C7))
                                              .withValues(alpha: 0.45),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.two_wheeler_rounded,
                                      color: Colors.white,
                                      size: 17,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: matchedLive != null
                                      ? const Color(0xFF10B981)
                                      : Colors.white24,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                '${o.driverName!.split(' ').first} • $ageText',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          // 2c. Also render any live / on-duty riders from `driver_locations`
          // even after all their deliveries are completed (0 active orders).
          for (final d in _liveDrivers.values) {
            if (d.lat == 0 && d.lng == 0) continue;
            final nameKey = 'name:${d.driverName.trim().toLowerCase()}';
            if (renderedDriverIds.contains(d.driverId) ||
                renderedDriverIds.contains(nameKey)) {
              continue;
            }
            renderedDriverIds.add(d.driverId);
            renderedDriverIds.add(nameKey);

            final drvPt = toScreen(LatLng(d.lat, d.lng));
            final ageText = DriverLocationService.formatAge(d.updatedAt);
            final displayName = d.driverName.trim().isNotEmpty
                ? d.driverName.trim()
                : 'Rider';
            final statusTag = d.isOnline ? 'On Duty' : 'Last Seen';

            pinWidgets.add(
              AnimatedPositioned(
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                left: drvPt.dx - 46,
                top: drvPt.dy - 24,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedIdleDriverId = d.driverId;
                      _mapCenter = LatLng(d.lat, d.lng);
                      if (_zoom < 14) _zoom = 15;
                    });
                  },
                  child: Tooltip(
                    message: '🛵 $displayName • $statusTag • Live GPS ($ageText)',
                    child: SizedBox(
                      width: 92,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 48,
                            height: 48,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (d.isOnline)
                                  AnimatedBuilder(
                                    animation: _pulseController,
                                    builder: (_, _) {
                                      final v = _pulseController.value;
                                      return Container(
                                        width: 34 + (v * 14),
                                        height: 34 + (v * 14),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color(0xFF0EA5E9)
                                              .withValues(alpha: (1.0 - v) * 0.45),
                                        ),
                                      );
                                    },
                                  ),
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: d.isOnline
                                          ? const [Color(0xFF0284C7), Color(0xFF0EA5E9)]
                                          : const [Color(0xFF475569), Color(0xFF64748B)],
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: (d.isOnline
                                                ? const Color(0xFF0EA5E9)
                                                : const Color(0xFF475569))
                                            .withValues(alpha: 0.42),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.two_wheeler_rounded,
                                    color: Colors.white,
                                    size: 17,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A).withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: d.isOnline
                                    ? const Color(0xFF0EA5E9)
                                    : Colors.white24,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              '${displayName.split(' ').first} • $ageText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // 3. Plot any other online drivers broadcasting live GPS (even between deliveries)
          for (final d in _liveDrivers.values) {
            if (renderedDriverIds.contains(d.driverId) ||
                !d.isOnline ||
                d.lat == 0 ||
                d.lng == 0) {
              continue;
            }
            final drvPt = toScreen(LatLng(d.lat, d.lng));
            final labelName = d.driverName.isNotEmpty
                ? d.driverName
                : 'Online Rider';
            pinWidgets.add(
              Positioned(
                left: drvPt.dx - 17,
                top: drvPt.dy - 17,
                child: Tooltip(
                  message: '🛵 $labelName (Online • Live GPS)',
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF059669), Color(0xFF10B981)],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(
                            0xFF059669,
                          ).withValues(alpha: 0.45),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.two_wheeler_rounded,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                ),
              ),
            );
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) {},
            onScaleUpdate: (details) {
              final delta = details.focalPointDelta;
              if (delta.dx == 0 && delta.dy == 0) return;
              final newWx =
                  _lngToWorldX(_mapCenter.longitude, _zoom) - delta.dx;
              final newWy = _latToWorldY(_mapCenter.latitude, _zoom) - delta.dy;
              setState(() {
                _mapCenter = LatLng(
                  _worldYToLat(newWy, _zoom).clamp(12.8, 13.9),
                  _worldXToLng(newWx, _zoom).clamp(123.0, 124.3),
                );
                _followRider = false;
                _hasAutoFramed = true;
              });
            },
            child: Stack(
              children: [
                ...tiles,

                // Mapbox Directions Street Route Polylines
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _AdminFleetRoutesPainter(routes: routeOverlays),
                    ),
                  ),
                ),

                ...pinWidgets,

                // Map Header Legend & Live GPS Coordinate Pill
                Positioned(
                  top: 14,
                  left: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                              : Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: isDark
                                ? Colors.white12
                                : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 9,
                              height: 9,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Mapbox Live Fleet • ${AppConstants.stationPlusCode}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(AppRadius.md),
                              ),
                              child: Text(
                                '${activeDispatches.length} Active Dispatches',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (trackedOrder != null) ...[
                        const SizedBox(height: 6),
                        Builder(
                          builder: (_) {
                            final err = DriverLocationService.instance.lastError;
                            final hasLive = trackedLiveDriver != null;
                            final statusText = hasLive
                                ? 'Live GPS • ${DriverLocationService.formatAge(trackedLiveDriver.updatedAt)}'
                                : (err != null
                                    ? 'GPS Stream Error — Check Supabase driver_locations RLS'
                                    : 'Driver GPS Offline — Showing Store Origin');
                            final pillColor = hasLive
                                ? const Color(0xFF10B981)
                                : (err != null
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFFF59E0B));
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A).withValues(alpha: 0.90)
                                    : Colors.white.withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(AppRadius.md),
                                border: Border.all(
                                  color: pillColor.withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    hasLive
                                        ? Icons.my_location_rounded
                                        : Icons.location_searching_rounded,
                                    size: 13,
                                    color: pillColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    statusText,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),

                // Top-Right "Help" Pill Button
                Positioned(
                  top: 14,
                  right: 56,
                  child: Material(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    elevation: 2,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: widget.onHelpTap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: isDark
                                ? Colors.white24
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        child: Text(
                          'Help',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Map Control Floating Action Buttons (Zoom / Recenter 🎯)
                Positioned(
                  top: 14,
                  right: 14,
                  child: Column(
                    children: [
                      _buildMapButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Zoom In',
                        isDark: isDark,
                        onTap: _zoomIn,
                      ),
                      const SizedBox(height: 6),
                      _buildMapButton(
                        icon: Icons.remove_rounded,
                        tooltip: 'Zoom Out',
                        isDark: isDark,
                        onTap: _zoomOut,
                      ),
                      const SizedBox(height: 6),
                      _buildMapButton(
                        icon: Icons.gps_fixed_rounded,
                        tooltip: 'Fit Route',
                        isDark: isDark,
                        onTap: () {
                          setState(() => _followRider = false);
                          _resetView();
                        },
                      ),
                      const SizedBox(height: 6),
                      _buildMapButton(
                        icon: _followRider
                            ? Icons.two_wheeler_rounded
                            : Icons.near_me_rounded,
                        tooltip: _followRider
                            ? 'Following Rider (Tap to Stop)'
                            : 'Follow Live Rider',
                        isDark: isDark,
                        onTap: () {
                          setState(() {
                            _followRider = !_followRider;
                            _syncFollowCamera();
                          });
                        },
                      ),
                    ],
                  ),
                ),

                // Foodpanda-Style 2-Card Live Tracker Overlay (or Idle Rider Card when 0 active orders)
                if (trackedOrder == null && _resolveIdleLiveRider() != null)
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Builder(
                      builder: (_) {
                        final idle = _resolveIdleLiveRider()!;
                        final ageText = DriverLocationService.formatAge(idle.updatedAt);
                        final name = idle.driverName.trim().isNotEmpty
                            ? idle.driverName.trim()
                            : 'Rider';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F172A).withValues(alpha: 0.96)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: (idle.isOnline
                                          ? const Color(0xFF0EA5E9)
                                          : const Color(0xFF64748B))
                                      .withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.two_wheeler_rounded,
                                  color: idle.isOnline
                                      ? const Color(0xFF0284C7)
                                      : const Color(0xFF64748B),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: idle.isOnline
                                                ? (isDark
                                                    ? const Color(0xFF064E3B)
                                                    : const Color(0xFFECFDF5))
                                                : (isDark
                                                    ? const Color(0xFF1E293B)
                                                    : const Color(0xFFF1F5F9)),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            idle.isOnline
                                                ? 'On Duty • $ageText'
                                                : 'Last Seen • $ageText',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: idle.isOnline
                                                  ? (isDark
                                                      ? const Color(0xFF6EE7B7)
                                                      : const Color(0xFF065F46))
                                                  : (isDark
                                                      ? const Color(0xFFCBD5E1)
                                                      : const Color(0xFF475569)),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'All deliveries completed — tracking live movement',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (widget.onChatTap != null) ...[
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  onPressed: widget.onChatTap,
                                  icon: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 14,
                                  ),
                                  label: const Text('Chat'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: isDark
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF1D63B8),
                                    side: BorderSide(
                                      color: isDark
                                          ? Colors.white24
                                          : const Color(0xFFCBD5E1),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  )
                else if (trackedOrder != null)
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(
                                    0xFF0F172A,
                                  ).withValues(alpha: 0.96)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE2E8F0),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          etaRangeLabel,
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w900,
                                            color: isDark
                                                ? Colors.white
                                                : const Color(0xFF0F172A),
                                            letterSpacing: -0.5,
                                            height: 1.1,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryColor
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              AppRadius.sm,
                                            ),
                                          ),
                                          child: Text(
                                            trackedOrder.id,
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.primaryColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      trackedOrder.isCollectionJob
                                          ? 'Collecting empty gallons'
                                          : (trackedOrder.orderStatus ==
                                                    OrderStatus.assigned
                                                ? 'Rider assigned & preparing'
                                                : 'On the way'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                      ),
                                    ),
                                    Text(
                                      'Rider $driverLabel is heading to ${trackedOrder.customerName} (${trackedOrder.displayAddress})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF475569),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              SizedBox(
                                width: 60,
                                height: 60,
                                child: CustomPaint(
                                  painter: _AdminTrackerRingPainter(
                                    progress: routeProgress,
                                  ),
                                  child: Center(
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF0284C7),
                                            Color(0xFF1D63B8),
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: const Icon(
                                        Icons.water_drop_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(
                                    0xFF0F172A,
                                  ).withValues(alpha: 0.96)
                                : Colors.white.withValues(alpha: 0.98),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFE2E8F0),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.10),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: const BoxDecoration(
                                        color: Color(0xFFE0F2FE),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.sports_motorsports_rounded,
                                        color: Color(0xFF0284C7),
                                        size: 19,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'The rider ($driverLabel) will deliver ${trackedOrder.itemsSummary} to ${trackedOrder.customerName} by motorbike',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: isDark
                                              ? Colors.white
                                              : const Color(0xFF1E293B),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Divider(
                                height: 1,
                                color: isDark
                                    ? Colors.white10
                                    : const Color(0xFFF1F5F9),
                              ),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(16),
                                  ),
                                  onTap: widget.onChatTap,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.chat_bubble_outline_rounded,
                                          size: 16,
                                          color: isDark
                                              ? Colors.white70
                                              : const Color(0xFF334155),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'Chat with rider or customer (${trackedOrder.id})',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF0F172A),
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 18,
                                          color: isDark
                                              ? Colors.white54
                                              : const Color(0xFF475569),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMapButton({
    required IconData icon,
    required String tooltip,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(8),
        elevation: 2,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 18,
              color: isDark ? Colors.white70 : const Color(0xFF1E293B),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminTrackerRingPainter extends CustomPainter {
  final double progress;
  const _AdminTrackerRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.135;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;

    final trackPaint = Paint()
      ..color = const Color(0xFFD1FAE5)
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = const Color(0xFF10B981)
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final sweep = 2 * pi * progress.clamp(0.18, 0.98);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      sweep,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AdminTrackerRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _AdminFleetRoutesPainter extends CustomPainter {
  final List<Map<String, dynamic>> routes;
  const _AdminFleetRoutesPainter({required this.routes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final r in routes) {
      final pts = r['points'] as List<Offset>;
      final isSelected = r['isSelected'] == true;
      if (pts.length < 2) continue;

      final casing = Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = isSelected ? 8.0 : 5.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      final line = Paint()
        ..color = isSelected ? const Color(0xFF0284C7) : const Color(0xFF38BDF8)
        ..strokeWidth = isSelected ? 4.8 : 3.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(path, casing);
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(covariant _AdminFleetRoutesPainter oldDelegate) => true;
}
