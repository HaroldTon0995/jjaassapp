import 'dart:convert';
import 'customer_location_storage_stub.dart'
    if (dart.library.js_interop) 'customer_location_storage_web.dart'
    if (dart.library.html) 'customer_location_storage_web.dart'
    if (dart.library.io) 'customer_location_storage_io.dart';

class LoginLockoutState {
  final String email;
  final int remainingSeconds;
  final int attempts;

  const LoginLockoutState({
    required this.email,
    required this.remainingSeconds,
    required this.attempts,
  });
}

/// Persists active login lockout state across app restarts and web reloads.
class LoginLockoutStorage {
  static const String _storageKey = 'jjaass_mobile_login_lockout_v1';

  static Future<void> saveLockout({
    required String email,
    required int remainingSeconds,
    required int attempts,
  }) async {
    if (remainingSeconds <= 0) {
      await clearLockout();
      return;
    }
    final lockedUntilMs =
        DateTime.now().millisecondsSinceEpoch + (remainingSeconds * 1000);
    await LocationStoragePlatform.saveString(
      _storageKey,
      jsonEncode({
        'email': email.trim(),
        'lockedUntilMs': lockedUntilMs,
        'attempts': attempts,
      }),
    );
  }

  static Future<LoginLockoutState?> loadActiveLockout() async {
    try {
      final raw = await LocationStoragePlatform.getString(_storageKey);
      if (raw == null || raw.isEmpty) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final lockedUntilMs = (data['lockedUntilMs'] as num?)?.toInt() ?? 0;
      final remainingMs =
          lockedUntilMs - DateTime.now().millisecondsSinceEpoch;
      if (remainingMs <= 0) {
        await clearLockout();
        return null;
      }
      return LoginLockoutState(
        email: (data['email'] ?? '').toString(),
        remainingSeconds: (remainingMs / 1000).ceil(),
        attempts: (data['attempts'] as num?)?.toInt() ?? 3,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLockout() async {
    await LocationStoragePlatform.removeKey(_storageKey);
  }
}
