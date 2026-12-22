import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../search_results/widgets/patent_image_slider.dart';
import '../search_results/widgets/patent_result_card.dart';
import 'patent_detail_controller.dart';
import 'widgets/highlighted_text.dart';
import 'widgets/patent_gallery.dart';
import 'widgets/patent_notes_section.dart';

/// Full patent detail screen with metadata, highlighted text sections,
/// progressive RU translation toggle, favorites, PDF streaming download, and gallery.
class PatentDetailScreen extends ConsumerStatefulWidget {
  const PatentDetailScreen({
    required this.args,
    this.imageBuilder,
    super.key,
  });

  final PatentDetailRouteArgs args;
  final PatentImageWidgetBuilder? imageBuilder;

  @override
  ConsumerState<PatentDetailScreen> createState() => _PatentDetailScreenState();
}

class _PatentDetailScreenState extends ConsumerState<PatentDetailScreen> {
  Future<String> _resolveDefaultPdfPath(String patentNumber) async {
    final safeName = patentNumber
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final fileName = '${safeName.isEmpty ? 'patent' : safeName}.pdf';

    Directory baseDir;
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      baseDir = Directory.systemTemp;
    } else {
      try {
        baseDir = await getDownloadsDirectory() ?? Directory.systemTemp;
      } on MissingPluginException {
        baseDir = Directory.systemTemp;
      } catch (_) {
        baseDir = Directory.systemTemp;
      }
    }
    return p.join(baseDir.path, fileName);
  }

  Future<void> _handleDownloadPdf(
    PatentDetailState detailState,
    PatentDetailController controller,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final pdfUrl = detailState.patent.pdfUrl?.trim();
    if (pdfUrl == null || pdfUrl.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.patentDetailDownloadPdfUnavailable)),
      );
      return;
    }

    final initialPath = await _resolveDefaultPdfPath(detailState.patent.number);
    if (!mounted) return;

    final chosenPath = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _PdfPathPickerDialog(initialPath: initialPath),
    );

    if (chosenPath == null || chosenPath.isEmpty || !mounted) {
      return;
    }

    await controller.downloadPdf(chosenPath);
  }

  Future<void> _handleCopyLink(PatentDetailState detailState) async {
    final l10n = AppLocalizations.of(context)!;
    await Clipboard.setData(ClipboardData(text: detailState.effectiveSourceUrl));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.patentDetailLinkCopied)),
    );
  }

  Future<void> _handleOpenSource(PatentDetailController controller) async {
    final l10n = AppLocalizations.of(context)!;
    final launched = await controller.openOnSourceSite();
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.patentDetailOpenSourceFailed)),
      );
    }
  }

  Future<void> _handleToggleAiTranslation(
    PatentDetailController controller,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final started = await controller.toggleAiTranslation();
    if (!started && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.patentDetailAiNotConfigured),
          action: SnackBarAction(
            label: l10n.patentDetailOpenSettingsAction,
            onPressed: () => context.go('/settings'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final detailState = ref.watch(patentDetailControllerProvider(widget.args));
    final controller =
        ref.read(patentDetailControllerProvider(widget.args).notifier);
    final patent = detailState.patent;
    final matchScore = patent.score?.round().clamp(0, 100);
    final classifications = <String>[...patent.ipc, ...patent.cpc];

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _PatentDetailTopBar(
              patent: patent,
              detailState: detailState,
              onBack: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/');
                }
              },
              onToggleFavorite: controller.toggleFavorite,
              onCopyLink: () => _handleCopyLink(detailState),
              onOpenSource: () => _handleOpenSource(controller),
              onDownloadPdf: () => _handleDownloadPdf(detailState, controller),
              onToggleTranslation: () => controller.setTranslationEnabled(
                !detailState.isMachineTranslationActive,
              ),
              onToggleAiTranslation: () =>
                  _handleToggleAiTranslation(controller),
            ),
            if (detailState.isLoadingDetails)
              const LinearProgressIndicator(
                key: Key('patent_details_loading_bar'),
                minHeight: 2,
              ),
            Expanded(
              child: SelectionArea(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.lg,
                    vertical: spacing.lg,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 940),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (detailState.isDownloadingPdf) ...<Widget>[
                            _PdfProgressBanner(
                              progress: detailState.pdfProgress,
                              onCancel: controller.cancelPdfDownload,
                            ),
                            SizedBox(height: spacing.md),
                          ] else if (detailState.savedPdfPath !=
                              null) ...<Widget>[
                            _FeedbackBanner(
                              key: const Key('patent_pdf_saved_banner'),
                              icon: Icons.check_circle_outline_rounded,
                              message: l10n.patentDetailDownloadPdfSaved(
                                detailState.savedPdfPath!,
                              ),
                              color: colors.statusActive,
                              backgroundColor: colors.statusActiveSubtle,
                            ),
                            SizedBox(height: spacing.md),
                          ] else if (detailState.pdfError != null) ...<Widget>[
                            _FeedbackBanner(
                              key: const Key('patent_pdf_error_banner'),
                              icon: Icons.error_outline_rounded,
                              message: l10n.patentDetailDownloadPdfError(
                                detailState.pdfError!,
                              ),
                              color: colors.statusRevoked,
                              backgroundColor: colors.statusRevokedSubtle,
                            ),
                            SizedBox(height: spacing.md),
                          ],
                          if (detailState.showMachineTranslationBadge) ...<Widget>[
                            Wrap(
                              spacing: spacing.sm,
                              runSpacing: spacing.xs,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                _MachineTranslationBadge(
                                  isTranslating: detailState.isTranslating,
                                  isAi: detailState.isAiTranslationActive,
                                ),
                                if (detailState.translationError != null)
                                  Text(
                                    l10n.patentDetailTranslationError(
                                      detailState.translationError!,
                                    ),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colors.statusRevoked,
                                    ),
                                  ),
                              ],
                            ),
                            SizedBox(height: spacing.md),
                          ],
                          _HeaderCard(
                            patent: patent,
                            detailState: detailState,
                            matchScore: matchScore,
                            classifications: classifications,
                          ),
                          SizedBox(height: spacing.lg),
                          _DocumentSection(
                            key: const Key('patent_section_abstract'),
                            title: l10n.patentDetailSectionAbstract,
                            isTranslating: detailState.isBlockTranslating(
                              PatentTranslationBlock.abstract,
                            ),
                            translatingIndicatorKey:
                                const Key('patent_translating_abstract'),
                            child: HighlightedText(
                              text: (detailState.displayAbstract != null &&
                                      detailState.displayAbstract!
                                          .trim()
                                          .isNotEmpty)
                                  ? detailState.displayAbstract!.trim()
                                  : l10n.patentNoAbstract,
                              terms: detailState.highlightTerms,
                              style: textTheme.bodyLarge?.copyWith(
                                height: 1.55,
                                color: (detailState.displayAbstract != null &&
                                        detailState.displayAbstract!
                                            .trim()
                                            .isNotEmpty)
                                    ? colors.textPrimary
                                    : colors.textMuted,
                              ),
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          _DocumentSection(
                            key: const Key('patent_section_claims'),
                            title: l10n.patentDetailSectionClaims,
                            isTranslating: detailState.isBlockTranslating(
                              PatentTranslationBlock.claims,
                            ),
                            translatingIndicatorKey:
                                const Key('patent_translating_claims'),
                            child: HighlightedText(
                              text: (detailState.displayClaims != null &&
                                      detailState.displayClaims!
                                          .trim()
                                          .isNotEmpty)
                                  ? detailState.displayClaims!.trim()
                                  : l10n.patentDetailNoClaims,
                              terms: detailState.highlightTerms,
                              style: textTheme.bodyMedium?.copyWith(
                                height: 1.6,
                                color: (detailState.displayClaims != null &&
                                        detailState.displayClaims!
                                            .trim()
                                            .isNotEmpty)
                                    ? colors.textPrimary
                                    : colors.textMuted,
                              ),
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          _DocumentSection(
                            key: const Key('patent_section_description'),
                            title: l10n.patentDetailSectionDescription,
                            isTranslating: detailState.isBlockTranslating(
                              PatentTranslationBlock.description,
                            ),
                            translatingIndicatorKey:
                                const Key('patent_translating_description'),
                            child: HighlightedText(
                              text: (detailState.displayDescription != null &&
                                      detailState.displayDescription!
                                          .trim()
                                          .isNotEmpty)
                                  ? detailState.displayDescription!.trim()
                                  : l10n.patentDetailNoDescription,
                              terms: detailState.highlightTerms,
                              style: textTheme.bodyMedium?.copyWith(
                                height: 1.6,
                                color:
                                    (detailState.displayDescription != null &&
                                            detailState.displayDescription!
                                                .trim()
                                                .isNotEmpty)
                                        ? colors.textPrimary
                                        : colors.textMuted,
                              ),
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          Container(
                            key: const Key('patent_section_gallery'),
                            padding: EdgeInsets.all(spacing.lg),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(radii.lg),
                              border: Border.all(color: colors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  l10n.patentDetailSectionGallery,
                                  style: textTheme.titleMedium,
                                ),
                                SizedBox(height: spacing.md),
                                PatentGallery(
                                  images: patent.images,
                                  imageBuilder: widget.imageBuilder,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: spacing.md),
                          PatentNotesSection(
                            patentId: patent.id.trim().isNotEmpty
                                ? patent.id
                                : patent.number,
                          ),
                        ],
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

class _PatentDetailTopBar extends StatelessWidget {
  const _PatentDetailTopBar({
    required this.patent,
    required this.detailState,
    required this.onBack,
    required this.onToggleFavorite,
    required this.onCopyLink,
    required this.onOpenSource,
    required this.onDownloadPdf,
    required this.onToggleTranslation,
    required this.onToggleAiTranslation,
  });

  final Patent patent;
  final PatentDetailState detailState;
  final VoidCallback onBack;
  final VoidCallback onToggleFavorite;
  final VoidCallback onCopyLink;
  final VoidCallback onOpenSource;
  final VoidCallback onDownloadPdf;
  final VoidCallback onToggleTranslation;
  final VoidCallback onToggleAiTranslation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final countryCode = patent.country.trim().toUpperCase();
    final flag = countryFlagGlyph(countryCode);
    final expandedCountry = formatCountryWithName(
      countryCode,
      Localizations.localeOf(context),
    );

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: spacing.sm,
        runSpacing: spacing.xs,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppTooltip(
                message: l10n.patentDetailBackTooltip,
                child: IconButton(
                  key: const Key('patent_back_button'),
                  icon: Icon(
                    Icons.arrow_back_rounded,
                    size: 20,
                    color: colors.textPrimary,
                  ),
                  tooltip: l10n.patentDetailBackTooltip,
                  onPressed: onBack,
                ),
              ),
              SizedBox(width: spacing.xs),
              if (countryCode.isNotEmpty) ...<Widget>[
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.sm,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(radii.sm),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (flag != null) ...<Widget>[
                        Text(flag, style: const TextStyle(fontSize: 12)),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        expandedCountry,
                        style: textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: spacing.sm),
              ],
              Text(
                patent.number,
                style: AppTypography.mono(colors, fontSize: 13).copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: spacing.xs + 2,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              AppTooltip(
                message: detailState.isFavorite
                    ? l10n.patentDetailFavoriteRemove
                    : l10n.patentDetailFavoriteAdd,
                child: IconButton(
                  key: const Key('patent_favorite_button'),
                  icon: Icon(
                    detailState.isFavorite
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 20,
                    color: detailState.isFavorite
                        ? colors.accent
                        : colors.textSecondary,
                  ),
                  tooltip: detailState.isFavorite
                      ? l10n.patentDetailFavoriteRemove
                      : l10n.patentDetailFavoriteAdd,
                  onPressed: onToggleFavorite,
                ),
              ),
              AppButton(
                key: const Key('patent_copy_link_button'),
                label: l10n.patentDetailCopyLink,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                icon: Icons.link_rounded,
                onPressed: onCopyLink,
              ),
              AppButton(
                key: const Key('patent_open_source_button'),
                label: l10n.patentDetailOpenSource,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                icon: Icons.open_in_new_rounded,
                onPressed: onOpenSource,
              ),
              AppButton(
                key: const Key('patent_download_pdf_button'),
                label: l10n.patentDetailDownloadPdf,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                icon: Icons.download_rounded,
                isLoading: detailState.isDownloadingPdf,
                onPressed: detailState.isDownloadingPdf ? null : onDownloadPdf,
              ),
              AppButton(
                key: const Key('patent_translate_toggle'),
                label: detailState.isMachineTranslationActive
                    ? l10n.patentDetailShowOriginal
                    : l10n.patentDetailTranslateToRu,
                variant: detailState.isMachineTranslationActive
                    ? AppButtonVariant.primary
                    : AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                icon: Icons.translate_rounded,
                onPressed: onToggleTranslation,
              ),
              AppButton(
                key: const Key('patent_ai_translate_button'),
                label: detailState.isAiTranslationActive
                    ? l10n.patentDetailShowOriginal
                    : l10n.patentDetailAiTranslate,
                variant: detailState.isAiTranslationActive
                    ? AppButtonVariant.primary
                    : AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                icon: Icons.auto_awesome_rounded,
                onPressed: onToggleAiTranslation,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.patent,
    required this.detailState,
    required this.matchScore,
    required this.classifications,
  });

  final Patent patent;
  final PatentDetailState detailState;
  final int? matchScore;
  final List<String> classifications;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final statusLabel = _localizedStatus(l10n, patent.status);
    final expandedCountry = formatCountryWithName(
      patent.country,
      Localizations.localeOf(context),
    );
    final metadataEntries = <_MetadataEntry>[
      _MetadataEntry(l10n.patentDetailMetaNumber, patent.number, mono: true),
      if (expandedCountry.isNotEmpty)
        _MetadataEntry(
          l10n.patentDetailMetaCountry,
          expandedCountry,
        ),
      if (patent.kind != null && patent.kind!.trim().isNotEmpty)
        _MetadataEntry(l10n.patentDetailMetaKind, patent.kind!.trim(), mono: true),
      if (patent.filingDate != null)
        _MetadataEntry(
          l10n.patentDetailMetaFilingDate,
          _formatDate(patent.filingDate!),
          mono: true,
        ),
      if (patent.pubDate != null)
        _MetadataEntry(
          l10n.patentDetailMetaPubDate,
          _formatDate(patent.pubDate!),
          mono: true,
        ),
      if (patent.priorityDate != null)
        _MetadataEntry(
          l10n.patentDetailMetaPriorityDate,
          _formatDate(patent.priorityDate!),
          mono: true,
        ),
      if (patent.applicants.isNotEmpty)
        _MetadataEntry(
          l10n.patentDetailMetaApplicants,
          patent.applicants.join('; '),
        ),
      if (patent.inventors.isNotEmpty)
        _MetadataEntry(
          l10n.patentDetailMetaInventors,
          patent.inventors.join('; '),
        ),
      if (patent.familyId != null && patent.familyId!.trim().isNotEmpty)
        _MetadataEntry(
          l10n.patentDetailMetaFamilyId,
          patent.familyId!.trim(),
          mono: true,
        ),
      _MetadataEntry(
        l10n.patentDetailMetaCitations,
        '${patent.citations.length}',
        mono: true,
      ),
    ];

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    HighlightedText(
                      text: detailState.displayTitle,
                      terms: detailState.highlightTerms,
                      style: textTheme.headlineSmall,
                    ),
                    if (detailState.isBlockTranslating(
                      PatentTranslationBlock.title,
                    )) ...<Widget>[
                      SizedBox(height: spacing.xs),
                      _BlockTranslatingIndicator(
                        key: const Key('patent_translating_title'),
                        label: l10n.patentDetailTranslatingBlock,
                      ),
                    ],
                  ],
                ),
              ),
              if (matchScore != null) ...<Widget>[
                SizedBox(width: spacing.md),
                MatchScoreIndicator(
                  score: matchScore!,
                  style: MatchScoreStyle.ring,
                  label: l10n.matchScoreLabel,
                ),
              ],
            ],
          ),
          SizedBox(height: spacing.md),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              StatusBadge(status: patent.status, label: statusLabel),
              if (patent.language.trim().isNotEmpty)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.sm,
                    vertical: spacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceElevated,
                    borderRadius: BorderRadius.circular(radii.pill),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    patent.language.trim().toUpperCase(),
                    style: AppTypography.mono(colors, fontSize: 11),
                  ),
                ),
            ],
          ),
          SizedBox(height: spacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 680
                  ? 3
                  : (constraints.maxWidth >= 420 ? 2 : 1);
              final itemWidth =
                  (constraints.maxWidth - spacing.md * (columns - 1)) / columns;

              return Wrap(
                spacing: spacing.md,
                runSpacing: spacing.md,
                children: <Widget>[
                  for (final entry in metadataEntries)
                    SizedBox(
                      width: itemWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            entry.label,
                            style: textTheme.labelSmall?.copyWith(
                              color: colors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entry.value,
                            style: entry.mono
                                ? AppTypography.mono(colors, fontSize: 12)
                                : textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (classifications.isNotEmpty) ...<Widget>[
            SizedBox(height: spacing.md),
            Text(
              l10n.patentDetailMetaClassification,
              style: textTheme.labelSmall?.copyWith(color: colors.textMuted),
            ),
            SizedBox(height: spacing.xs),
            Wrap(
              spacing: spacing.xs + 2,
              runSpacing: spacing.xs + 2,
              children: <Widget>[
                for (final code in classifications)
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(radii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      code,
                      style: AppTypography.mono(colors, fontSize: 11).copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _localizedStatus(AppLocalizations l10n, PatentStatus status) {
    return switch (status) {
      PatentStatus.active => l10n.statusActive,
      PatentStatus.pending => l10n.statusPending,
      PatentStatus.expired => l10n.statusExpired,
      PatentStatus.revoked => l10n.statusRevoked,
      PatentStatus.unknown => l10n.statusUnknown,
    };
  }
}

class _MetadataEntry {
  const _MetadataEntry(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;
}

class _DocumentSection extends StatelessWidget {
  const _DocumentSection({
    required this.title,
    required this.isTranslating,
    required this.translatingIndicatorKey,
    required this.child,
    super.key,
  });

  final String title;
  final bool isTranslating;
  final Key translatingIndicatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            children: <Widget>[
              Text(title, style: textTheme.titleMedium),
              if (isTranslating)
                _BlockTranslatingIndicator(
                  key: translatingIndicatorKey,
                  label: l10n.patentDetailTranslatingBlock,
                ),
            ],
          ),
          SizedBox(height: spacing.md),
          child,
        ],
      ),
    );
  }
}

class _MachineTranslationBadge extends StatelessWidget {
  const _MachineTranslationBadge({
    required this.isTranslating,
    this.isAi = false,
  });

  final bool isTranslating;
  final bool isAi;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      key: const Key('patent_machine_translation_badge'),
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm + 2,
        vertical: spacing.xs + 1,
      ),
      decoration: BoxDecoration(
        color: colors.accentSubtle,
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            isAi ? Icons.auto_awesome_rounded : Icons.translate_rounded,
            size: 14,
            color: colors.accent,
          ),
          SizedBox(width: spacing.xs + 2),
          Text(
            isAi
                ? l10n.patentDetailAiTranslationBadge
                : l10n.patentDetailMachineTranslationBadge,
            style: textTheme.labelMedium?.copyWith(
              color: colors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (isTranslating) ...<Widget>[
            SizedBox(width: spacing.sm),
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.accent,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BlockTranslatingIndicator extends StatelessWidget {
  const _BlockTranslatingIndicator({
    required this.label,
    super.key,
  });

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: colors.accent,
          ),
        ),
        SizedBox(width: spacing.xs + 2),
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: colors.accent),
        ),
      ],
    );
  }
}

