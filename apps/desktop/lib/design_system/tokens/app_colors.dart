import 'package:material_ui/material_ui.dart';

/// Semantic color tokens for light and dark desktop themes.
@immutable
class AppColorTokens extends ThemeExtension<AppColorTokens> {
  const AppColorTokens({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSubtle,
    required this.onAccent,
    required this.statusActive,
    required this.statusActiveSubtle,
    required this.statusPending,
    required this.statusPendingSubtle,
    required this.statusExpired,
    required this.statusExpiredSubtle,
    required this.statusRevoked,
    required this.statusRevokedSubtle,
  });

  /// High-contrast neutral light palette with crisp surface/border separation.
  static const AppColorTokens light = AppColorTokens(
    background: Color(0xFFE9EDF2),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFDCE3EC),
    border: Color(0xFFB5C0CE),
    textPrimary: Color(0xFF0B0F14),
    textSecondary: Color(0xFF333D4B),
    textMuted: Color(0xFF525F70),
    accent: Color(0xFF1D4E89),
    accentSubtle: Color(0xFFD5E4F5),
    onAccent: Color(0xFFFFFFFF),
    statusActive: Color(0xFF146C3F),
    statusActiveSubtle: Color(0xFFD4EFE0),
    statusPending: Color(0xFF8C5300),
    statusPendingSubtle: Color(0xFFFDE6BE),
    statusExpired: Color(0xFF3F4854),
    statusExpiredSubtle: Color(0xFFDCE2E9),
    statusRevoked: Color(0xFFA61E1E),
    statusRevokedSubtle: Color(0xFFFAD8D8),
  );

  /// Restrained neutral dark palette with a single calm steel-blue accent.
  static const AppColorTokens dark = AppColorTokens(
    background: Color(0xFF111317),
    surface: Color(0xFF181B20),
    surfaceElevated: Color(0xFF20242B),
    border: Color(0xFF2D333D),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFA0A8B5),
    textMuted: Color(0xFF6F7887),
    accent: Color(0xFF6CA0CC),
    accentSubtle: Color(0xFF1C2C3B),
    onAccent: Color(0xFF0E161E),
    statusActive: Color(0xFF56C288),
    statusActiveSubtle: Color(0xFF162D21),
    statusPending: Color(0xFFE0A43B),
    statusPendingSubtle: Color(0xFF2D2312),
    statusExpired: Color(0xFF8D96A5),
    statusExpiredSubtle: Color(0xFF22262E),
    statusRevoked: Color(0xFFE36B6B),
    statusRevokedSubtle: Color(0xFF321B1C),
  );

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSubtle;
  final Color onAccent;
  final Color statusActive;
  final Color statusActiveSubtle;
  final Color statusPending;
  final Color statusPendingSubtle;
  final Color statusExpired;
  final Color statusExpiredSubtle;
  final Color statusRevoked;
  final Color statusRevokedSubtle;

  @override
  AppColorTokens copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSubtle,
    Color? onAccent,
    Color? statusActive,
    Color? statusActiveSubtle,
    Color? statusPending,
    Color? statusPendingSubtle,
    Color? statusExpired,
    Color? statusExpiredSubtle,
    Color? statusRevoked,
    Color? statusRevokedSubtle,
  }) {
    return AppColorTokens(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSubtle: accentSubtle ?? this.accentSubtle,
      onAccent: onAccent ?? this.onAccent,
      statusActive: statusActive ?? this.statusActive,
      statusActiveSubtle: statusActiveSubtle ?? this.statusActiveSubtle,
      statusPending: statusPending ?? this.statusPending,
      statusPendingSubtle: statusPendingSubtle ?? this.statusPendingSubtle,
      statusExpired: statusExpired ?? this.statusExpired,
      statusExpiredSubtle: statusExpiredSubtle ?? this.statusExpiredSubtle,
      statusRevoked: statusRevoked ?? this.statusRevoked,
      statusRevokedSubtle: statusRevokedSubtle ?? this.statusRevokedSubtle,
    );
  }

  @override
  AppColorTokens lerp(covariant ThemeExtension<AppColorTokens>? other, double t) {
    if (other is! AppColorTokens) {
      return this;
    }
    return AppColorTokens(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSubtle: Color.lerp(accentSubtle, other.accentSubtle, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      statusActive: Color.lerp(statusActive, other.statusActive, t)!,
      statusActiveSubtle: Color.lerp(statusActiveSubtle, other.statusActiveSubtle, t)!,
      statusPending: Color.lerp(statusPending, other.statusPending, t)!,
      statusPendingSubtle: Color.lerp(statusPendingSubtle, other.statusPendingSubtle, t)!,
      statusExpired: Color.lerp(statusExpired, other.statusExpired, t)!,
      statusExpiredSubtle: Color.lerp(statusExpiredSubtle, other.statusExpiredSubtle, t)!,
      statusRevoked: Color.lerp(statusRevoked, other.statusRevoked, t)!,
      statusRevokedSubtle: Color.lerp(statusRevokedSubtle, other.statusRevokedSubtle, t)!,
    );
  }
}
