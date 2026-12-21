import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'app_button.dart';

/// Displays a modal [AppDialog] using desktop design tokens.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required String title,
  required Widget content,
  String? primaryActionLabel,
  VoidCallback? onPrimaryAction,
  String? secondaryActionLabel,
  VoidCallback? onSecondaryAction,
  bool isDanger = false,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (BuildContext dialogContext) {
      return AppDialog(
        title: title,
        content: content,
        primaryActionLabel: primaryActionLabel,
        onPrimaryAction: onPrimaryAction,
        secondaryActionLabel: secondaryActionLabel,
        onSecondaryAction: onSecondaryAction,
        isDanger: isDanger,
      );
    },
  );
}

/// Minimalist desktop modal dialog with restrained surface styling and actions.
class AppDialog extends StatelessWidget {
  const AppDialog({
    required this.title,
    required this.content,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.primaryActionKey,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.secondaryActionKey,
    this.isDanger = false,
    super.key,
  });

  final String title;
  final Widget content;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final Key? primaryActionKey;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final Key? secondaryActionKey;
  final bool isDanger;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final bool hasPrimary =
        primaryActionLabel != null && primaryActionLabel!.isNotEmpty;
    final bool hasSecondary =
        secondaryActionLabel != null && secondaryActionLabel!.isNotEmpty;

    return Dialog(
      backgroundColor: colors.surface,
      elevation: 0,
      insetPadding: EdgeInsets.all(spacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radii.lg),
        side: BorderSide(color: colors.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: textTheme.titleLarge,
                ),
              ),
              SizedBox(height: spacing.md),
              DefaultTextStyle.merge(
                style: textTheme.bodyMedium ?? const TextStyle(),
                child: content,
              ),
              if (hasPrimary || hasSecondary) ...<Widget>[
                SizedBox(height: spacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (hasSecondary)
                      AppButton(
                        key: secondaryActionKey,
                        label: secondaryActionLabel!,
                        variant: AppButtonVariant.secondary,
                        onPressed: onSecondaryAction ??
                            () => Navigator.of(context).pop(),
                      ),
                    if (hasSecondary && hasPrimary) SizedBox(width: spacing.sm),
                    if (hasPrimary)
                      AppButton(
                        key: primaryActionKey,
                        label: primaryActionLabel!,
                        variant: isDanger
                            ? AppButtonVariant.danger
                            : AppButtonVariant.primary,
                        onPressed: onPrimaryAction ??
                            () => Navigator.of(context).pop(true),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
