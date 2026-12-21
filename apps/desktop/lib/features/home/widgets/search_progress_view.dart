import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';

/// Displays live [SearchStage] progress, predicted IPC chips, Cancel control,
/// and skeleton patent placeholders while a search executes.
class SearchProgressView extends StatelessWidget {
  const SearchProgressView({
    required this.progress,
    required this.onCancel,
    this.skeletonCount = 3,
    super.key,
  });

  final SearchProgress progress;
  final VoidCallback onCancel;
  final int skeletonCount;

  /// Returns the localized human-readable label for a given [SearchStage].
  static String localizedStageLabel(AppLocalizations l10n, SearchStage stage) {
    return switch (stage) {
      SearchStage.preparing => l10n.searchStagePreparing,
      SearchStage.translating => l10n.searchStageTranslating,
      SearchStage.classifying => l10n.searchStageClassifying,
      SearchStage.buildingQueries => l10n.searchStageBuildingQueries,
      SearchStage.searchingExact => l10n.searchStageSearchingExact,
      SearchStage.searchingExpanded => l10n.searchStageSearchingExpanded,
      SearchStage.deduplicating => l10n.searchStageDeduplicating,
      SearchStage.ranking => l10n.searchStageRanking,
      SearchStage.completed => l10n.searchStageCompleted,
      SearchStage.failed => l10n.searchStageFailed,
      SearchStage.cancelled => l10n.searchStageCancelled,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isRu = Localizations.localeOf(context).languageCode == 'ru';

    final stageLabel = localizedStageLabel(l10n, progress.stage);
    final clampedProgress = progress.progress.clamp(0.0, 1.0);
    final predictedIpcs = progress.preparedQuery?.predictedIpcs ??
        const <IpcPrediction>[];

    final switchDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 200);
    final barDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 240);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          key: const Key('search_progress_card'),
          padding: EdgeInsets.all(spacing.md),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radii.lg),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
                    ),
                  ),
                  SizedBox(width: spacing.sm + 2),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: switchDuration,
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      layoutBuilder: (currentChild, previousChildren) {
                        return Stack(
                          alignment: Alignment.centerLeft,
                          children: <Widget>[
                            ...previousChildren,
                            if (currentChild != null) currentChild,
                          ],
                        );
                      },
                      child: Align(
                        key: ValueKey<SearchStage>(progress.stage),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          stageLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                  Text(
                    '${(clampedProgress * 100).round()}%',
                    style: AppTypography.mono(colors, fontSize: 12).copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                  AppButton(
                    key: const Key('search_cancel_button'),
                    label: l10n.searchCancelButton,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.sm,
                    icon: Icons.close_rounded,
                    onPressed: onCancel,
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              TweenAnimationBuilder<double>(
                duration: barDuration,
                curve: Curves.easeOutCubic,
                tween: Tween<double>(end: clampedProgress),
                builder: (context, animatedValue, _) {
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(radii.pill),
                    child: LinearProgressIndicator(
                      value: animatedValue,
                      minHeight: 6,
                      backgroundColor: colors.surfaceElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
                    ),
                  );
                },
              ),
              if (predictedIpcs.isNotEmpty) ...<Widget>[
                SizedBox(height: spacing.md),
                Wrap(
                  spacing: spacing.xs + 2,
                  runSpacing: spacing.xs + 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      l10n.searchPredictedIpcLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                    for (final prediction in predictedIpcs)
                      AppTooltip(
                        message: isRu ? prediction.titleRu : prediction.titleEn,
                        child: Container(
                          key: Key('predicted_ipc_${prediction.code}'),
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accentSubtle,
                            borderRadius: BorderRadius.circular(radii.pill),
                            border: Border.all(
                              color: colors.accent.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Text(
                            prediction.code,
                            style: AppTypography.mono(colors, fontSize: 11)
                                .copyWith(
                              color: colors.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: spacing.md),
        for (var i = 0; i < skeletonCount; i++) ...<Widget>[
          const PatentCardSkeleton(),
          if (i < skeletonCount - 1) SizedBox(height: spacing.sm + 2),
        ],
      ],
    );
  }
}
