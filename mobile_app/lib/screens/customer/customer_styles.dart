import 'package:flutter/material.dart';
import '../../core/theme/app_decorations.dart';
import '../../core/theme/app_theme.dart';

/// ============================================================================
/// CUSTOMER APP DESIGN SYSTEM & CSS-EQUIVALENT STYLES
/// ============================================================================

/// Palette of curated colors matched to the JJAASS Water Market Logo
class CustomerColors {
  // Brand (Deep Navy & Water Market Azure)
  static const Color navy = AppTheme.navyColor; // 0xFF0F2B5C
  static const Color primary = AppTheme.primaryColor; // 0xFF1D63B8
  static const Color secondary = AppTheme.secondaryColor; // 0xFF4788D7
  static const Color accent = AppTheme.accentColor; // 0xFF0284C7

  // Neutral / High-Readability Layouts
  static const Color background = Color(0xFFF1F5F9);
  static const Color surface = Colors.white;
  static const Color surfaceDark = Colors.white;
  static const Color border = Color(0xFFCBD5E1);
  static const Color borderLight = Color(0xFFE2E8F0);
  static const Color borderDark = Color(0xFFCBD5E1);

  // High-Contrast Typography
  static const Color textMain = Color(0xFF0F2B5C);
  static const Color textHeading = Color(0xFF0F2B5C);
  static const Color textMuted = Color(0xFF334155);
  static const Color textSubtle = Color(0xFF475569);

  // Status & Actions
  static const Color success = Color(0xFF059669);
  static const Color successLight = Color(0xFFECFDF5);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerLight = Color(0xFFFEF2F2);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFFFBEB);
  static const Color info = Color(0xFF1D63B8);
  static const Color infoLight = Color(0xFFEFF6FF);
  static const Color purple = Color(0xFF7C3AED);

  // GCash Integration
  static const Color gcashBlue = Color(0xFF007DFE);
  static const Color gcashDarkBlue = Color(0xFF0056B3);
}

/// Spacing, radius and dimensional tokens for Customer UI
class CustomerDimensions {
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusXLarge = 20.0;
  static const double radiusPill = 999.0;

  static const double paddingSmall = 8.0;
  static const double paddingMedium = 16.0;
  static const double paddingLarge = 20.0;
  static const double paddingXLarge = 24.0;

  static const double sidebarWidth = 260.0;
}

/// Gradients used for customer cards, banners, and buttons
class CustomerGradients {
  static const LinearGradient gcashBanner = LinearGradient(
    colors: [CustomerColors.gcashBlue, CustomerColors.gcashDarkBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient primaryButton = LinearGradient(
    colors: [CustomerColors.navy, CustomerColors.primary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient loyaltyHero = LinearGradient(
    colors: [CustomerColors.navy, CustomerColors.primary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient subtleCard = LinearGradient(
    colors: [Colors.white, Color(0xFFF8FAFC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Box shadow presets (delegates to shared [AppShadows])
class CustomerShadows {
  static List<BoxShadow> get soft => AppShadows.soft;

  static List<BoxShadow> gcash = AppShadows.tinted(CustomerColors.gcashBlue);

  static List<BoxShadow> get floating => AppShadows.floating;
}

/// Pre-built BoxDecoration definitions (delegates to shared [AppDecorations])
class CustomerDecorations {
  /// Standard Container Card (CSS: .customer-card)
  static BoxDecoration card({
    bool isDark = false,
    Color? borderColor,
    Color? backgroundColor,
    double borderRadius = CustomerDimensions.radiusLarge,
  }) {
    return AppDecorations.card(
      isDark: isDark,
      borderColor: borderColor,
      backgroundColor: backgroundColor,
      borderRadius: borderRadius,
    );
  }

  /// GCash Callout Banner (CSS: .gcash-banner)
  static BoxDecoration gcashBanner = BoxDecoration(
    gradient: CustomerGradients.gcashBanner,
    borderRadius: BorderRadius.circular(CustomerDimensions.radiusMedium + 2),
    boxShadow: CustomerShadows.gcash,
  );

  /// Search Bar in Desktop Header (CSS: .search-input-box)
  static BoxDecoration searchBar({bool isDark = false}) =>
      AppDecorations.searchBar(isDark: isDark);

  /// Status Badge / Pill (CSS: .badge-pill)
  static BoxDecoration statusBadge(Color color, {bool isDark = false}) =>
      AppDecorations.statusBadge(color);

  /// Chat Bubble - AquaBot AI (CSS: .chat-bubble-bot)
  static BoxDecoration botChatBubble({bool isDark = false}) =>
      AppDecorations.botChatBubble(isDark: isDark);

  /// Chat Bubble - Customer (CSS: .chat-bubble-user)
  static BoxDecoration get userChatBubble => AppDecorations.userChatBubble;

  /// Input Field Decoration (CSS: .customer-input)
  static InputDecoration input({
    String? hintText,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool isDark = false,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: CustomerColors.textSubtle,
        fontSize: 13.5,
      ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(CustomerDimensions.radiusMedium),
        borderSide: const BorderSide(
          color: CustomerColors.border,
          width: 1.2,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(CustomerDimensions.radiusMedium),
        borderSide: const BorderSide(
          color: CustomerColors.border,
          width: 1.2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(CustomerDimensions.radiusMedium),
        borderSide: const BorderSide(
          color: CustomerColors.navy,
          width: 2.0,
        ),
      ),
    );
  }
}

/// Typography and text styles for the Customer UI
class CustomerTextStyles {
  static const TextStyle pageTitle = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w900,
    color: CustomerColors.textHeading,
    letterSpacing: -0.2,
  );

  static const TextStyle sectionHeader = TextStyle(
    fontSize: 16.5,
    fontWeight: FontWeight.w800,
    color: CustomerColors.textHeading,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: CustomerColors.textHeading,
  );

  static const TextStyle statValue = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w900,
    color: CustomerColors.textMain,
  );

  static const TextStyle statLabel = TextStyle(
    color: CustomerColors.textMuted,
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    color: CustomerColors.textHeading,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontSize: 13,
    color: CustomerColors.textMuted,
  );

  static const TextStyle price = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w900,
    color: CustomerColors.navy,
  );

  static const TextStyle badge = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w800,
  );
}

/// ============================================================================
/// REUSABLE CUSTOMER UI COMPONENTS (Styled Widgets)
/// ============================================================================

/// Reusable styled card container
class CustomerCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool isDark;
  final VoidCallback? onTap;

  const CustomerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(CustomerDimensions.paddingLarge),
    this.margin,
    this.isDark = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardContent = Container(
      margin: margin,
      padding: padding,
      decoration: CustomerDecorations.card(isDark: isDark),
      child: child,
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(CustomerDimensions.radiusLarge),
        child: cardContent,
      );
    }
    return cardContent;
  }
}

/// Metric statistic card
class CustomerStatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isDark;

  const CustomerStatCard({
    super.key,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 116),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: CustomerTextStyles.statLabel,
                    maxLines: 1,
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: CustomerTextStyles.statValue,
                    maxLines: 1,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    subtitle,
                    style: const TextStyle(
                      color: CustomerColors.textSubtle,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
              border: Border.all(
                color: color.withValues(alpha: 0.25),
              ),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
        ],
      ),
    );
  }
}

/// Pill status badge (e.g., Pending, Processing, Delivering, Completed)
class CustomerStatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final bool isDark;

  const CustomerStatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: CustomerDecorations.statusBadge(color, isDark: isDark),
      child: Text(
        label,
        style: CustomerTextStyles.badge.copyWith(color: color),
      ),
    );
  }
}
