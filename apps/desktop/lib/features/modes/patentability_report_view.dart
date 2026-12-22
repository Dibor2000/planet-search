import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/router.dart';
import '../../app/search_providers.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../patent_detail/patent_detail_controller.dart';
import '../settings/settings_controller.dart';

/// Injectable callback that chooses a destination and persists exported PDF bytes.
/// Returns the saved file path, or `null` if cancelled by the user.
typedef PatentabilityPdfSaver = Future<String?> Function({
  required BuildContext context,
  required PatentabilityReport report,
  required Uint8List pdfBytes,
});

/// Default PDF saver presenting an [AppDialog] path prompt and writing bytes to disk.
Future<String?> defaultSavePatentabilityPdf({
  required BuildContext context,
  required PatentabilityReport report,
  required Uint8List pdfBytes,
}) async {
  final defaultPath = await _resolveDefaultReportPath(report.ideaTitle);
  if (!context.mounted) return null;

  final chosenPath = await showDialog<String>(
    context: context,
    builder: (dialogContext) =>
        _PatentabilityPdfPathDialog(initialPath: defaultPath),
  );
  if (chosenPath == null || chosenPath.trim().isEmpty) {
    return null;
  }

  final file = File(chosenPath.trim());
  await file.parent.create(recursive: true);
  await file.writeAsBytes(pdfBytes, flush: true);
  return file.path;
}

Future<String> _resolveDefaultReportPath(String ideaTitle) async {
  final safeName = ideaTitle
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final slug = safeName.isEmpty
      ? 'patentability_report'
      : 'patentability_${safeName.length > 32 ? safeName.substring(0, 32) : safeName}';
  final fileName = '$slug.pdf';

  Directory baseDir;
  try {
    baseDir = await getDownloadsDirectory() ?? Directory.systemTemp;
  } on MissingPluginException {
    baseDir = Directory.systemTemp;
  } catch (_) {
    baseDir = Directory.systemTemp;
  }
  return p.join(baseDir.path, fileName);
}

/// Provides [PatentabilityPdfSaver] (overridable in widget tests).
final patentabilityPdfSaverProvider = Provider<PatentabilityPdfSaver>((ref) {
  return defaultSavePatentabilityPdf;
});

/// Immutable UI state for [PatentabilityController].
@immutable
class PatentabilityState {
  const PatentabilityState({
    this.ideaText = '',
    this.isAnalyzing = false,
    this.report,
    this.highlightTerms = const <String>[],
    this.error,
    this.isExportingPdf = false,
    this.exportedPdfPath,
    this.exportError,
  });

  final String ideaText;
  final bool isAnalyzing;
  final PatentabilityReport? report;
  final List<String> highlightTerms;
  final String? error;
  final bool isExportingPdf;
  final String? exportedPdfPath;
  final String? exportError;

  PatentabilityState copyWith({
    String? ideaText,
    bool? isAnalyzing,
    PatentabilityReport? report,
    bool clearReport = false,
    List<String>? highlightTerms,
    String? error,
    bool clearError = false,
    bool? isExportingPdf,
    String? exportedPdfPath,
    bool clearExportedPdfPath = false,
    String? exportError,
    bool clearExportError = false,
  }) {
    return PatentabilityState(
      ideaText: ideaText ?? this.ideaText,
      isAnalyzing: isAnalyzing ?? this.isAnalyzing,
      report: clearReport ? null : (report ?? this.report),
      highlightTerms: highlightTerms ?? this.highlightTerms,
      error: clearError ? null : (error ?? this.error),
      isExportingPdf: isExportingPdf ?? this.isExportingPdf,
      exportedPdfPath: clearExportedPdfPath
          ? null
          : (exportedPdfPath ?? this.exportedPdfPath),
      exportError: clearExportError ? null : (exportError ?? this.exportError),
    );
  }
}

/// Runs prior-art retrieval via [QueryPreparationService] and evaluates
/// novelty/risk via [PatentabilityAnalyzer].
class PatentabilityController extends Notifier<PatentabilityState> {
  CancellationToken? _activeCancelToken;
  int _generation = 0;
  bool _isDisposed = false;
  bool _isSavingPdf = false;

