import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminAuditService {
  static const int maxPermitBytes = 5 * 1024 * 1024; // 5 MB

  /// Validates that uploaded permit bytes are <= 5 MB and match PNG, JPEG, or WebP magic headers.
  static bool isValidPermitImage(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > maxPermitBytes) {
      return false;
    }
    // PNG: 89 50 4E 47
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  /// Masks a Supabase project URL so the full project ref is not exposed in UI/screenshots.
  static String maskSupabaseEndpoint(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.host.isEmpty) {
      return 'Configured (Masked)';
    }
    final host = uri.host;
    final dotIdx = host.indexOf('.');
    if (dotIdx <= 4) {
      return '${uri.scheme}://••••${dotIdx >= 0 ? host.substring(dotIdx) : ''}';
    }
    final prefix = host.substring(0, 4);
    final suffix = host.substring(dotIdx);
    return '${uri.scheme}://$prefix••••$suffix';
  }

  /// Records an immutable admin audit entry in Supabase (fails silently if table not yet migrated).
  static Future<void> logAction({
    required String action,
    Map<String, dynamic> details = const {},
  }) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      await client.from('admin_audit_logs').insert({
        'admin_id': user.id,
        'admin_email': user.email,
        'action': action,
        'details': details,
      });
    } catch (e) {
      debugPrint('AdminAuditService.logAction skipped: $e');
    }
  }
}
