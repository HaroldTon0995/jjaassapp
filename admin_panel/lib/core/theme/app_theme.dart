import 'package:flutter/material.dart';

class AppTheme {
  // JJAASS Water Market Logo Brand Colors
  // Deep Navy from "JJAASS" wordmark & upper wave
  static const Color navyColor = Color(0xFF0F2B5C);
  // Rich Azure / Cornflower Blue from water droplet, lower wave & "WATER MARKET"
  static const Color primaryColor = Color(0xFF1D63B8);
  static const Color secondaryColor = Color(0xFF4788D7);
  static const Color accentColor = Color(0xFF0284C7);

  // High-contrast layout & surface colors (inspired by logo's crisp cool-light backdrop)
  static const Color lightBg = Color(0xFFF1F5F9); // Soft cool slate background for card contrast
  static const Color lightSurface = Colors.white;
  static const Color lightText = Color(0xFF0F2B5C); // Deep Navy for maximum readability
  static const Color bodyText = Color(0xFF1E293B); // Slate 800
  static const Color mutedText = Color(0xFF475569); // Slate 600 (readable muted text)
  static const Color borderColor = Color(0xFFCBD5E1); // Clear Slate 300 border
  static const Color borderSubtle = Color(0xFFE2E8F0); // Soft Slate 200 divider/border

  // Semantic Status Colors
  static const Color success = Color(0xFF059669);
  static const Color successLight = Color(0xFFECFDF5);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFFFBEB);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerLight = Color(0xFFFEF2F2);
  static const Color info = primaryColor;
  static const Color infoLight = Color(0xFFEFF6FF);

  // Dark mode palette (high-contrast slate surfaces & crisp light typography)
  static const Color darkBg = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF111827);
  static const Color darkSurfaceElevated = Color(0xFF1E293B);
  static const Color darkText = Color(0xFFF8FAFC);
  static const Color darkBodyText = Color(0xFFE2E8F0);
  static const Color darkMutedText = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF334155);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;
  static Color bgOf(BuildContext context) =>
      isDark(context) ? darkBg : lightBg;
  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : lightSurface;
  static Color surfaceElevatedOf(BuildContext context) =>
      isDark(context) ? darkSurfaceElevated : lightSurface;
  static Color headingOf(BuildContext context) =>
      isDark(context) ? darkText : navyColor;
  static Color textOf(BuildContext context) =>
      isDark(context) ? darkBodyText : bodyText;
  static Color mutedOf(BuildContext context) =>
      isDark(context) ? darkMutedText : mutedText;
  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : borderColor;
  static Color borderSubtleOf(BuildContext context) =>
      isDark(context) ? darkBorder : borderSubtle;
  static Color subtleBgOf(BuildContext context) =>
      isDark(context) ? darkSurfaceElevated : const Color(0xFFF8FAFC);
  static Color infoBgOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF1E3A5F) : infoLight;
  static Color successBgOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF064E3B) : successLight;
  static Color successTextOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
  static Color warningBgOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF451A03) : warningLight;
  static Color warningTextOf(BuildContext context) =>
      isDark(context) ? const Color(0xFFFCD34D) : const Color(0xFF78350F);
  static Color dangerBgOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF450A0A) : dangerLight;
  static Color dangerTextOf(BuildContext context) =>
      isDark(context) ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
  static Color purpleBgOf(BuildContext context) =>
      isDark(context) ? const Color(0xFF2E1065) : const Color(0xFFF3E8FF);
  static Color purpleTextOf(BuildContext context) =>
      isDark(context) ? const Color(0xFFD8B4FE) : const Color(0xFF6B21A8);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      highlightColor: const Color(0xFFE0F2FE),
      splashColor: const Color(0xFFBAE6FD),
      colorScheme: const ColorScheme.light(
        primary: navyColor,
        secondary: primaryColor,
        tertiary: secondaryColor,
        surface: lightSurface,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: bodyText,
      ),
      scaffoldBackgroundColor: lightBg,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: navyColor, fontWeight: FontWeight.w900),
        headlineMedium: TextStyle(color: navyColor, fontWeight: FontWeight.w800),
        headlineSmall: TextStyle(color: navyColor, fontWeight: FontWeight.w800),
        titleLarge: TextStyle(color: navyColor, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: bodyText, fontWeight: FontWeight.w700),
        titleSmall: TextStyle(color: bodyText, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(color: bodyText, fontSize: 15, height: 1.4),
        bodyMedium: TextStyle(color: bodyText, fontSize: 14, height: 1.4),
        bodySmall: TextStyle(color: mutedText, fontSize: 12.5, height: 1.35),
      ),
      cardTheme: CardThemeData(
        color: lightSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(
            color: borderColor,
            width: 1.2,
          ),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: navyColor,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: navyColor,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderColor, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: borderColor, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: navyColor, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
        ),
        labelStyle: const TextStyle(
          color: mutedText,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        hintStyle: const TextStyle(
          color: mutedText,
          fontSize: 14,
        ),
        prefixIconColor: primaryColor,
        suffixIconColor: mutedText,
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 1,
      ),
    );
  }

  static ThemeData get darkTheme {
    const darkPrimary = Color(0xFF3B82F6);
    const darkAccent = Color(0xFF38BDF8);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      highlightColor: const Color(0xFF1E3A5F),
      splashColor: const Color(0xFF1D4ED8).withValues(alpha: 0.25),
      colorScheme: const ColorScheme.dark(
        primary: darkPrimary,
        secondary: secondaryColor,
        tertiary: darkAccent,
        surface: darkSurface,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: darkBodyText,
      ),
      scaffoldBackgroundColor: darkBg,
      cardColor: darkSurface,
      canvasColor: darkSurfaceElevated,
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF60A5FA),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(darkSurfaceElevated),
        ),
        textStyle: TextStyle(color: darkBodyText, fontSize: 14),
      ),
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: darkText, fontWeight: FontWeight.w900),
        headlineMedium: TextStyle(color: darkText, fontWeight: FontWeight.w800),
        headlineSmall: TextStyle(color: darkText, fontWeight: FontWeight.w800),
        titleLarge: TextStyle(color: darkText, fontWeight: FontWeight.w800),
        titleMedium: TextStyle(color: darkBodyText, fontWeight: FontWeight.w700),
        titleSmall: TextStyle(color: darkBodyText, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(color: darkBodyText, fontSize: 15, height: 1.4),
        bodyMedium: TextStyle(color: darkBodyText, fontSize: 14, height: 1.4),
        bodySmall: TextStyle(color: darkMutedText, fontSize: 12.5, height: 1.35),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: darkBorder, width: 1.2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: darkSurface,
        foregroundColor: darkText,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: darkText,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
        iconTheme: IconThemeData(color: darkText),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: darkPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceElevated,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 18,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkBorder, width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: darkAccent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: danger, width: 1.5),
        ),
        labelStyle: const TextStyle(
          color: darkMutedText,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        hintStyle: const TextStyle(
          color: darkMutedText,
          fontSize: 14,
        ),
        prefixIconColor: darkAccent,
        suffixIconColor: darkMutedText,
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
      ),
    );
  }
}

class AppRadius {
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double pill = 999.0;

  static BorderRadius get smBorder => BorderRadius.circular(sm);
  static BorderRadius get mdBorder => BorderRadius.circular(md);
  static BorderRadius get lgBorder => BorderRadius.circular(lg);
  static BorderRadius get pillBorder => BorderRadius.circular(pill);
}

class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 16.0;
  static const double lg = 20.0;
  static const double xl = 24.0;
}
