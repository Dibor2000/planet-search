import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Restrained desktop tooltip styled with surface tokens and a crisp border.
class AppTooltip extends StatelessWidget {
  const AppTooltip({
    required this.message,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 400),
    this.preferBelow = true,
    super.key,
  });

  final String message;
  final Widget child;
  final Duration waitDuration;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) {
      return child;
    }

    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Tooltip(
      message: message,
      waitDuration: waitDuration,
      preferBelow: preferBelow,
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm + spacing.xs,
        vertical: spacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.sm),
        border: Border.all(color: colors.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: colors.textPrimary.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      textStyle: textTheme.bodySmall?.copyWith(
        color: colors.textPrimary,
      ),
      child: child,
    );
  }
}
