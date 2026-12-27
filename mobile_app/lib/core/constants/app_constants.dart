import 'dart:math';

class AppConstants {
  // App general info
  static const String appName = 'JJAASSApp';

  // Role Names
  static const String roleCustomer = 'customer';
  static const String roleDriver = 'driver';
  static const String roleAdmin = 'admin';

  // Mock latencies and timings
  static const Duration apiMockDelay = Duration(milliseconds: 800);
  static const Duration splashDelay = Duration(seconds: 2);

  // Layout limits & Padding values
  static const double paddingSmall = 8.0;
  static const double paddingMedium = 16.0;
  static const double paddingLarge = 24.0;
  static const double borderRadius = 12.0;

  // Shared Preferences or Storage Keys (if needed)
  static const String keyUserRole = 'user_role';
  static const String keyIsLoggedIn = 'is_logged_in';

  // Supabase Configuration
  // IMPORTANT: Replace these placeholders with your actual Supabase project credentials.
  static const String supabaseUrl = 'https://iahwdukcdgtrxomigjth.supabase.co';
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImlhaHdkdWtjZGd0cnhvbWlnanRoIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM4OTI2NDMsImV4cCI6MjA5OTQ2ODY0M30.hsYowVzhwKSGdfaGn_Qlpz2dGQpky15dLNuXbmwV7V8';

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && !supabaseUrl.contains('YOUR_SUPABASE');

  // Xendit Payment Gateway Configuration
  // Secret key (XENDIT_SECRET_KEY) is stored server-side in Supabase Edge Function secrets.

  // Google reCAPTCHA v2 Configuration
  // Get your Site Key (v2 "I'm not a robot" Checkbox) at: https://www.google.com/recaptcha/admin
  // Secret key (RECAPTCHA_SECRET_KEY) is stored server-side in Supabase Edge Function secrets.
  static const String recaptchaSiteKey = String.fromEnvironment(
    'RECAPTCHA_SITE_KEY',
    defaultValue: '6LfDdjYuAAAAAOaVtw9HbFpdHH7Z0lo-sd4ErbTh',
  );
  // Hosted URL of recaptcha.html (used by Android WebView)
  static const String recaptchaBridgeUrl = String.fromEnvironment(
    'RECAPTCHA_BRIDGE_URL',
    defaultValue: 'https://jjaassapp-adminpanel.vercel.app/recaptcha',
  );
  static bool get isRecaptchaConfigured => recaptchaSiteKey.trim().isNotEmpty;

