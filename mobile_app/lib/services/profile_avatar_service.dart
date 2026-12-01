import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileAvatarService {
  static final ValueNotifier<String?> avatarNotifier = ValueNotifier<String?>(
    null,
  );
  static String? _loadedForUserId;

  static Future<void> loadAvatar({bool force = false}) async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        avatarNotifier.value = null;
        _loadedForUserId = null;
        return;
      }
      if (!force && _loadedForUserId == user.id) return;
      _loadedForUserId = user.id;

      final row = await client
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      final url = row?['avatar_url']?.toString().trim();
      avatarNotifier.value = (url != null && url.isNotEmpty) ? url : null;
    } catch (e) {
      debugPrint('ProfileAvatarService.loadAvatar skipped: $e');
    }
  }

  static Future<void> saveAvatarDataUrl(String dataUrl) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      throw Exception('You must be signed in to update your profile photo.');
    }

    await client
        .from('profiles')
        .update({'avatar_url': dataUrl})
        .eq('id', user.id);
    _loadedForUserId = user.id;
    avatarNotifier.value = dataUrl;
  }

  static Future<void> removeAvatar() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    await client
        .from('profiles')
        .update({'avatar_url': null})
        .eq('id', user.id);
    _loadedForUserId = user.id;
    avatarNotifier.value = null;
  }

  static Uint8List? decodeDataUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final b64 = raw.contains(',') ? raw.split(',').last : raw;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}
