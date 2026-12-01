import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PasswordEligibility {
  final bool allowed;
  final int remainingDays;
  final DateTime? nextAllowedAt;

  const PasswordEligibility({
    required this.allowed,
    required this.remainingDays,
    this.nextAllowedAt,
  });
}

class PasswordUpdateService {
  static const int cooldownDays = 30;

  static Future<PasswordEligibility> checkEligibility() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      return const PasswordEligibility(allowed: false, remainingDays: 0);
    }

    try {
      final res = await client.rpc('check_password_update_eligibility');
      if (res is List && res.isNotEmpty && res.first is Map) {
        final row = res.first as Map;
        final allowed = row['allowed'] == true;
        final remaining = (row['remaining_days'] as num?)?.toInt() ?? 0;
        final nextRaw = row['next_allowed_at']?.toString();
        final nextAt = nextRaw != null ? DateTime.tryParse(nextRaw) : null;
        return PasswordEligibility(
          allowed: allowed,
          remainingDays: remaining,
          nextAllowedAt: nextAt,
        );
      }
    } catch (e) {
      debugPrint('check_password_update_eligibility RPC fallback: $e');
    }

    // Fallback: query public.profiles directly if RPC is not yet migrated
    try {
      final row = await client
          .from('profiles')
          .select('password_updated_at')
          .eq('id', user.id)
          .maybeSingle();
      final raw = row?['password_updated_at']?.toString();
      if (raw != null && raw.isNotEmpty) {
        final lastUpdated = DateTime.tryParse(raw);
        if (lastUpdated != null) {
          final unlockAt = lastUpdated.add(const Duration(days: cooldownDays));
          final now = DateTime.now().toUtc();
          if (now.isBefore(unlockAt.toUtc())) {
            final diffHours = unlockAt.toUtc().difference(now).inHours;
            final days = ((diffHours / 24).ceil()).clamp(1, cooldownDays);
            return PasswordEligibility(
              allowed: false,
              remainingDays: days,
              nextAllowedAt: unlockAt.toLocal(),
            );
          }
        }
      }
    } catch (e) {
      debugPrint('profiles password_updated_at fallback skipped: $e');
    }

    return const PasswordEligibility(allowed: true, remainingDays: 0);
  }

  static Future<void> updatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    final email = user?.email?.trim() ?? '';
    if (user == null || email.isEmpty) {
      throw Exception('You must be signed in to update your password.');
    }

    final eligibility = await checkEligibility();
    if (!eligibility.allowed) {
      final dateLabel = eligibility.nextAllowedAt != null
          ? ' (available on ${eligibility.nextAllowedAt!.toLocal().toString().split(' ').first})'
          : '';
      throw Exception(
        'Password can only be updated once every 30 days. Please wait ${eligibility.remainingDays} more day(s)$dateLabel.',
      );
    }

    // Re-verify current password before updating
    try {
      await client.auth.signInWithPassword(
        email: email,
        password: currentPassword,
      );
    } catch (_) {
      throw Exception('Current password is incorrect.');
    }

    await client.auth.updateUser(UserAttributes(password: newPassword));

    await recordPasswordUpdatedBestEffort();
  }

  static Future<void> recordPasswordUpdatedBestEffort() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;
    try {
      await client.rpc('record_password_updated');
    } catch (_) {
      try {
        await client
            .from('profiles')
            .update({'password_updated_at': DateTime.now().toUtc().toIso8601String()})
            .eq('id', user.id);
      } catch (e) {
        debugPrint('recordPasswordUpdatedBestEffort skipped: $e');
      }
    }
  }
}
