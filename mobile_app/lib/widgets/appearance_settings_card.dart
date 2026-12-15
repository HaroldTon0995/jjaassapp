import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_decorations.dart';
import '../core/theme/app_theme.dart';
import '../providers/theme_provider.dart';

/// Reusable Appearance card in Settings allowing Customers & Drivers to switch
/// between Daylight Mode (current light UI) and Dark Mode.
class AppearanceSettingsCard extends StatelessWidget {
  const AppearanceSettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final isDark = themeProvider.isDarkMode;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: AppDecorations.card(isDark: isDark),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 460;
          final header = Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isDark ? AppTheme.accentColor : AppTheme.primaryColor)
                      .withValues(alpha: 0.14),
                  borderRadius: AppRadius.mdBorder,
                ),
                child: Icon(
                  isDark ? Icons.dark_mode_rounded : Icons.wb_sunny_rounded,
                  color: isDark ? const Color(0xFF38BDF8) : AppTheme.navyColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Appearance',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDark
                          ? 'Dark Mode is active for low-light viewing.'
                          : 'Daylight Mode is active (default bright layout).',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.mutedOf(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final toggle = Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.bgOf(context),
              borderRadius: AppRadius.mdBorder,
              border: Border.all(color: AppTheme.borderOf(context)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeChip(
                  label: 'Daylight',
                  icon: Icons.wb_sunny_rounded,
                  selected: !isDark,
                  onTap: () => themeProvider.setDarkMode(false),
                ),
                const SizedBox(width: 4),
                _ModeChip(
                  label: 'Dark Mode',
                  icon: Icons.dark_mode_rounded,
                  selected: isDark,
                  onTap: () => themeProvider.setDarkMode(true),
                ),
              ],
            ),
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                const SizedBox(height: 14),
                toggle,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: header),
              const SizedBox(width: 12),
              toggle,
            ],
          );
        },
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final selectedBg = isDark ? const Color(0xFF2563EB) : AppTheme.navyColor;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? selectedBg : Colors.transparent,
          borderRadius: AppRadius.smBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : AppTheme.mutedOf(context),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : AppTheme.mutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
