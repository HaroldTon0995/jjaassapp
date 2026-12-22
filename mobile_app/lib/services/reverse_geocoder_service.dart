import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/constants/app_constants.dart';

/// Cached Mapbox reverse-geocoding helper that resolves GPS coordinates
/// into a human-readable Barangay / Place name (e.g. "Brgy. Banao, Bacacay")
/// instead of showing a generic "Pinned Location" label.
class ReverseGeocoderService {
  static final Map<String, String> _cache = {};
  static final Map<String, Future<String?>> _inFlight = {};

  static String _key(double lat, double lng) =>
      '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';

  /// Returns a cached place name synchronously if already resolved.
  static String? getCached(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    return _cache[_key(lat, lng)];
  }

  /// Resolves [lat], [lng] to a short barangay/place label and caches it.
  static Future<String?> resolvePlaceName(double lat, double lng) {
    final k = _key(lat, lng);
    final hit = _cache[k];
    if (hit != null) return Future<String?>.value(hit);
    final existing = _inFlight[k];
    if (existing != null) return existing;

    final fut = _fetchPlaceName(lat, lng, k);
    _inFlight[k] = fut;
    fut.whenComplete(() => _inFlight.remove(k));
    return fut;
  }

  static Future<String?> _fetchPlaceName(
    double lat,
    double lng,
    String cacheKey,
  ) async {
    final token = AppConstants.mapboxAccessToken;
    if (token.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://api.mapbox.com/geocoding/v5/mapbox.places/'
          '${lng.toStringAsFixed(5)},${lat.toStringAsFixed(5)}.json'
          '?types=neighborhood,locality,place&limit=3&access_token=$token',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 5));
        if (res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final features = data['features'] as List<dynamic>? ?? [];
          String? neighborhood;
          String? locality;
          String? place;
          for (final raw in features) {
            final f = raw as Map<String, dynamic>;
            final types = (f['place_type'] as List<dynamic>? ?? [])
                .map((e) => e.toString())
                .toList();
            final text = (f['text'] ?? '').toString().trim();
            if (text.isEmpty) continue;
            if (types.contains('neighborhood') && neighborhood == null) {
              neighborhood = text;
            } else if (types.contains('locality') && locality == null) {
              locality = text;
            } else if (types.contains('place') && place == null) {
              place = text;
            }
          }
          final primary = neighborhood ?? locality;
          final label = _formatLabel(primary, place);
          if (label != null) {
            _cache[cacheKey] = label;
            return label;
          }
        }
      } catch (_) {}
    }

    return null;
  }

  static String? _formatLabel(String? barangay, String? city) {
    final b = (barangay ?? '').trim();
    final c = (city ?? '').trim();
    if (b.isEmpty && c.isEmpty) return null;
    if (b.isNotEmpty) {
      final hasPrefix = RegExp(r'^(brgy\.?|barangay)\s+', caseSensitive: false)
          .hasMatch(b);
      final formattedB = hasPrefix ? b : 'Brgy. $b';
      if (c.isNotEmpty && !b.toLowerCase().contains(c.toLowerCase())) {
        return '$formattedB, $c';
      }
      return formattedB;
    }
    return c;
  }
}
