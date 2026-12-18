import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/theme/app_theme.dart';
import '../models/order_model.dart';

class NavigationLauncher {
  static String _cleanDisplayAddress(String raw) {
    return raw
        .replaceAll(RegExp(r'\[[^\]]+\]'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static String _buildBacacayAddressQuery(String address) {
    final cleaned = _cleanDisplayAddress(address)
        .replaceAll(
          RegExp(
            r'\((?:GPS:\s*)?-?\d+(?:\.\d+)?\s*,\s*-?\d+(?:\.\d+)?\)',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'Pinned GPS Delivery', caseSensitive: false), '')
        .trim();
    if (cleaned.isEmpty) {
      return 'Bacacay, Albay, Philippines';
    }
    final lower = cleaned.toLowerCase();
    if (lower.contains('albay') || lower.contains('philippines')) {
      return cleaned;
    }
    if (lower.contains('bacacay')) {
      return '$cleaned, Albay, Philippines';
    }
    return '$cleaned, Bacacay, Albay, Philippines';
  }

  /// Resolves the exact pinned coordinates from explicit [lat]/[lng] or embedded
  /// `(lat, lng)` / `(GPS: lat, lng)` inside [address]. Never falls back to Manila.
  static ({double lat, double lng})? resolvePinnedCoords({
    double? lat,
    double? lng,
    String? address,
  }) {
    if (lat != null && lng != null) {
      return (lat: lat, lng: lng);
    }
    return OrderModel.parseCoordsFromAddress(address);
  }

  /// Launches turn-by-turn navigation in the driver's native Google Maps app
  /// using the exact GPS coordinates pinned by the customer (or their Bacacay, Albay
  /// text address if no GPS pin exists — never Manila).
  static Future<bool> openGoogleMapsNavigation({
    double? lat,
    double? lng,
    String? address,
  }) async {
    final resolved = resolvePinnedCoords(lat: lat, lng: lng, address: address);
    final String destinationParam = resolved != null
        ? '${resolved.lat.toStringAsFixed(6)},${resolved.lng.toStringAsFixed(6)}'
        : Uri.encodeComponent(_buildBacacayAddressQuery(address ?? ''));

    // 1. First attempt: Native Android Google Navigation intent (starts turn-by-turn directly)
    final nativeUri = Uri.parse('google.navigation:q=$destinationParam&mode=d');
    try {
      if (await canLaunchUrl(nativeUri)) {
        return await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    // 2. Second attempt: Google Maps Directions universal web/app URL
    final universalUri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$destinationParam&travelmode=driving',
    );
    try {
      if (await canLaunchUrl(universalUri)) {
        return await launchUrl(universalUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    // 3. Fallback: Search by coordinates or address in web browser
    final fallbackUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$destinationParam',
    );
    return await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
  }

  /// Launches Waze navigation directly to the customer's pinned location
  /// (or searches their Bacacay, Albay address if no GPS pin exists).
  static Future<bool> openWazeNavigation({
    double? lat,
    double? lng,
    String? address,
  }) async {
    final resolved = resolvePinnedCoords(lat: lat, lng: lng, address: address);
    if (resolved != null) {
      final ll =
          '${resolved.lat.toStringAsFixed(6)},${resolved.lng.toStringAsFixed(6)}';
      final nativeUri = Uri.parse('waze://?ll=$ll&navigate=yes');
      try {
        if (await canLaunchUrl(nativeUri)) {
          return await launchUrl(nativeUri, mode: LaunchMode.externalApplication);
        }
      } catch (_) {}

      final webUri = Uri.parse('https://waze.com/ul?ll=$ll&navigate=yes');
      return await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }

    final query = Uri.encodeComponent(_buildBacacayAddressQuery(address ?? ''));
    final nativeSearch = Uri.parse('waze://?q=$query&navigate=yes');
    try {
      if (await canLaunchUrl(nativeSearch)) {
        return await launchUrl(nativeSearch, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    final webSearch = Uri.parse('https://waze.com/ul?q=$query&navigate=yes');
    return await launchUrl(webSearch, mode: LaunchMode.externalApplication);
  }

  /// Calls the customer's phone number.
  static Future<bool> callPhone(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri);
    }
    return false;
  }

  /// Presents a Grab/Foodpanda-style bottom sheet for drivers with quick-action buttons:
  /// - Google Maps Turn-by-Turn
  /// - Waze Navigation
  /// - Call Customer
  static void showNavigationSheet(
    BuildContext context, {
    double? lat,
    double? lng,
    required String customerName,
    required String address,
    String? phone,
  }) {
    final resolved = resolvePinnedCoords(lat: lat, lng: lng, address: address);
    final cleanAddress = _cleanDisplayAddress(address);
    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppTheme.darkSurface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.navigation_rounded,
                      color: AppTheme.primaryColor,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Driver Navigation',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.headingOf(ctx),
                          ),
                        ),
                        Text(
                          'Customer: $customerName',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.mutedOf(ctx),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.pin_drop_rounded,
                          size: 16,
                          color: Color(0xFFE11D48),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            cleanAddress.isNotEmpty
                                ? cleanAddress
                                : 'Bacacay, Albay, Philippines',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textOf(ctx),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      resolved != null
                          ? 'Exact GPS Pin: ${resolved.lat.toStringAsFixed(6)}, ${resolved.lng.toStringAsFixed(6)}'
                          : 'Destination Address: ${_buildBacacayAddressQuery(address)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF0284C7),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // Option 1: Google Maps
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    openGoogleMapsNavigation(
                      lat: resolved?.lat,
                      lng: resolved?.lng,
                      address: address,
                    );
                  },
                  icon: const Icon(Icons.map_rounded, color: Colors.white, size: 20),
                  label: const Text(
                    'Navigate with Google Maps (Voice Directions)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1D63B8),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Option 2: Waze
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    openWazeNavigation(
                      lat: resolved?.lat,
                      lng: resolved?.lng,
                      address: address,
                    );
                  },
                  icon: Icon(
                    Icons.alt_route_rounded,
                    color: AppTheme.headingOf(ctx),
                    size: 20,
                  ),
                  label: Text(
                    'Navigate with Waze',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(ctx),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(
                      color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              if (phone != null && phone.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      callPhone(phone);
                    },
                    icon: const Icon(
                      Icons.phone_rounded,
                      color: Color(0xFF10B981),
                      size: 20,
                    ),
                    label: Text(
                      'Call Customer ($phone)',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(
                        color: Color(0xFF10B981),
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