  // Gemini API Configuration for AquaBot Support
  // Get your free Gemini API key at: https://aistudio.google.com/app/apikey
  // You can paste your key here, pass --dart-define=GEMINI_API_KEY=your_key,
  // or set it directly inside the AquaBot chat header in the app.
  static const String geminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY',
    defaultValue: '',
  );

  // Mapbox Public Access Token for Maps & Directions API
  static const String mapboxAccessToken = String.fromEnvironment(
    'MAPBOX_ACCESS_TOKEN',
    defaultValue:
        'pk.eyJ1IjoiaGFyb2xkYm9yYm8wOTA4IiwiYSI6ImNtd2cwM2lseDBlNDgyenM5aHpzdjEzeGwifQ.nQyHfUgRtfXRwPN4Vtc24A',
  );

  static String mapboxTileUrl(int z, int x, int y, {bool satellite = false}) {
    final style = satellite ? 'satellite-streets-v12' : 'streets-v12';
    return 'https://api.mapbox.com/styles/v1/mapbox/$style/tiles/256/$z/$x/$y@2x?access_token=$mapboxAccessToken';
  }

  // Exact Business Origin Coordinates: 7R96+J8H, Bacacay, Albay
  static const String defaultStationPlusCode = '7R96+J8H, Bacacay, Albay';
  static const double defaultStationLat = 13.269063;
  static const double defaultStationLng = 123.810859;

  static String stationPlusCode = defaultStationPlusCode;
  static double stationLat = defaultStationLat;
  static double stationLng = defaultStationLng;

  static void updateStationOrigin({
    required double lat,
    required double lng,
    String? plusCode,
  }) {
    stationLat = lat;
    stationLng = lng;
    if (plusCode != null && plusCode.trim().isNotEmpty) {
      stationPlusCode = plusCode.trim();
    }
  }

  static void resetStationOrigin() {
    stationLat = defaultStationLat;
    stationLng = defaultStationLng;
    stationPlusCode = defaultStationPlusCode;
  }

  static double calculateDistanceKm(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const p = 0.017453292519943295;
    final a =
        0.5 -
        cos((lat2 - lat1) * p) / 2 +
        cos(lat1 * p) * cos(lat2 * p) * (1 - cos((lng2 - lng1) * p)) / 2;
    return 12742 * asin(sqrt(a));
  }

  // Delivery & Island Area Fee Configuration (both editable from Admin → Inventory)
  static const double defaultMainlandDeliveryFee = 0.0;
  static double mainlandDeliveryFee = defaultMainlandDeliveryFee;

  static const double defaultIslandAreaFee = 10.0;
  static double islandAreaFee = defaultIslandAreaFee;

  static void updateMainlandDeliveryFee(double newFee) {
    mainlandDeliveryFee = newFee < 0 ? 0.0 : newFee;
  }

  static void resetMainlandDeliveryFee() {
    mainlandDeliveryFee = defaultMainlandDeliveryFee;
  }

  static const List<String> islandBarangays = [
    'sula',
    'cabasan',
    'cagbulacao',
    'cagraray',
    'cajogutan',
    'cawayan',
    'mataas',
    'misibis',
    'namanday',
    'napao',
    'pigcobohan',
    'san pablo',
    'san pedro',
    'tambilagao',
    'tambongon',
    'tambognon',
    'tanagan',
    'vinisitahan-napao',
    'vinisitahan napao',
    'batan',
  ];

  /// Eastern longitude threshold starting at Sula, Bacacay (bbox min lng: 123.846958).
  static const double sulaIslandMinLng = 123.847;

  static bool isIslandAreaAddress(String deliveryAddress) {
    final lower = deliveryAddress.toLowerCase();
    if (lower.isEmpty) return false;
    // Explicitly exclude mainland Vinisitahan-Basud
    if (lower.contains('vinisitahan-basud') && !lower.contains('napao')) {
      return false;
    }
    if (lower.contains('(island)') ||
        lower.contains('cagraray island') ||
        lower.contains('batan island')) {
      return true;
    }
    for (final brgy in islandBarangays) {
      if (lower.contains(brgy)) return true;
    }
    return false;
  }

  /// Checks BOTH the resolved Barangay name and the raw pin coordinates
  /// (Sula, Bacacay starts at lng >= 123.847) so Island fees apply immediately.
  static bool isIslandAreaLocation({
    String deliveryAddress = '',
    double? lat,
    double? lng,
  }) {
    if (isIslandAreaAddress(deliveryAddress)) return true;
    if (lat != null &&
        lng != null &&
        lat >= 13.20 &&
        lat <= 13.38 &&
        lng >= sulaIslandMinLng) {
      return true;
    }
    return false;
  }

  static void updateIslandAreaFee(double newFee) {
    islandAreaFee = newFee < 0 ? 0.0 : newFee;
  }

  static void resetIslandAreaFee() {
    islandAreaFee = defaultIslandAreaFee;
  }

  static double calculateDistanceKmFromStation({
    double? destLat,
    double? destLng,
    required String deliveryAddress,
  }) {
    double targetLat = destLat ?? stationLat;
    double targetLng = destLng ?? stationLng;
    if (destLat == null || destLng == null) {
      final addr = deliveryAddress.toLowerCase();
      if (addr.contains('bacacay')) {
        targetLat = 13.2925;
        targetLng = 123.7917;
      }
    }
    return max(
      0.0,
      calculateDistanceKm(stationLat, stationLng, targetLat, targetLng),
    );
  }

  static double calculateIslandAreaFee({
    required String deliveryAddress,
    double? lat,
    double? lng,
    bool isWalkIn = false,
    bool isFreeSwap = false,
  }) {
    if (isWalkIn || isFreeSwap) return 0.0;
    return isIslandAreaLocation(
      deliveryAddress: deliveryAddress,
      lat: lat,
      lng: lng,
    )
        ? islandAreaFee
        : 0.0;
  }

  static double extractIslandFeeFromNote(String? note) {
    if (note == null || note.isEmpty) return 0.0;
    final match = RegExp(
      r'\[ISLAND_FEE:(\d+(?:\.\d+)?)\]',
    ).firstMatch(note);
    if (match == null) return 0.0;
    return double.tryParse(match.group(1) ?? '') ?? 0.0;
  }

  static ({double mainlandFee, double islandFee}) extractFeeBreakdownFromNote(
    String? note,
  ) {
    if (note == null || note.isEmpty) {
      return (mainlandFee: 0.0, islandFee: 0.0);
    }
    final mainlandMatch = RegExp(
      r'\[DELIVERY_FEE:(\d+(?:\.\d+)?)\]',
    ).firstMatch(note);
    final islandMatch = RegExp(
      r'\[ISLAND_FEE:(\d+(?:\.\d+)?)\]',
    ).firstMatch(note);
    return (
      mainlandFee: mainlandMatch != null
          ? (double.tryParse(mainlandMatch.group(1) ?? '') ?? 0.0)
          : 0.0,
      islandFee: islandMatch != null
          ? (double.tryParse(islandMatch.group(1) ?? '') ?? 0.0)
          : 0.0,
    );
  }

  static String calculateDistanceLabelFromStation(
    double? destLat,
    double? destLng,
    String deliveryAddress,
  ) {
    final km = calculateDistanceKmFromStation(
      destLat: destLat,
      destLng: destLng,
      deliveryAddress: deliveryAddress,
    );
    return '${max(0.2, km).toStringAsFixed(1)} km';
  }
}