class _PdfProgressBanner extends StatelessWidget {
  const _PdfProgressBanner({
    required this.progress,
    required this.onCancel,
  });

  final double progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final percent = (progress * 100).round().clamp(0, 100);

    return Container(
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.patentDetailDownloadPdfProgress(percent),
                  style: textTheme.labelMedium,
                ),
              ),
              AppButton(
                key: const Key('patent_pdf_cancel_button'),
                label: l10n.patentDetailDownloadPdfCancel,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.sm,
                onPressed: onCancel,
              ),
            ],
          ),
          SizedBox(height: spacing.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(radii.pill),
            child: LinearProgressIndicator(
              key: const Key('patent_pdf_progress_indicator'),
              value: progress > 0 ? progress.clamp(0.0, 1.0) : null,
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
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

class _PdfPathPickerDialog extends StatefulWidget {
  const _PdfPathPickerDialog({required this.initialPath});

  final String initialPath;

  @override
  State<_PdfPathPickerDialog> createState() => _PdfPathPickerDialogState();
}

class _PdfPathPickerDialogState extends State<_PdfPathPickerDialog> {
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
      title: l10n.patentDetailDownloadPdfTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const Key('patent_pdf_path_input'),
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
      primaryActionLabel: l10n.patentDetailDownloadPdfConfirm,
      onPrimaryAction: () {
        final value = _pathController.text.trim();
        Navigator.of(context).pop(value.isEmpty ? null : value);
      },
    );
  }
}

