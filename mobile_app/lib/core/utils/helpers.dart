import 'package:flutter/material.dart';

class Helpers {
  static bool isValidEmail(String email) {
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    return emailRegex.hasMatch(email.trim());
  }

  static bool isValidGmail(String email) {
    final gmailRegex = RegExp(
      r'^[a-zA-Z0-9](?:[a-zA-Z0-9._+-]{0,62}[a-zA-Z0-9])?@gmail\.com$',
      caseSensitive: false,
    );
    return gmailRegex.hasMatch(email.trim());
  }

  static String capitalize(String text) {
    if (text.isEmpty) return text;
    return '${text[0].toUpperCase()}${text.substring(1)}';
  }

  static const List<String> _monthsShort = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Formats a [DateTime] in 12-hour local format: e.g. `Dec 23, 2026 7:30 PM`.
  static String formatDateTime12h(DateTime d) {
    final local = d.toLocal();
    final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final ap = local.hour >= 12 ? 'PM' : 'AM';
    return '${_monthsShort[local.month - 1]} ${local.day}, ${local.year} $h12:$min $ap';
  }

  /// Formats only the time part in 12-hour local format: e.g. `7:30 PM`.
  static String formatTime12h(DateTime d) {
    final local = d.toLocal();
    final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final ap = local.hour >= 12 ? 'PM' : 'AM';
    return '$h12:$min $ap';
  }

  /// Converts raw backend/network/database errors into friendly JJAASS system messages.
  static String toSystemMessage(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty) return fallback;
    final lower = raw.toLowerCase();

    if (lower.contains('invalid login credentials') ||
        lower.contains('invalid_credentials')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please verify your email address before signing in.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('already exists')) {
      return 'An account with this email already exists.';
    }
    if (lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        lower.contains('over_email_send_rate_limit')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (lower.contains('socketexception') ||
        lower.contains('clientexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('network') ||
        lower.contains('timed out') ||
        lower.contains('timeout') ||
        lower.contains('xmlhttprequest')) {
      return 'Unable to connect right now. Please check your internet connection and try again.';
    }
    if (lower.contains('jwt') ||
        lower.contains('session expired') ||
        lower.contains('unauthorized') ||
        lower.contains('not authenticated')) {
      return 'Your session expired. Please sign in again.';
    }
    if (lower.contains('postgrestexception') ||
        lower.contains('authapiexception') ||
        lower.contains('authexception') ||
        lower.contains('functionexception') ||
        lower.contains('supabase') ||
        lower.contains('postgres') ||
        lower.contains('row-level security') ||
        lower.contains('permission denied') ||
        lower.contains('statuscode') ||
        lower.contains('http://') ||
        lower.contains('https://') ||
        lower.contains('stacktrace')) {
      return fallback;
    }

    return raw;
  }

  static void showSnackBar(BuildContext context, String message, {bool isError = false}) {
    final safeMessage = isError
        ? toSystemMessage(message, fallback: 'Action could not be completed. Please try again.')
        : message;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          safeMessage,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        backgroundColor: isError ? Colors.redAccent : Colors.greenAccent.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}
