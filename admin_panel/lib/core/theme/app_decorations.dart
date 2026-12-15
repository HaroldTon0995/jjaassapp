import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Shared shadow presets for JJAASS Water Market Admin Panel.
class AppShadows {
  static List<BoxShadow> get soft => [
        BoxShadow(
          color: AppTheme.navyColor.withValues(alpha: 0.06),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get floating => [
        BoxShadow(
          color: AppTheme.navyColor.withValues(alpha: 0.1),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> tinted(Color color) => [
        BoxShadow(
          color: color.withValues(alpha: 0.25),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ];
}

/// Shared BoxDecoration & InputDecoration presets for JJAASS Water Market.
class AppDecorations {
  static BoxDecoration card({
    bool isDark = false,
    Color? borderColor,
    Color? backgroundColor,
    double borderRadius = AppRadius.lg,
  }) {
    return BoxDecoration(
      color: backgroundColor ??
          (isDark ? AppTheme.darkSurface : AppTheme.lightSurface),
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(
        color: borderColor ??
            (isDark ? AppTheme.darkBorder : AppTheme.borderColor),
        width: 1.2,
      ),
      boxShadow: isDark ? const [] : AppShadows.soft,
    );
  }

  static BoxDecoration searchBar({bool isDark = false}) {
    return BoxDecoration(
      color: isDark ? AppTheme.darkSurfaceElevated : AppTheme.lightBg,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(
        color: isDark ? AppTheme.darkBorder : AppTheme.borderColor,
      ),
    );
  }

  static BoxDecoration statusBadge(Color color) {
    return BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: AppRadius.pillBorder,
      border: Border.all(
        color: color.withValues(alpha: 0.35),
        width: 1,
      ),
    );
  }

  static BoxDecoration botChatBubble({bool isDark = false}) {
    return BoxDecoration(
      color: isDark ? AppTheme.darkSurfaceElevated : AppTheme.infoLight,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(4),
        topRight: Radius.circular(AppRadius.lg),
        bottomLeft: Radius.circular(AppRadius.lg),
        bottomRight: Radius.circular(AppRadius.lg),
      ),
      border: Border.all(
        color: AppTheme.secondaryColor.withValues(alpha: 0.35),
        width: 1,
      ),
    );
  }

  static const BoxDecoration userChatBubble = BoxDecoration(
    gradient: LinearGradient(
      colors: [AppTheme.navyColor, AppTheme.primaryColor],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(AppRadius.lg),
      topRight: Radius.circular(4),
      bottomLeft: Radius.circular(AppRadius.lg),
      bottomRight: Radius.circular(AppRadius.lg),
    ),
  );

  static InputDecoration input({
    bool isDark = false,
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: isDark ? AppTheme.darkMutedText : AppTheme.mutedText,
        fontSize: 13.5,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: isDark ? AppTheme.darkSurfaceElevated : Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 14,
      ),
      border: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: BorderSide(
          color: isDark ? AppTheme.darkBorder : AppTheme.borderColor,
          width: 1.2,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: BorderSide(
          color: isDark ? AppTheme.darkBorder : AppTheme.borderColor,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.8),
      ),
    );
  }
}
