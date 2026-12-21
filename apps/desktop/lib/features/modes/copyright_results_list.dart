import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../patent_detail/patent_detail_services.dart';
import '../settings/settings_controller.dart';
import 'copyright_work_card.dart';

/// Displays copyright, scholarly publication, book, and software/database
/// search results returned by [FederatedCopyrightSearchService].
class CopyrightResultsList extends ConsumerWidget {
  const CopyrightResultsList({
    required this.activeQuery,
    required this.result,
    required this.onResetSearch,
    super.key,
  });

  final String activeQuery;
  final CopyrightSearchResult result;
  final VoidCallback onResetSearch;

  Future<void> _openWorkUrl(
    BuildContext context,
    WidgetRef ref,
    CopyrightWork work,
  ) async {
    final url = work.url?.trim();
    if (url == null || url.isEmpty) return;

    final launched = await ref.read(externalUrlLauncherProvider).launch(url);
    if (!launched && context.mounted) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.copyrightOpenUrlFailed)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final statusSummary = CopyrightStatusAnalyzer.analyze(result.items);
    final showVpnBanner = ref.watch(
          settingsControllerProvider.select((s) => s.valueOrNull?.shouldShowVpnBanner()),
        ) ??
        true;

    return Column(
      key: const Key('copyright_results_list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _CopyrightStatusBanner(summary: statusSummary),
        SizedBox(height: spacing.md),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: spacing.md,
          runSpacing: spacing.sm,
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.copyrightResultsHeading,
                  style: textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.homeResultsSummary(
                    result.items.length,
                    activeQuery,
                    l10n.searchModeCopyright,
                  ),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            AppButton(
              key: const Key('home_reset_search_button'),
              label: l10n.homeResultsBackButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.arrow_back_rounded,
              onPressed: onResetSearch,
            ),
          ],
        ),
        if (result.hasErrors && showVpnBanner) ...<Widget>[
          SizedBox(height: spacing.sm + 2),
          Container(
            key: const Key('copyright_partial_warning_banner'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm + 2,
            ),
            decoration: BoxDecoration(
              color: colors.statusPendingSubtle,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(
                color: colors.statusPending.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: colors.statusPending,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    l10n.searchPartialErrorBanner(
                      result.providerErrors.map((e) => e.providerId).join(', '),
                    ),
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                AppTooltip(
                  message: l10n.vpnBannerDismissTooltip,
                  child: IconButton(
                    key: const Key('dismiss_copyright_vpn_banner_button'),
                    onPressed: () => ref
                        .read(settingsControllerProvider.notifier)
                        .dismissVpnBannerForToday(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: colors.textSecondary,
                    ),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    tooltip: l10n.vpnBannerDismissTooltip,
                  ),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: spacing.md),
        Expanded(
          child: result.items.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: EmptyState(
                      icon: Icons.search_off_rounded,
                      title: l10n.copyrightEmptyTitle,
                      description: l10n.copyrightEmptyDescription(activeQuery),
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: result.items.length,
                  separatorBuilder: (_, __) => SizedBox(height: spacing.md),
                  itemBuilder: (context, index) {
                    final work = result.items[index];
                    final hasUrl =
                        work.url != null && work.url!.trim().isNotEmpty;
                    return CopyrightWorkCard(
                      key: Key('copyright_work_card_${work.id}'),
                      work: work,
                      onOpenUrl: hasUrl
                          ? () => _openWorkUrl(context, ref, work)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _CopyrightStatusBanner extends StatelessWidget {
  const _CopyrightStatusBanner({required this.summary});

  final CopyrightStatusSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final (label, icon, fg, bg) = switch (summary.overallStatus) {
      CopyrightProtectionStatus.protected => (
          l10n.copyrightStatusProtected,
          Icons.copyright_rounded,
          colors.statusRevoked,
          colors.statusRevokedSubtle,
        ),
      CopyrightProtectionStatus.publicDomain => (
          l10n.copyrightStatusPublicDomain,
          Icons.public_rounded,
          colors.statusActive,
          colors.statusActiveSubtle,
        ),
      CopyrightProtectionStatus.openLicense => (
          l10n.copyrightStatusOpenLicense,
          Icons.lock_open_rounded,
          colors.accent,
          colors.accentSubtle,
        ),
      CopyrightProtectionStatus.noCopyrightFound => (
          l10n.copyrightStatusNoneFound,
          Icons.verified_outlined,
          colors.statusExpired,
          colors.statusExpiredSubtle,
        ),
      CopyrightProtectionStatus.mixed => (
          l10n.copyrightStatusMixed,
          Icons.layers_outlined,
          colors.statusPending,
          colors.statusPendingSubtle,
        ),
    };

    return Container(
      key: const Key('copyright_status_banner'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(
          color: fg.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(radii.sm),
              border: Border.all(color: fg.withValues(alpha: 0.35)),
            ),
            child: Icon(icon, size: 18, color: fg),
          ),
          SizedBox(width: spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: spacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(radii.pill),
                        border: Border.all(color: fg.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        label,
                        style: textTheme.labelLarge?.copyWith(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      l10n.copyrightStatusSummaryCounts(
                        summary.totalWorks,
                        summary.protectedCount,
                        summary.openLicenseCount,
                        summary.publicDomainCount,
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: spacing.xs),
                Text(
                  l10n.copyrightStatusDisclaimer,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
