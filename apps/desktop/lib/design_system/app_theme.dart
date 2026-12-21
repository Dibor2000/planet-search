import 'package:material_ui/material_ui.dart';

import 'tokens/app_colors.dart';
import 'tokens/app_radii.dart';
import 'tokens/app_spacing.dart';
import 'tokens/app_typography.dart';

/// Application theme builder providing Material 3 light and dark themes
/// backed by custom design tokens.
abstract final class AppTheme {
  /// Returns the light [ThemeData] configured with Material 3 and token extensions.
  static ThemeData light() => _buildTheme(
        brightness: Brightness.light,
        colors: AppColorTokens.light,
      );

  /// Returns the dark [ThemeData] configured with Material 3 and token extensions.
  static ThemeData dark() => _buildTheme(
        brightness: Brightness.dark,
        colors: AppColorTokens.dark,
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required AppColorTokens colors,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: colors.onAccent,
      primaryContainer: colors.accentSubtle,
      onPrimaryContainer: colors.textPrimary,
      secondary: colors.textSecondary,
      onSecondary: colors.surface,
      secondaryContainer: colors.surfaceElevated,
      onSecondaryContainer: colors.textPrimary,
      error: colors.statusRevoked,
      onError: colors.onAccent,
      surface: colors.surface,
      onSurface: colors.textPrimary,
      surfaceContainerHighest: colors.surfaceElevated,
      onSurfaceVariant: colors.textSecondary,
      outline: colors.border,
      outlineVariant: colors.border,
    );

    final textTheme = AppTypography.textTheme(colors);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: colors.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: brightness == Brightness.light ? 1 : 0,
        shadowColor: brightness == Brightness.light
            ? const Color(0x1A0B0F14)
            : null,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.lgBorder,
          side: BorderSide(color: colors.border),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadii.smBorder),
          ),
          side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.accentSubtle;
            }
            return colors.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.accent;
            }
            return colors.textSecondary;
          }),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[
        colors,
        AppSpacingTokens.standard,
        AppRadiiTokens.standard,
      ],
    );
  }
}

/// Convenience getters for reading design tokens from [BuildContext].
extension AppThemeContext on BuildContext {
  AppColorTokens get colors =>
      Theme.of(this).extension<AppColorTokens>() ?? AppColorTokens.light;

  AppSpacingTokens get spacing =>
      Theme.of(this).extension<AppSpacingTokens>() ??
      AppSpacingTokens.standard;

  AppRadiiTokens get radii =>
      Theme.of(this).extension<AppRadiiTokens>() ?? AppRadiiTokens.standard;
}