/// Expands a patent office / country abbreviation with its full name in
/// parentheses, e.g. `US (США)` in Russian or `US (USA)` in English.
String formatCountryWithName(String rawCode, Locale locale) {
  final code = rawCode.trim().toUpperCase();
  if (code.isEmpty) return '';
  final isRu = locale.languageCode.toLowerCase() == 'ru';
  final names = isRu ? _countryNamesRu : _countryNamesEn;
  final fullName = names[code];
  if (fullName == null || fullName.isEmpty) {
    return code;
  }
  return '$code ($fullName)';
}

const Map<String, String> _countryNamesRu = <String, String>{
  'WO': 'ВОИС / PCT',
  'EP': 'ЕПВ',
  'EA': 'ЕАПВ',
  'US': 'США',
  'RU': 'Россия',
  'SU': 'СССР',
  'CN': 'Китай',
  'JP': 'Япония',
  'KR': 'Южная Корея',
  'DE': 'Германия',
  'FR': 'Франция',
  'GB': 'Великобритания',
  'CA': 'Канада',
  'AU': 'Австралия',
  'SE': 'Швеция',
  'CH': 'Швейцария',
  'NL': 'Нидерланды',
  'IT': 'Италия',
  'ES': 'Испания',
  'PL': 'Польша',
  'UA': 'Украина',
  'BY': 'Беларусь',
  'KZ': 'Казахстан',
  'IN': 'Индия',
  'BR': 'Бразилия',
  'IL': 'Израиль',
  'TW': 'Тайвань',
  'SG': 'Сингапур',
  'AT': 'Австрия',
  'BE': 'Бельгия',
  'DK': 'Дания',
  'FI': 'Финляндия',
  'NO': 'Норвегия',
  'CZ': 'Чехия',
  'MX': 'Мексика',
  'ZA': 'ЮАР',
  'NZ': 'Новая Зеландия',
  'TR': 'Турция',
  'HK': 'Гонконг',
};