  @override
  PatentabilityState build() {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _activeCancelToken?.cancel();
    });
    return const PatentabilityState();
  }

  /// Updates the current idea description text.
  void setIdeaText(String value) {
    state = state.copyWith(ideaText: value);
  }

  /// Analyzes [ideaDescription] against local/online prior-art patents.
  Future<void> analyze(String ideaDescription) async {
    final trimmed = ideaDescription.trim();
    if (trimmed.isEmpty) return;

    _activeCancelToken?.cancel();
    final generation = ++_generation;
    final token = CancellationToken();
    _activeCancelToken = token;

    state = state.copyWith(
      ideaText: trimmed,
      isAnalyzing: true,
      clearError: true,
      clearExportedPdfPath: true,
      clearExportError: true,
    );

    try {
      final qpsState = ref.read(queryPreparationServiceProvider);
      final service = qpsState.hasValue
          ? qpsState.requireValue
          : await ref.read(queryPreparationServiceProvider.future);
      if (_isStale(generation, token)) return;

      final ppState = ref.read(patentProvidersProvider);
      final providers = ppState.hasValue
          ? ppState.requireValue
          : await ref.read(patentProvidersProvider.future);
      if (_isStale(generation, token)) return;

      final analyzer = ref.read(patentabilityAnalyzerProvider);
      final settings = ref.read(settingsControllerProvider).valueOrNull;
      final countries = settings?.searchCountries.toList(growable: false) ??
          const <String>[];
      final targetLanguages = settings != null &&
              settings.searchLanguages.isNotEmpty
          ? settings.searchLanguages.toList(growable: false)
          : null;

      final primaryResult = await _executePreparedSearch(
        service: service,
        query: trimmed,
        providers: providers,
        countries: countries,
        targetLanguages: targetLanguages,
        cancelToken: token,
      );
      if (_isStale(generation, token)) return;

      var priorArt = primaryResult?.items ?? const <Patent>[];
      final prepared = primaryResult?.preparedQuery ??
          await service.prepare(
            trimmed,
            countries: countries,
            cancelToken: token,
          );
      if (_isStale(generation, token)) return;

      // For multi-sentence descriptions against strict AND keyword providers,
      // fall back to querying individual extracted features when the full-text
      // search yields no prior art.
      if (priorArt.isEmpty && providers.isNotEmpty) {
        final extracted = analyzer.extractFeatures(trimmed, maxFeatures: 3);
        final fallbackPatents = <Patent>[];
        for (final feature in extracted) {
          if (_isStale(generation, token)) return;
          final featureResult = await _executePreparedSearch(
            service: service,
            query: feature,
            providers: providers,
            countries: countries,
            targetLanguages: targetLanguages,
            cancelToken: token,
          );
          if (featureResult != null) {
            fallbackPatents.addAll(featureResult.items);
          }
        }
        if (fallbackPatents.isNotEmpty) {
          final deduped = const FamilyDeduplicator().deduplicate(fallbackPatents);
          priorArt = const PatentRanker().rank(deduped, prepared);
        }
      }

      if (_isStale(generation, token)) return;

      final report = analyzer.analyze(
        ideaDescription: trimmed,
        priorArt: priorArt,
      );

      final highlightTerms = _collectHighlightTerms(prepared);
      state = state.copyWith(
        isAnalyzing: false,
        report: report,
        highlightTerms: highlightTerms,
        clearError: true,
      );
    } on ProviderCancelledException {
      if (!_isDisposed && generation == _generation) {
        state = state.copyWith(isAnalyzing: false);
      }
    } catch (error) {
      if (!_isDisposed && generation == _generation) {
        state = state.copyWith(
          isAnalyzing: false,
          error: error.toString(),
        );
      }
    } finally {
      if (identical(_activeCancelToken, token)) {
        _activeCancelToken = null;
      }
    }
  }

  /// Generates PDF bytes for the current report and saves via [saver].
  Future<void> exportPdf({
    required BuildContext context,
    required PatentabilityPdfSaver saver,
  }) async {
    final report = state.report;
    if (report == null || state.isExportingPdf || _isSavingPdf) return;

    _isSavingPdf = true;
    state = state.copyWith(
      isExportingPdf: true,
      clearExportedPdfPath: true,
      clearExportError: true,
    );

    try {
      final bytes = await PatentabilityPdfExporter.buildPdf(report);
      if (!_isDisposed) {
        state = state.copyWith(isExportingPdf: false);
      }
      if (!context.mounted) {
        return;
      }

      final savedPath = await saver(
        context: context,
        report: report,
        pdfBytes: bytes,
      );
      if (!_isDisposed) {
        state = state.copyWith(
          isExportingPdf: false,
          exportedPdfPath: savedPath,
        );
      }
    } catch (error) {
      if (!_isDisposed) {
        state = state.copyWith(
          isExportingPdf: false,
          exportError: error.toString(),
        );
      }
    } finally {
      _isSavingPdf = false;
    }
  }

  bool _isStale(int generation, CancellationToken token) =>
      _isDisposed || generation != _generation || token.isCancelled;

  static Future<ExecutedSearchResult?> _executePreparedSearch({
    required QueryPreparationService service,
    required String query,
    required List<PatentProvider> providers,
    required List<String> countries,
    List<String>? targetLanguages,
    required CancellationToken cancelToken,
  }) async {
    ExecutedSearchResult? result;
    await for (final progress in service.executeSearch(
      query: query,
      providers: providers,
      countries: countries,
      targetLanguages: targetLanguages,
      cancelToken: cancelToken,
    )) {
      if (progress.stage == SearchStage.completed) {
        result = progress.result;
      } else if (progress.stage == SearchStage.failed) {
        if (progress.error != null) {
          throw progress.error!;
        }
        throw StateError(progress.message);
      } else if (progress.stage == SearchStage.cancelled) {
        throw const ProviderCancelledException();
      }
    }
    return result;
  }

  static List<String> _collectHighlightTerms(PreparedQuery prepared) {
    final seen = <String>{};
    final terms = <String>[];
    void addTerm(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      if (seen.add(trimmed.toLowerCase())) {
        terms.add(trimmed);
      }
    }

    for (final t in prepared.normalized.tokens) {
      addTerm(t);
    }
    for (final t in prepared.translatedTerms) {
      addTerm(t);
    }
    for (final t in prepared.expandedSynonyms) {
      addTerm(t);
    }
    return List<String>.unmodifiable(terms);
  }
}

