import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Corner radius constants for restrained desktop surfaces and controls.
abstract final class AppRadii {
  static const double sm = 6.0;
  static const double md = 10.0;
  static const double lg = 14.0;
  static const double pill = 999.0;

  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgBorder = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius pillBorder =
      BorderRadius.all(Radius.circular(pill));
}

/// ThemeExtension exposing radius tokens through [ThemeData].
@immutable
class AppRadiiTokens extends ThemeExtension<AppRadiiTokens> {
  const AppRadiiTokens({
    this.sm = AppRadii.sm,
    this.md = AppRadii.md,
    this.lg = AppRadii.lg,
    this.pill = AppRadii.pill,
  });

  static const AppRadiiTokens standard = AppRadiiTokens();

  final double sm;
  final double md;
  final double lg;
  final double pill;

  @override
  AppRadiiTokens copyWith({
    double? sm,
    double? md,
    double? lg,
    double? pill,
  }) {
    return AppRadiiTokens(
      sm: sm ?? this.sm,
      md: md ?? this.md,
      lg: lg ?? this.lg,
      pill: pill ?? this.pill,
    );
  }

  @override
  AppRadiiTokens lerp(
    covariant ThemeExtension<AppRadiiTokens>? other,
    double t,
  ) {
    if (other is! AppRadiiTokens) {
      return this;
    }
    return AppRadiiTokens(
      sm: lerpDouble(sm, other.sm, t)!,
      md: lerpDouble(md, other.md, t)!,
      lg: lerpDouble(lg, other.lg, t)!,
      pill: lerpDouble(pill, other.pill, t)!,
    );
  }
}
