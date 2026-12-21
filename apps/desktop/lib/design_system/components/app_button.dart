import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../tokens/app_colors.dart';

/// Visual hierarchy variants for [AppButton].
enum AppButtonVariant {
  primary,
  secondary,
  ghost,
  danger,
}

/// Height and padding presets for [AppButton].
enum AppButtonSize {
  sm,
  md,
  lg,
}

/// Minimalist, keyboard-accessible desktop action button.
class AppButton extends StatefulWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
    this.icon,
    this.isLoading = false,
    this.expanded = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final bool isLoading;
  final bool expanded;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _isHovered = false;
  bool _isFocused = false;

  bool get _isEnabled => widget.onPressed != null && !widget.isLoading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final palette = _resolvePalette(colors);
    final metrics = _resolveMetrics(spacing, textTheme);
    final borderRadius = BorderRadius.circular(radii.md);

    final focusRingColor = widget.variant == AppButtonVariant.danger
        ? colors.statusRevoked
        : colors.accent;

    final Widget content = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (widget.isLoading) ...<Widget>[
          SizedBox(
            width: metrics.iconSize,
            height: metrics.iconSize,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(palette.foreground),
            ),
          ),
          SizedBox(width: spacing.sm),
        ] else if (widget.icon != null) ...<Widget>[
          Icon(
            widget.icon,
            size: metrics.iconSize,
            color: palette.foreground,
          ),
          SizedBox(width: spacing.sm),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: metrics.textStyle?.copyWith(color: palette.foreground),
          ),
        ),
      ],
    );

    final Widget buttonSurface = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      width: widget.expanded ? double.infinity : null,
      constraints: BoxConstraints(minHeight: metrics.height),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: borderRadius,
        border: Border.all(
          color: _isFocused ? focusRingColor : palette.border,
          width: _isFocused ? 1.5 : 1.0,
        ),
        boxShadow: _isFocused
            ? <BoxShadow>[
                BoxShadow(
                  color: focusRingColor.withValues(alpha: 0.22),
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTap: _isEnabled ? widget.onPressed : null,
          onHover: (hovered) => setState(() => _isHovered = hovered),
          onFocusChange: (focused) => setState(() => _isFocused = focused),
          borderRadius: borderRadius,
          splashColor: palette.foreground.withValues(alpha: 0.08),
          highlightColor: palette.foreground.withValues(alpha: 0.04),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: metrics.horizontalPadding,
              vertical: metrics.verticalPadding,
            ),
            child: content,
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: _isEnabled,
      label: widget.label,
      child: ExcludeSemantics(child: buttonSurface),
    );
  }

  _ButtonPalette _resolvePalette(AppColorTokens colors) {
    if (!_isEnabled) {
      return switch (widget.variant) {
        AppButtonVariant.ghost => _ButtonPalette(
            background: Colors.transparent,
            foreground: colors.textMuted,
            border: Colors.transparent,
          ),
        _ => _ButtonPalette(
            background: colors.surfaceElevated,
            foreground: colors.textMuted,
            border: colors.border,
          ),
      };
    }

    return switch (widget.variant) {
      AppButtonVariant.primary => _ButtonPalette(
          background: _isHovered
              ? colors.accent.withValues(alpha: 0.9)
              : colors.accent,
          foreground: colors.onAccent,
          border: Colors.transparent,
        ),
      AppButtonVariant.secondary => _ButtonPalette(
          background: _isHovered ? colors.surfaceElevated : colors.surface,
          foreground: colors.textPrimary,
          border: colors.border,
        ),
      AppButtonVariant.ghost => _ButtonPalette(
          background: _isHovered ? colors.surfaceElevated : Colors.transparent,
          foreground: _isHovered ? colors.textPrimary : colors.textSecondary,
          border: Colors.transparent,
        ),
      AppButtonVariant.danger => _ButtonPalette(
          background: _isHovered
              ? colors.statusRevoked.withValues(alpha: 0.9)
              : colors.statusRevoked,
          foreground: colors.onAccent,
          border: Colors.transparent,
        ),
    };
  }

  _ButtonMetrics _resolveMetrics(dynamic spacing, TextTheme textTheme) {
    return switch (widget.size) {
      AppButtonSize.sm => _ButtonMetrics(
          height: 32,
          horizontalPadding: spacing.sm + spacing.xs,
          verticalPadding: spacing.xs + 2,
          iconSize: 15,
          textStyle: textTheme.labelMedium,
        ),
      AppButtonSize.md => _ButtonMetrics(
          height: 40,
          horizontalPadding: spacing.md,
          verticalPadding: spacing.sm,
          iconSize: 17,
          textStyle: textTheme.labelLarge,
        ),
      AppButtonSize.lg => _ButtonMetrics(
          height: 48,
          horizontalPadding: spacing.lg,
          verticalPadding: spacing.sm + spacing.xs,
          iconSize: 18,
          textStyle: textTheme.titleMedium,
        ),
    };
  }
}

class _ButtonPalette {
  const _ButtonPalette({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;
}

class _ButtonMetrics {
  const _ButtonMetrics({
    required this.height,
    required this.horizontalPadding,
    required this.verticalPadding,
    required this.iconSize,
    required this.textStyle,
  });

  final double height;
  final double horizontalPadding;
  final double verticalPadding;
  final double iconSize;
  final TextStyle? textStyle;
}
