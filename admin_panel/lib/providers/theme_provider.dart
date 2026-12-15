import 'package:flutter/material.dart';
import '../services/inventory_storage_stub.dart'
    if (dart.library.js_interop) '../services/inventory_storage_web.dart'
    if (dart.library.html) '../services/inventory_storage_web.dart';

/// Persists and broadcasts the Admin Panel appearance mode (Daylight vs Dark).
class ThemeProvider extends ChangeNotifier {
  static const String _storageKey = 'jjaass_admin_theme_mode_v1';

  ThemeMode _themeMode = ThemeMode.light;

  ThemeProvider() {
    _loadSavedTheme();
  }

  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  void _loadSavedTheme() {
    final saved = InventoryStorageImpl.getString(_storageKey);
    if (saved == 'dark') {
      _themeMode = ThemeMode.dark;
    } else {
      _themeMode = ThemeMode.light;
    }
  }

  void setDarkMode(bool enabled) {
    final next = enabled ? ThemeMode.dark : ThemeMode.light;
    if (_themeMode == next) return;
    _themeMode = next;
    InventoryStorageImpl.saveString(_storageKey, enabled ? 'dark' : 'light');
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    setDarkMode(mode == ThemeMode.dark);
  }
}
