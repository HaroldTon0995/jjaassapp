import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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

  /// Calls the customer's phone number.
  static Future<bool> callPhone(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleanPhone');
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri);
    }
    return false;
  }

  /// Launches Google Maps turn-by-turn navigation directly in one tap
  /// (without showing Waze or Call Customer options).
  static void showNavigationSheet(
    BuildContext context, {
    double? lat,
    double? lng,
    required String customerName,
    required String address,
    String? phone,
  }) {
    openGoogleMapsNavigation(
      lat: lat,
      lng: lng,
      address: address,
    );
  }
}
