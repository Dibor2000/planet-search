import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/appearance_controls.dart';
import '../../app/auth_controller.dart';
import '../../app/database_provider.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';

/// Feature flag controlling remote authentication providers (planned for v2).
const bool kEnableRemoteAuth = false;

/// Minimalist onboarding screen offering local guest access and upcoming cloud options.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _isSubmitting = false;

  Future<void> _handleContinueAsGuest() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(authControllerProvider.notifier).continueAsGuest();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _handleRemoteAuth(AuthProviderType provider) async {
    if (!kEnableRemoteAuth) return;
    await ref.read(authRepositoryProvider).signInWithProvider(provider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final remoteOptions = <_RemoteAuthOption>[
      _RemoteAuthOption(
        key: const Key('welcome_yandex_button'),
        provider: AuthProviderType.yandex,
        icon: Icons.account_circle_outlined,
        label: l10n.welcomeAuthYandex,
      ),
      _RemoteAuthOption(
        key: const Key('welcome_email_button'),
        provider: AuthProviderType.email,
        icon: Icons.mail_outline_rounded,
        label: l10n.welcomeAuthEmail,
      ),
    ];

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.lg,
                vertical: spacing.md,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppearanceControls(),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(spacing.lg),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(spacing.xl),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: colors.accentSubtle,
                                  borderRadius: BorderRadius.circular(radii.lg),
                                ),
                                child: Icon(
                                  Icons.manage_search_rounded,
                                  color: colors.accent,
                                  size: 28,
                                ),
                              ),
                            ),
                            SizedBox(height: spacing.lg),
                            Text(
                              l10n.welcomeTitle,
                              style: textTheme.headlineMedium,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: spacing.sm),
                            Text(
                              l10n.welcomeSubtitle,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: spacing.xl),
                            AppButton(
                              key: const Key('continue_as_guest_button'),
                              label: l10n.welcomeContinueAsGuest,
                              variant: AppButtonVariant.primary,
                              size: AppButtonSize.lg,
                              icon: Icons.person_outline_rounded,
                              isLoading: _isSubmitting,
                              expanded: true,
                              onPressed: _isSubmitting
                                  ? null
                                  : _handleContinueAsGuest,
                            ),
                            SizedBox(height: spacing.sm),
                            Text(
                              l10n.welcomeGuestHint,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.textMuted,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: spacing.lg),
                            Row(
                              children: [
                                Expanded(
                                  child: Divider(color: colors.border),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: spacing.md,
                                  ),
                                  child: Text(
                                    l10n.welcomeRemoteAuthDivider,
                                    style: textTheme.labelMedium?.copyWith(
                                      color: colors.textMuted,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(color: colors.border),
                                ),
                              ],
                            ),
                            SizedBox(height: spacing.md),
                            for (var i = 0; i < remoteOptions.length; i++) ...[
                              _RemoteAuthOptionButton(
                                key: remoteOptions[i].key,
                                icon: remoteOptions[i].icon,
                                label: remoteOptions[i].label,
                                enabled: kEnableRemoteAuth,
                                soonLabel: l10n.modeSoonLabel,
                                tooltipMessage:
                                    l10n.welcomeRemoteAuthSoonTooltip,
                                onPressed: kEnableRemoteAuth
                                    ? () => _handleRemoteAuth(
                                          remoteOptions[i].provider,
                                        )
                                    : null,
                              ),
                              if (i < remoteOptions.length - 1)
                                SizedBox(height: spacing.sm),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoteAuthOption {
  const _RemoteAuthOption({
    required this.key,
    required this.provider,
    required this.icon,
    required this.label,
  });

  final Key key;
  final AuthProviderType provider;
  final IconData icon;
  final String label;
}

class _RemoteAuthOptionButton extends StatelessWidget {
  const _RemoteAuthOptionButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.soonLabel,
    required this.tooltipMessage,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final String soonLabel;
  final String tooltipMessage;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final foregroundColor =
        enabled ? colors.textPrimary : colors.textMuted;
    final backgroundColor =
        enabled ? colors.surface : colors.surfaceElevated;
    final borderRadius = BorderRadius.circular(radii.md);

    final Widget buttonBody = Container(
      constraints: const BoxConstraints(minHeight: 42),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        border: Border.all(color: colors.border),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: borderRadius,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: borderRadius,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm,
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: foregroundColor),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: foregroundColor,
                    ),
                  ),
                ),
                if (!enabled) ...[
                  SizedBox(width: spacing.sm),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      soonLabel,
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 11,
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

    final Widget semanticsWrapped = Semantics(
      button: true,
      enabled: enabled,
      label: enabled ? label : '$label ($soonLabel)',
      child: ExcludeSemantics(child: buttonBody),
    );

    if (!enabled) {
      return AppTooltip(
        message: tooltipMessage,
        child: semanticsWrapped,
      );
    }

    return semanticsWrapped;
  }
}
