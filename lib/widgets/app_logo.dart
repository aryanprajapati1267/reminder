import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Shared Smart Reminder brand emblem matching the splash screen design
/// across sizes and light/dark themes.
class AppLogo extends StatelessWidget {
  final double size;
  final bool showShadow;

  const AppLogo({
    super.key,
    this.size = 44,
    this.showShadow = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isDark = context.isDarkMode;
    final scale = size / 140.0;
    final containerColor = isDark ? colors.surfaceAlt : const Color(0xFFDDD8FF);
    final borderRadius = BorderRadius.circular(38.0 * scale);
    final badgeBorderWidth = (2.5 * scale).clamp(1.2, 4.0);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: borderRadius,
        boxShadow: !showShadow || isDark
            ? const []
            : [
                BoxShadow(
                  color: colors.primary.withValues(alpha: 0.20),
                  blurRadius: 25.0 * scale,
                  offset: Offset(0, 10.0 * scale),
                ),
              ],
      ),
      child: Center(
        child: SizedBox(
          width: 78.0 * scale,
          height: 78.0 * scale,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.notifications_rounded,
                size: 72.0 * scale,
                color: colors.onPrimary,
              ),
              Positioned(
                right: 4.0 * scale,
                bottom: 6.0 * scale,
                child: Container(
                  padding: EdgeInsets.all(4.0 * scale),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: containerColor,
                      width: badgeBorderWidth,
                    ),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 16.0 * scale,
                    color: colors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
