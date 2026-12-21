import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_tooltip.dart';

/// Selectable mode chip with optional disabled "coming soon" pill and tooltip.
class ModeChip extends StatefulWidget {
  const ModeChip({
    required this.label,
    this.icon,
    this.selected = false,
    this.enabled = true,
    this.soonLabel,
    this.tooltip,
    this.onSelected,
    this.dense = false,
    super.key,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final String? soonLabel;
  final String? tooltip;
  final ValueChanged<bool>? onSelected;
  final bool dense;

  @override
  State<ModeChip> createState() => _ModeChipState();
}

class _ModeChipState extends State<ModeChip> {
  bool _isHovered = false;
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final Color backgroundColor;
    final Color borderColor;
    final Color foregroundColor;

    if (!widget.enabled) {
      backgroundColor = colors.surfaceElevated;
      borderColor = colors.border;
      foregroundColor = colors.textMuted;
    } else if (widget.selected) {
      backgroundColor = colors.accentSubtle;
      borderColor = colors.accent;
      foregroundColor = colors.accent;
    } else {
      backgroundColor = _isHovered ? colors.surfaceElevated : colors.surface;
      borderColor = _isFocused ? colors.accent : colors.border;
      foregroundColor = _isHovered ? colors.textPrimary : colors.textSecondary;
    }

    final borderRadius = BorderRadius.circular(radii.pill);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final Widget chipContent = AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        border: Border.all(
          color: _isFocused && widget.enabled ? colors.accent : borderColor,
          width: (widget.selected || _isFocused) && widget.enabled ? 1.5 : 1.0,
        ),
        boxShadow: _isFocused && widget.enabled
            ? <BoxShadow>[
                BoxShadow(
                  color: colors.accent.withValues(alpha: 0.18),
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTap: widget.enabled && widget.onSelected != null
              ? () => widget.onSelected!(!widget.selected)
              : null,
          onHover: widget.enabled
              ? (hovered) => setState(() => _isHovered = hovered)
              : null,
          onFocusChange: widget.enabled
              ? (focused) => setState(() => _isFocused = focused)
              : null,
          borderRadius: borderRadius,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: widget.dense ? spacing.sm + 2 : spacing.sm + spacing.xs,
              vertical: widget.dense ? 4 : spacing.xs + 2,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (widget.icon != null) ...<Widget>[
                  Icon(
                    widget.icon,
                    size: widget.dense ? 14 : 15,
                    color: foregroundColor,
                  ),
                  SizedBox(width: widget.dense ? spacing.xs : spacing.xs + 2),
                ],
                Text(
                  widget.label,
                  style: (widget.dense
                          ? textTheme.labelMedium
                          : textTheme.labelLarge)
                      ?.copyWith(
                    color: foregroundColor,
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                if (!widget.enabled &&
                    widget.soonLabel != null &&
                    widget.soonLabel!.isNotEmpty) ...<Widget>[
                  SizedBox(width: spacing.sm),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.xs + 2,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      widget.soonLabel!,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        height: 1.2,
                        color: colors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    final String semanticText = (!widget.enabled && widget.soonLabel != null)
        ? '${widget.label} (${widget.soonLabel})'
        : widget.label;

    final Widget semanticsWrapped = Semantics(
      button: true,
      selected: widget.selected,
      enabled: widget.enabled,
      label: semanticText,
      child: ExcludeSemantics(child: chipContent),
    );

    if (!widget.enabled) {
      return AppTooltip(
        message: widget.tooltip ?? widget.soonLabel ?? widget.label,
        child: semanticsWrapped,
      );
    }

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      return AppTooltip(
        message: widget.tooltip!,
        child: semanticsWrapped,
      );
    }

    return semanticsWrapped;
  }
}
