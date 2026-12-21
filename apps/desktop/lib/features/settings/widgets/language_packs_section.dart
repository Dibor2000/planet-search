import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../language_packs_controller.dart';

/// Displays offline translation language packs in Settings with live download
/// progress, cancellation, SHA-256/download error feedback, and deletion.
class LanguagePacksSection extends ConsumerWidget {
  const LanguagePacksSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    final packsAsync = ref.watch(languagePacksControllerProvider);
    final controller = ref.read(languagePacksControllerProvider.notifier);
    final showVpnHints = ref.watch(
          settingsControllerProvider.select((s) => s.valueOrNull?.showVpnHints),
        ) ??
        true;

    return Column(
      key: const Key('language_packs_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.settingsLanguagePacksTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsLanguagePacksDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        if (showVpnHints) ...[
          SizedBox(height: spacing.sm),
          Container(
            key: const Key('language_packs_vpn_hint'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.sm + 2,
              vertical: spacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(context.radii.sm),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.vpn_lock_outlined,
                  size: 15,
                  color: colors.accent,
                ),
                SizedBox(width: spacing.xs + 2),
                Expanded(
                  child: Text(
                    l10n.settingsLanguagePacksVpnHint,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: spacing.md),
        packsAsync.when(
          loading: () => Padding(
            padding: EdgeInsets.symmetric(vertical: spacing.sm),
            child: Row(
              children: [
                Icon(
                  Icons.hourglass_empty_rounded,
                  size: 16,
                  color: colors.textSecondary,
                ),
                SizedBox(width: spacing.sm),
                Text(
                  l10n.settingsLanguagePacksLoading,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          error: (error, _) => Container(
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.statusRevokedSubtle,
              borderRadius: BorderRadius.circular(context.radii.md),
              border: Border.all(
                color: colors.statusRevoked.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: colors.statusRevoked,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    showVpnHints
                        ? '${l10n.settingsLanguagePacksLoadError} ${l10n.settingsLanguagePacksVpnHint}'
                        : l10n.settingsLanguagePacksLoadError,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.statusRevoked,
                    ),
                  ),
                ),
                SizedBox(width: spacing.sm),
                AppButton(
                  label: l10n.settingsLanguagePacksRetryButton,
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.sm,
                  onPressed: () => unawaited(controller.refresh()),
                ),
              ],
            ),
          ),
          data: (packsState) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < packsState.packs.length; i++) ...[
                _LanguagePackRow(
                  info: packsState.packs[i],
                  showVpnHints: showVpnHints,
                  activeDownload: packsState.downloadFor(
                    packsState.packs[i].manifest.packId,
                  ),
                  errorMessage: packsState.errorFor(
                    packsState.packs[i].manifest.packId,
                  ),
                  isDeleting: packsState.isDeleting(
                    packsState.packs[i].manifest.packId,
                  ),
                  onDownload: () => unawaited(
                    controller.downloadPack(packsState.packs[i].manifest),
                  ),
                  onCancel: () => controller.cancelDownload(
                    packsState.packs[i].manifest.packId,
                  ),
                  onDelete: () => _confirmDeletePack(
                    context,
                    l10n,
                    controller,
                    packsState.packs[i].manifest,
                  ),
                ),
                if (i < packsState.packs.length - 1)
                  SizedBox(height: spacing.sm),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeletePack(
    BuildContext context,
    AppLocalizations l10n,
    LanguagePacksController controller,
    LanguagePackManifest manifest,
  ) async {
    final pairLabel = _formatPairLabel(manifest);
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.settingsLanguagePackDeleteDialogTitle,
      content: Text(l10n.settingsLanguagePackDeleteDialogBody(pairLabel)),
      primaryActionLabel: l10n.settingsLanguagePackConfirmDelete,
      secondaryActionLabel: l10n.settingsDialogCancel,
      isDanger: true,
    );
    if (confirmed == true) {
      await controller.deletePack(manifest.packId);
    }
  }
}

class _LanguagePackRow extends StatelessWidget {
  const _LanguagePackRow({
    required this.info,
    required this.showVpnHints,
    required this.activeDownload,
    required this.errorMessage,
    required this.isDeleting,
    required this.onDownload,
    required this.onCancel,
    required this.onDelete,
  });

  final LanguagePackInfo info;
  final bool showVpnHints;
  final PackDownloadProgress? activeDownload;
  final String? errorMessage;
  final bool isDeleting;
  final VoidCallback onDownload;
  final VoidCallback onCancel;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final manifest = info.manifest;
    final packId = manifest.packId;
    final effectiveStatus = activeDownload?.status ??
        (errorMessage != null ? LanguagePackStatus.error : info.status);
    final isDownloading = activeDownload != null;
    final sizeLabel = _formatSizeMb(l10n, manifest.effectiveSizeBytes);

    return Container(
      key: Key('language_pack_row_$packId'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(
          color: errorMessage != null
              ? colors.statusRevoked.withValues(alpha: 0.45)
              : colors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;
              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _formatPairLabel(manifest),
                        style: textTheme.labelLarge?.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      _MetaBadge(
                        key: Key('language_pack_license_$packId'),
                        label: manifest.license,
                        foreground: colors.textSecondary,
                        background: colors.surface,
                        borderColor: colors.border,
                      ),
                      _StatusPill(
                        key: Key('language_pack_status_$packId'),
                        status: effectiveStatus,
                        progress: activeDownload?.progress ?? 0.0,
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.xs),
                  Text(
                    '${manifest.quantization} · $sizeLabel',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              );

              final action = _buildActionButton(
                l10n,
                packId,
                isDownloading: isDownloading,
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    details,
                    SizedBox(height: spacing.sm),
                    action,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: details),
                  SizedBox(width: spacing.md),
                  action,
                ],
              );
            },
          ),
          if (activeDownload != null) ...[
            SizedBox(height: spacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(radii.pill),
              child: LinearProgressIndicator(
                key: Key('language_pack_progress_$packId'),
                value: activeDownload!.progress.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: colors.border,
                valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
              ),
            ),
          ],
          if (errorMessage != null) ...[
            SizedBox(height: spacing.sm),
            Container(
              key: Key('language_pack_error_$packId'),
              padding: EdgeInsets.symmetric(
                horizontal: spacing.sm + 2,
                vertical: spacing.xs + 2,
              ),
              decoration: BoxDecoration(
                color: colors.statusRevokedSubtle,
                borderRadius: BorderRadius.circular(radii.sm),
                border: Border.all(
                  color: colors.statusRevoked.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    size: 16,
                    color: colors.statusRevoked,
                  ),
                  SizedBox(width: spacing.xs + 2),
                  Expanded(
                    child: Text(
                      showVpnHints
                          ? '${l10n.settingsLanguagePackErrorBanner(errorMessage!)}\n${l10n.settingsLanguagePacksVpnHint}'
                          : l10n.settingsLanguagePackErrorBanner(errorMessage!),
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.statusRevoked,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButton(
    AppLocalizations l10n,
    String packId, {
    required bool isDownloading,
  }) {
    if (isDownloading) {
      return AppButton(
        key: Key('language_pack_cancel_$packId'),
        label: l10n.settingsLanguagePackCancelButton,
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.sm,
        icon: Icons.close_rounded,
        onPressed: onCancel,
      );
    }

    if (info.isInstalled) {
      return AppButton(
        key: Key('language_pack_delete_$packId'),
        label: l10n.settingsLanguagePackDeleteButton,
        variant: AppButtonVariant.danger,
        size: AppButtonSize.sm,
        icon: Icons.delete_outline_rounded,
        isLoading: isDeleting,
        onPressed: isDeleting ? null : onDelete,
      );
    }

    return AppButton(
      key: Key('language_pack_download_$packId'),
      label: l10n.settingsLanguagePackDownloadButton,
      variant: AppButtonVariant.secondary,
      size: AppButtonSize.sm,
      icon: Icons.download_rounded,
      onPressed: onDownload,
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.status,
    required this.progress,
    super.key,
  });

  final LanguagePackStatus status;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;

    final (label, fg, bg, border) = switch (status) {
      LanguagePackStatus.installed => (
          l10n.settingsLanguagePackStatusInstalled,
          colors.statusActive,
          colors.statusActiveSubtle,
          colors.statusActive.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.downloading => (
          l10n.settingsLanguagePackStatusDownloading(
            (progress.clamp(0.0, 1.0) * 100).round(),
          ),
          colors.accent,
          colors.accentSubtle,
          colors.accent.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.verifying => (
          l10n.settingsLanguagePackStatusVerifying,
          colors.accent,
          colors.accentSubtle,
          colors.accent.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.extracting => (
          l10n.settingsLanguagePackStatusExtracting,
          colors.accent,
          colors.accentSubtle,
          colors.accent.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.corrupted => (
          l10n.settingsLanguagePackStatusCorrupted,
          colors.statusRevoked,
          colors.statusRevokedSubtle,
          colors.statusRevoked.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.error => (
          l10n.settingsLanguagePackStatusError,
          colors.statusRevoked,
          colors.statusRevokedSubtle,
          colors.statusRevoked.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.cancelled => (
          l10n.settingsLanguagePackStatusCancelled,
          colors.statusPending,
          colors.statusPendingSubtle,
          colors.statusPending.withValues(alpha: 0.35),
        ),
      LanguagePackStatus.notInstalled => (
          l10n.settingsLanguagePackStatusNotInstalled,
          colors.textMuted,
          colors.surface,
          colors.border,
        ),
    };

    return _MetaBadge(
      label: label,
      foreground: fg,
      background: bg,
      borderColor: border,
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.foreground,
    required this.background,
    required this.borderColor,
    super.key,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: borderColor),
      ),
      child: Text(
        label,
        style: textTheme.bodySmall?.copyWith(
          fontSize: 11,
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String _formatPairLabel(LanguagePackManifest manifest) {
  return '${manifest.srcLang.toUpperCase()} → ${manifest.tgtLang.toUpperCase()}';
}

String _formatSizeMb(AppLocalizations l10n, int sizeBytes) {
  if (sizeBytes <= 0) {
    return l10n.settingsLanguagePackSizeMb('0');
  }
  final mb = sizeBytes / (1024 * 1024);
  final formatted = mb >= 10
      ? mb.round().toString()
      : (mb >= 0.1 ? mb.toStringAsFixed(1) : '< 0.1');
  return l10n.settingsLanguagePackSizeMb(formatted);
}
