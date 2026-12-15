import 'package:flutter/material.dart';
import '../services/customer_location_storage_stub.dart'
    if (dart.library.js_interop) '../services/customer_location_storage_web.dart'
    if (dart.library.html) '../services/customer_location_storage_web.dart'
    if (dart.library.io) '../services/customer_location_storage_io.dart';

/// Persists and broadcasts the Mobile App appearance mode (Daylight vs Dark).
class ThemeProvider extends ChangeNotifier {
  static const String _storageKey = 'jjaass_mobile_theme_mode_v1';

  ThemeMode _themeMode = ThemeMode.light;

  ThemeProvider() {
    _loadSavedTheme();
  }

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  Future<void> _loadSavedTheme() async {
    final saved = await LocationStoragePlatform.getString(_storageKey);
    if (saved == 'dark' && _themeMode != ThemeMode.dark) {
      _themeMode = ThemeMode.dark;
      notifyListeners();
    }
  }

  Future<void> setDarkMode(bool enabled) async {
    final next = enabled ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode == next) return;
    _themeMode = next;
    notifyListeners();
    await LocationStoragePlatform.saveString(
      _storageKey,
      enabled ? 'dark' : 'light',
    );
  }

  Future<void> setThemeMode(ThemeMode mode) =>
      setDarkMode(mode == ThemeMode.dark);
}