/// Global provider managing the patentability check workflow and report.
final patentabilityControllerProvider =
    NotifierProvider<PatentabilityController, PatentabilityState>(
  PatentabilityController.new,
);

/// Interactive view for [SearchMode.patentability]: idea description input,
/// preliminary risk/feature report, clickable prior-art patents, and PDF export.
class PatentabilityReportView extends ConsumerStatefulWidget {
  const PatentabilityReportView({
    this.onSavePdf,
    super.key,
  });

  /// Optional override for PDF save handling (defaults to [patentabilityPdfSaverProvider]).
  final PatentabilityPdfSaver? onSavePdf;

  @override
  ConsumerState<PatentabilityReportView> createState() =>
      _PatentabilityReportViewState();
}

class _PatentabilityReportViewState
    extends ConsumerState<PatentabilityReportView> {
  late final TextEditingController _ideaController;

  @override
  void initState() {
    super.initState();
    _ideaController = TextEditingController(
      text: ref.read(patentabilityControllerProvider).ideaText,
    );
  }

  @override
  void dispose() {
    _ideaController.dispose();
    super.dispose();
  }

  void _openPatent(Patent patent, List<String> highlightTerms) {
    context.push(
      buildPatentDetailLocation(patent.number, fallbackId: patent.id),
      extra: PatentDetailRouteArgs(
        patent: patent,
        highlightTerms: highlightTerms,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    ref.listen<PatentabilityState>(patentabilityControllerProvider, (prev, next) {
      if (prev?.ideaText != next.ideaText &&
          _ideaController.text != next.ideaText &&
          next.ideaText.isNotEmpty) {
        _ideaController.value = TextEditingValue(
          text: next.ideaText,
          selection: TextSelection.collapsed(offset: next.ideaText.length),
        );
      }
    });

    final state = ref.watch(patentabilityControllerProvider);
    final controller = ref.read(patentabilityControllerProvider.notifier);

    return Column(
      key: const Key('patentability_report_view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: EdgeInsets.all(spacing.md + 2),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(radii.lg),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.verified_outlined,
                    size: 19,
                    color: colors.accent,
                  ),
                  SizedBox(width: spacing.xs + 2),
                  Expanded(
                    child: Text(
                      l10n.patentabilityTitle,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              Text(
                l10n.patentabilitySubtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              SizedBox(height: spacing.md),
              Text(
                l10n.patentabilityIdeaLabel,
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              SizedBox(height: spacing.xs + 2),
              TextField(
                key: const Key('patentability_idea_field'),
                controller: _ideaController,
                minLines: 4,
                maxLines: 8,
                onChanged: controller.setIdeaText,
                style: textTheme.bodyMedium?.copyWith(color: colors.textPrimary),
                cursorColor: colors.accent,
                decoration: InputDecoration(
                  hintText: l10n.patentabilityIdeaHint,
                  hintStyle: textTheme.bodyMedium?.copyWith(
                    color: colors.textMuted,
                  ),
                  filled: true,
                  fillColor: colors.surfaceElevated,
                  contentPadding: EdgeInsets.all(spacing.md),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radii.md),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radii.md),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(radii.md),
                    borderSide: BorderSide(color: colors.accent, width: 1.5),
                  ),
                ),
              ),
              SizedBox(height: spacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  AppButton(
                    key: const Key('patentability_analyze_button'),
                    label: state.isAnalyzing
                        ? l10n.patentabilityAnalyzingLabel
                        : l10n.patentabilityAnalyzeButton,
                    icon: Icons.analytics_outlined,
                    isLoading: state.isAnalyzing,
                    onPressed: state.isAnalyzing
                        ? null
                        : () => controller.analyze(_ideaController.text),
                  ),
                ],
              ),
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeIn,
          child: state.error != null
              ? Padding(
                  key: const ValueKey<String>('patentability_stage_error'),
                  padding: EdgeInsets.only(top: spacing.md),
                  child: EmptyState(
                    icon: Icons.error_outline_rounded,
                    title: l10n.patentabilityErrorTitle,
                    description: state.error!,
                    actionLabel: l10n.searchRetryButton,
                    onAction: () => controller.analyze(_ideaController.text),
                  ),
                )
              : state.report != null
                  ? Padding(
                      key: ValueKey<String>(
                        'patentability_stage_report_${state.report!.ideaTitle}_${state.report!.overlapScore}',
                      ),
                      padding: EdgeInsets.only(top: spacing.lg),
                      child: _ReportBody(
                        report: state.report!,
                        highlightTerms: state.highlightTerms,
                        isExportingPdf: state.isExportingPdf,
                        exportedPdfPath: state.exportedPdfPath,
                        exportError: state.exportError,
                        onPatentTap: (patent) =>
                            _openPatent(patent, state.highlightTerms),
                        onExportPdf: () {
                          final PatentabilityPdfSaver saver =
                              widget.onSavePdf != null
                                  ? widget.onSavePdf!
                                  : ref.read(patentabilityPdfSaverProvider);
                          controller.exportPdf(
                              context: context, saver: saver);
                        },
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey<String>('patentability_stage_idle'),
                    ),
        ),
      ],
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({
    required this.report,
    required this.highlightTerms,
    required this.isExportingPdf,
    required this.exportedPdfPath,
    required this.exportError,
    required this.onPatentTap,
    required this.onExportPdf,
  });

  final PatentabilityReport report;
  final List<String> highlightTerms;
  final bool isExportingPdf;
  final String? exportedPdfPath;
  final String? exportError;
  final ValueChanged<Patent> onPatentTap;
  final VoidCallback onExportPdf;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final patentLookup = <String, Patent>{
      for (final p in report.priorArtPatents) p.number: p,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _RiskSummaryCard(
          report: report,
          isExportingPdf: isExportingPdf,
          onExportPdf: onExportPdf,
        ),
        if (exportedPdfPath != null) ...<Widget>[
          SizedBox(height: spacing.sm + 2),
          _StatusFeedbackBanner(
            key: const Key('patentability_pdf_saved_banner'),
            icon: Icons.check_circle_outline_rounded,
            message: l10n.patentabilityExportPdfSaved(exportedPdfPath!),
            color: colors.statusActive,
            backgroundColor: colors.statusActiveSubtle,
          ),
        ],
        if (exportError != null) ...<Widget>[
          SizedBox(height: spacing.sm + 2),
          _StatusFeedbackBanner(
            key: const Key('patentability_pdf_error_banner'),
            icon: Icons.error_outline_rounded,
            message: l10n.patentabilityExportPdfError(exportError!),
            color: colors.statusRevoked,
            backgroundColor: colors.statusRevokedSubtle,
          ),
        ],
        SizedBox(height: spacing.md),
        _DisclaimerBanner(disclaimer: report.disclaimer),
        SizedBox(height: spacing.lg),
        _SectionCard(
          title: l10n.patentabilitySectionFeatures,
          icon: Icons.fact_check_outlined,
          child: report.featureComparison.isEmpty
              ? Text(
                  l10n.patentabilityNoFeatures,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                )
              : _FeatureComparisonTable(
                  rows: report.featureComparison,
                  onPatentNumberTap: (number) {
                    final matched = patentLookup[number];
                    if (matched != null) {
                      onPatentTap(matched);
                    }
                  },
                ),
        ),
        SizedBox(height: spacing.md),
        _SectionCard(
          title: l10n.patentabilitySectionPriorArt,
          icon: Icons.library_books_outlined,
          child: report.priorArtPatents.isEmpty
              ? Text(
                  l10n.patentabilityNoPriorArt,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                )
              : Column(
                  key: const Key('patentability_prior_art_list'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0;
                        i < report.priorArtPatents.length;
                        i++) ...<Widget>[
                      if (i > 0) SizedBox(height: spacing.sm),
                      _PriorArtItemTile(
                        patent: report.priorArtPatents[i],
                        onTap: () => onPatentTap(report.priorArtPatents[i]),
                      ),
                    ],
                  ],
                ),
        ),
        SizedBox(height: spacing.md),
        _SectionCard(
          title: l10n.patentabilitySectionRecommendations,
          icon: Icons.lightbulb_outline_rounded,
          child: Column(
            key: const Key('patentability_recommendations'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0;
                  i < report.recommendations.length;
                  i++) ...<Widget>[
                if (i > 0) SizedBox(height: spacing.xs + 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      margin: const EdgeInsets.only(top: 6),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(radii.pill),
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    Expanded(
                      child: Text(
                        report.recommendations[i],
                        style: textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RiskSummaryCard extends StatelessWidget {
  const _RiskSummaryCard({
    required this.report,
    required this.isExportingPdf,
    required this.onExportPdf,
  });

  final PatentabilityReport report;
  final bool isExportingPdf;
  final VoidCallback onExportPdf;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final (riskLabel, riskFg, riskBg, riskIcon) = switch (report.riskLevel) {
      PatentabilityRisk.low => (
          l10n.patentabilityRiskLow,
          colors.statusActive,
          colors.statusActiveSubtle,
          Icons.check_circle_outline_rounded,
        ),
      PatentabilityRisk.medium => (
          l10n.patentabilityRiskMedium,
          colors.statusPending,
          colors.statusPendingSubtle,
          Icons.warning_amber_rounded,
        ),
      PatentabilityRisk.high => (
          l10n.patentabilityRiskHigh,
          colors.statusRevoked,
          colors.statusRevokedSubtle,
          Icons.report_problem_outlined,
        ),
    };

    return Container(
      padding: EdgeInsets.all(spacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.lg),
        border: Border.all(color: colors.border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: spacing.md,
        runSpacing: spacing.md,
        children: <Widget>[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Container(
                      key: const Key('patentability_risk_badge'),
                      padding: EdgeInsets.symmetric(
                        horizontal: spacing.sm + 2,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: riskBg,
                        borderRadius: BorderRadius.circular(radii.pill),
                        border:
                            Border.all(color: riskFg.withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(riskIcon, size: 15, color: riskFg),
                          const SizedBox(width: 6),
                          Text(
                            riskLabel,
                            style: textTheme.labelMedium?.copyWith(
                              color: riskFg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      key: const Key('patentability_overlap_score'),
                      padding: EdgeInsets.symmetric(
                        horizontal: spacing.sm + 2,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated,
                        borderRadius: BorderRadius.circular(radii.pill),
                        border: Border.all(color: colors.border),
                      ),
                      child: Text(
                        l10n.patentabilityOverlapScore(
                          report.overlapScore.toStringAsFixed(1),
                        ),
                        style: AppTypography.mono(colors, fontSize: 12)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: spacing.sm),
                Text(
                  report.ideaTitle,
                  style: textTheme.titleLarge,
                ),
                SizedBox(height: spacing.xs),
                Text(
                  l10n.patentabilityFeatureCounts(
                    report.coveredFeatureCount,
                    report.featureComparison.length,
                    report.novelFeatureCount,
                  ),
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          AppButton(
            key: const Key('patentability_export_pdf_button'),
            label: l10n.patentabilityExportPdfButton,
            variant: AppButtonVariant.secondary,
            icon: Icons.picture_as_pdf_outlined,
            isLoading: isExportingPdf,
            onPressed: isExportingPdf ? null : onExportPdf,
          ),
        ],
      ),
    );
  }
}

class _DisclaimerBanner extends StatelessWidget {
  const _DisclaimerBanner({required this.disclaimer});

  final String disclaimer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('patentability_disclaimer_banner'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.statusPendingSubtle,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(
          color: colors.statusPending.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.gavel_rounded,
            size: 18,
            color: colors.statusPending,
          ),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.patentabilityDisclaimerHeading,
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.statusPending,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  disclaimer,
                  style: textTheme.bodySmall?.copyWith(
                    color: colors.textPrimary,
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.all(spacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.lg),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: colors.accent),
              SizedBox(width: spacing.xs + 2),
              Text(title, style: textTheme.titleMedium),
            ],
          ),
          SizedBox(height: spacing.md),
          child,
        ],
      ),
    );
  }
}

class _FeatureComparisonTable extends StatelessWidget {
  const _FeatureComparisonTable({
    required this.rows,
    required this.onPatentNumberTap,
  });

  final List<FeatureComparisonRow> rows;
  final ValueChanged<String> onPatentNumberTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final headerStyle = textTheme.labelSmall?.copyWith(
      color: colors.textSecondary,
      fontWeight: FontWeight.w700,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radii.md),
      child: Table(
        key: const Key('patentability_feature_table'),
        border: TableBorder.all(color: colors.border),
        columnWidths: const <int, TableColumnWidth>{
          0: FlexColumnWidth(3.0),
          1: FlexColumnWidth(1.2),
          2: FlexColumnWidth(1.0),
          3: FlexColumnWidth(1.3),
          4: FlexColumnWidth(2.0),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: <TableRow>[
          TableRow(
            decoration: BoxDecoration(color: colors.surfaceElevated),
            children: <Widget>[
              _tableCell(
                spacing,
                Text(l10n.patentabilityColFeature, style: headerStyle),
              ),
              _tableCell(
                spacing,
                Text(l10n.patentabilityColStatus, style: headerStyle),
              ),
              _tableCell(
                spacing,
                Text(l10n.patentabilityColConfidence, style: headerStyle),
              ),
              _tableCell(
                spacing,
                Text(l10n.patentabilityColMatchedFields, style: headerStyle),
              ),
              _tableCell(
                spacing,
                Text(l10n.patentabilityColMatchingPatents, style: headerStyle),
              ),
            ],
          ),
          for (final row in rows)
            TableRow(
              children: <Widget>[
                _tableCell(
                  spacing,
                  Text(row.feature, style: textTheme.bodySmall),
                ),
                _tableCell(
                  spacing,
                  _CoveragePill(covered: row.isCoveredByPriorArt),
                ),
                _tableCell(
                  spacing,
                  Text(
                    '${(row.matchConfidence * 100).round()}%',
                    style: AppTypography.mono(colors, fontSize: 12),
                  ),
                ),
                _tableCell(
                  spacing,
                  Text(
                    row.matchedFields ?? '—',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                _tableCell(
                  spacing,
                  row.matchingPatentNumbers.isEmpty
                      ? Text(
                          '—',
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textMuted,
                          ),
                        )
                      : Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: <Widget>[
                            for (final number in row.matchingPatentNumbers)
                              InkWell(
                                onTap: () => onPatentNumberTap(number),
                                child: Text(
                                  number,
                                  style: AppTypography.mono(
                                    colors,
                                    fontSize: 11,
                                  ).copyWith(
                                    color: colors.accent,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  static Widget _tableCell(AppSpacingTokens spacing, Widget child) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm + 2,
        vertical: spacing.sm,
      ),
      child: child,
    );
  }
}

class _CoveragePill extends StatelessWidget {
  const _CoveragePill({required this.covered});

  final bool covered;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final fg = covered ? colors.statusRevoked : colors.statusActive;
    final bg = covered ? colors.statusRevokedSubtle : colors.statusActiveSubtle;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: spacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Text(
        covered
            ? l10n.patentabilityStatusCovered
            : l10n.patentabilityStatusNovel,
        style: textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PriorArtItemTile extends StatelessWidget {
  const _PriorArtItemTile({
    required this.patent,
    required this.onTap,
  });

  final Patent patent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: colors.surfaceElevated,
      borderRadius: BorderRadius.circular(radii.md),
      child: InkWell(
        key: Key('patentability_prior_art_${patent.number}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(radii.md),
        child: Container(
          padding: EdgeInsets.all(spacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radii.md),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: spacing.sm,
                      runSpacing: spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          patent.number,
                          style: AppTypography.mono(colors, fontSize: 12)
                              .copyWith(
                            color: colors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (patent.country.trim().isNotEmpty)
                          Text(
                            patent.country.trim().toUpperCase(),
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                        for (final ipc in patent.ipc.take(2))
                          Text(
                            ipc,
                            style: AppTypography.mono(colors, fontSize: 11)
                                .copyWith(color: colors.textSecondary),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      patent.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall,
                    ),
                    if (patent.abstract != null &&
                        patent.abstract!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        patent.abstract!.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              Icon(
                Icons.chevron_right_rounded,
                color: colors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusFeedbackBanner extends StatelessWidget {
  const _StatusFeedbackBanner({
    required this.icon,
    required this.message,
    required this.color,
    required this.backgroundColor,
    super.key,
  });

  final IconData icon;
  final String message;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _PatentabilityPdfPathDialog extends StatefulWidget {
  const _PatentabilityPdfPathDialog({required this.initialPath});

  final String initialPath;

  @override
  State<_PatentabilityPdfPathDialog> createState() =>
      _PatentabilityPdfPathDialogState();
}

class _PatentabilityPdfPathDialogState
    extends State<_PatentabilityPdfPathDialog> {
  late final TextEditingController _pathController;

  @override
  void initState() {
    super.initState();
    _pathController = TextEditingController(text: widget.initialPath);
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AppDialog(
      title: l10n.patentabilityExportPdfDialogTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const Key('patentability_pdf_path_input'),
            controller: _pathController,
            decoration: InputDecoration(
              labelText: l10n.patentDetailDownloadPdfPathLabel,
              hintText: l10n.patentDetailDownloadPdfPathHint,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      secondaryActionLabel: l10n.patentDetailDownloadPdfCancel,
      onSecondaryAction: () => Navigator.of(context).pop(),
      primaryActionLabel: l10n.patentabilityExportPdfButton,
      onPrimaryAction: () {
        final value = _pathController.text.trim();
        Navigator.of(context).pop(value.isEmpty ? null : value);
      },
    );
  }
}
