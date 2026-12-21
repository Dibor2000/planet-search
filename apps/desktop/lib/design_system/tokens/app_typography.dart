import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Clean desktop typography scale tuned for high readability and dense reading.
abstract final class AppTypography {
  /// Builds a Material 3 [TextTheme] using the provided [AppColorTokens].
  static TextTheme textTheme(AppColorTokens colors) {
    return TextTheme(
      displaySmall: TextStyle(
        fontSize: 28,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
        color: colors.textPrimary,
      ),
      headlineMedium: TextStyle(
        fontSize: 22,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
        color: colors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        height: 1.35,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        color: colors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        height: 1.4,
        fontWeight: FontWeight.w600,
        color: colors.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.5,
        fontWeight: FontWeight.w400,
        color: colors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.45,
        fontWeight: FontWeight.w400,
        color: colors.textSecondary,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.4,
        fontWeight: FontWeight.w400,
        color: colors.textMuted,
      ),
      labelLarge: TextStyle(
        fontSize: 13,
        height: 1.25,
        fontWeight: FontWeight.w500,
        color: colors.textPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        height: 1.25,
        fontWeight: FontWeight.w500,
        color: colors.textSecondary,
      ),
    );
  }

  /// Monospace style for patent publication numbers and IPC/CPC codes.
  static TextStyle mono(AppColorTokens colors, {double fontSize = 13}) {
    return TextStyle(
      fontFamily: 'Consolas',
      fontFamilyFallback: const ['monospace'],
      fontSize: fontSize,
      height: 1.35,
      fontWeight: FontWeight.w500,
      color: colors.textPrimary,
    );
  }
}