const Map<String, String> _countryNamesEn = <String, String>{
  'WO': 'WIPO / PCT',
  'EP': 'EPO',
  'EA': 'EAPO',
  'US': 'USA',
  'RU': 'Russia',
  'SU': 'USSR',
  'CN': 'China',
  'JP': 'Japan',
  'KR': 'South Korea',
  'DE': 'Germany',
  'FR': 'France',
  'GB': 'United Kingdom',
  'CA': 'Canada',
  'AU': 'Australia',
  'SE': 'Sweden',
  'CH': 'Switzerland',
  'NL': 'Netherlands',
  'IT': 'Italy',
  'ES': 'Spain',
  'PL': 'Poland',
  'UA': 'Ukraine',
  'BY': 'Belarus',
  'KZ': 'Kazakhstan',
  'IN': 'India',
  'BR': 'Brazil',
  'IL': 'Israel',
  'TW': 'Taiwan',
  'SG': 'Singapore',
  'AT': 'Austria',
  'BE': 'Belgium',
  'DK': 'Denmark',
  'FI': 'Finland',
  'NO': 'Norway',
  'CZ': 'Czechia',
  'MX': 'Mexico',
  'ZA': 'South Africa',
  'NZ': 'New Zealand',
  'TR': 'Turkey',
  'HK': 'Hong Kong',
};
