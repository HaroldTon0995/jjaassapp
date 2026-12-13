import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileAvatarService {
  static final ValueNotifier<String?> avatarNotifier = ValueNotifier<String?>(
    null,
  );
  static String? _loadedForUserId;
  static final Map<String, MemoryImage> _imageCache = {};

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

  /// Returns a cached [MemoryImage] for a base64/data-URL string so widget
  /// rebuilds across tab/page transitions reuse the same image object identity
  /// instead of re-decoding and flashing.
  static MemoryImage? memoryImageFor(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cached = _imageCache[raw];
    if (cached != null) return cached;
    final bytes = decodeDataUrl(raw);
    if (bytes == null) return null;
    if (_imageCache.length >= 60) {
      _imageCache.remove(_imageCache.keys.first);
    }
    final img = MemoryImage(bytes);
    _imageCache[raw] = img;
    return img;
  }
}
