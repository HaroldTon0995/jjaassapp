import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/helpers.dart';
import '../models/order_model.dart';

/// Privacy-safe bottom sheet showing the full receipt, status details,
/// 12-hour timestamps, fee breakdown, and a static drop-off pin map
/// whenever a Customer or Driver taps a previous delivery.
///
/// Never exposes the driver's live GPS location after delivery ends.
class PastDeliveryDetailSheet extends StatelessWidget {
  final OrderModel order;
  final bool isDriver;
  final VoidCallback? onOrderAgain;

  const PastDeliveryDetailSheet({
    super.key,
    required this.order,
    this.isDriver = false,
    this.onOrderAgain,
  });

  static Future<void> show(
    BuildContext context, {
    required OrderModel order,
    bool isDriver = false,
    VoidCallback? onOrderAgain,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PastDeliveryDetailSheet(
        order: order,
        isDriver: isDriver,
        onOrderAgain: onOrderAgain,
      ),
    );
  }

  ({double lat, double lng})? get _dropOffCoords {
    if (order.latitude != null &&
        order.longitude != null &&
        order.latitude != 0 &&
        order.longitude != 0) {
      return (lat: order.latitude!, lng: order.longitude!);
    }
    return OrderModel.parseCoordsFromAddress(order.deliveryAddress);
  }

  String _staticMapUrl(double lat, double lng, bool isDark) {
    final style = isDark ? 'dark-v11' : 'streets-v12';
    final pin = 'pin-s+0284c7(${lng.toStringAsFixed(5)},${lat.toStringAsFixed(5)})';
    return 'https://api.mapbox.com/styles/v1/mapbox/$style/static/'
        '$pin/${lng.toStringAsFixed(5)},${lat.toStringAsFixed(5)},15,0/640x280@2x'
        '?access_token=${AppConstants.mapboxAccessToken}';
  }

  Future<void> _openPinInGoogleMaps(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final isFailed = order.orderStatus == OrderStatus.cancelled;
    final isCollection =
        order.isCollectionJob ||
        order.id.toUpperCase().startsWith('#COL') ||
        order.waterType.toLowerCase().contains('collection');
    final accentColor = isFailed
        ? const Color(0xFFDC2626)
        : (isCollection
              ? const Color(0xFF0284C7)
              : const Color(0xFF10B981));
    final statusLabel = isFailed
        ? order.statusDisplayLabel
        : (isCollection ? 'Collected' : 'Delivered');

    final fees = AppConstants.extractFeeBreakdownFromNote(order.deliveryNote);
    final subtotal = (order.totalAmount - fees.mainlandFee - fees.islandFee)
        .clamp(0.0, double.infinity);
    final coords = _dropOffCoords;

    final placedStr = Helpers.formatDateTime12h(order.createdAt);
    final completedStr = order.completedAt != null
        ? Helpers.formatDateTime12h(order.completedAt!)
        : null;

    final cleanNote = (order.deliveryNote ?? '')
        .replaceAll(RegExp(r'\s*\[[^\]]+\]'), '')
        .replaceAll(RegExp(r'^[•\s]+|[•\s]+$'), '')
        .trim();

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: AppTheme.surfaceOf(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            border: Border.all(color: AppTheme.borderOf(context)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.mutedOf(context).withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
                  children: [
                    // Header row
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isFailed
                                ? Icons.cancel_rounded
                                : (isCollection
                                      ? Icons.recycling_rounded
                                      : Icons.check_circle_rounded),
                            color: accentColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.id.startsWith('#')
                                    ? order.id
                                    : 'Order #${order.id}',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.headingOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                placedStr,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Unsuccessful reason banner
                    if (order.isUnsuccessful &&
                        (order.unsuccessfulReason != null ||
                            order.unsuccessfulNote != null)) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.dangerBgOf(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppTheme.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.report_problem_rounded,
                              size: 18,
                              color: AppTheme.dangerTextOf(context),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Reason: ${order.unsuccessfulReason ?? 'Delivery Failed'}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.dangerTextOf(context),
                                    ),
                                  ),
                                  if ((order.unsuccessfulNote ?? '')
                                      .trim()
                                      .isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      order.unsuccessfulNote!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.textOf(context),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Static drop-off map (privacy-safe)
                    if (coords != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: SizedBox(
                          height: 170,
                          width: double.infinity,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                _staticMapUrl(coords.lat, coords.lng, isDark),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  color: AppTheme.subtleBgOf(context),
                                  alignment: Alignment.center,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.location_on_rounded,
                                        color: AppTheme.primaryColor,
                                        size: 32,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        order.displayAddress,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.mutedOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.push_pin_rounded,
                                        color: Colors.white,
                                        size: 12,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Saved Drop-Off Pin (Not Live)',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Details card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.subtleBgOf(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.borderSubtleOf(context)),
                      ),
                      child: Column(
                        children: [
                          _detailRow(
                            context,
                            isDriver ? 'Customer' : 'Rider',
                            isDriver
                                ? order.customerName
                                : ((order.driverName ?? '').trim().isNotEmpty
                                      ? order.driverName!
                                      : 'Station Dispatch'),
                          ),
                          _detailRow(
                            context,
                            'Address',
                            order.displayAddress,
                          ),
                          _detailRow(
                            context,
                            'Items',
                            order.itemsSummary,
                          ),
                          _detailRow(
                            context,
                            'Placed',
                            placedStr,
                          ),
                          if (completedStr != null)
                            _detailRow(
                              context,
                              isFailed ? 'Ended' : 'Completed',
                              completedStr,
                            ),
                          _detailRow(
                            context,
                            'Payment',
                            '${order.paymentMethod} • ${order.paymentStatus}',
                          ),
                          if (cleanNote.isNotEmpty)
                            _detailRow(context, 'Note', cleanNote),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Itemized receipt
                    if (!isCollection)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.infoBgOf(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppTheme.primaryColor.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Column(
                          children: [
                            if (fees.mainlandFee > 0 || fees.islandFee > 0) ...[
                              _priceRow(
                                context,
                                'Subtotal',
                                '₱${subtotal.toStringAsFixed(2)}',
                              ),
                              if (fees.mainlandFee > 0)
                                _priceRow(
                                  context,
                                  'Delivery Fee (Bacacay)',
                                  '₱${fees.mainlandFee.toStringAsFixed(2)}',
                                ),
                              if (fees.islandFee > 0)
                                _priceRow(
                                  context,
                                  'Island Area Fee (Sula+)',
                                  '₱${fees.islandFee.toStringAsFixed(2)}',
                                ),
                              Divider(
                                height: 14,
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.2,
                                ),
                              ),
                            ],
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'TOTAL',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                    color: AppTheme.infoTextOf(context),
                                  ),
                                ),
                                Text(
                                  '₱${order.totalAmount.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    color: AppTheme.headingOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),

                    // Action buttons
                    Row(
                      children: [
                        if (isDriver && coords != null) ...[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () =>
                                  _openPinInGoogleMaps(coords.lat, coords.lng),
                              icon: const Icon(Icons.map_outlined, size: 17),
                              label: const Text('Open Pin in Maps'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (!isDriver && onOrderAgain != null) ...[
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                onOrderAgain!();
                              },
                              icon: const Icon(Icons.replay_rounded, size: 17),
                              label: const Text('Order Again'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text('Close'),
                          ),
                        ),
                      ],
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

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.mutedOf(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.mutedOf(context),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textOf(context),
            ),
          ),
        ],
      ),
    );
  }
}
