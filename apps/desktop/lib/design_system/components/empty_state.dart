import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_button.dart';

/// Centered empty-state placeholder with muted icon, copy, and optional action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    this.description,
    this.actionLabel,
    this.actionKey,
    this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? description;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(spacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(radii.lg),
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(
                    icon,
                    size: 26,
                    color: colors.textMuted,
                  ),
                ),
                SizedBox(height: spacing.md),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge,
                ),
                if (description != null &&
                    description!.isNotEmpty) ...<Widget>[
                  SizedBox(height: spacing.sm),
                  Text(
                    description!,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium,
                  ),
                ],
                if (actionLabel != null &&
                    actionLabel!.isNotEmpty &&
                    onAction != null) ...<Widget>[
                  SizedBox(height: spacing.lg),
                  AppButton(
                    key: actionKey,
                    label: actionLabel!,
                    variant: AppButtonVariant.secondary,
                    onPressed: onAction,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
