import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/theme_controller.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';

/// Interactive desktop gallery showcasing all 10 UI-kit components.
class ComponentGalleryScreen extends ConsumerStatefulWidget {
  const ComponentGalleryScreen({super.key});

  @override
  ConsumerState<ComponentGalleryScreen> createState() =>
      _ComponentGalleryScreenState();
}

enum _DemoSearchMode {
  keyword,
  semantic,
  image,
}

class _ComponentGalleryScreenState
    extends ConsumerState<ComponentGalleryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _DemoSearchMode _selectedMode = _DemoSearchMode.keyword;
  String? _lastButtonMessage;
  String? _lastCardMessage;
  String? _dialogResultMessage;
  bool _emptyActionTriggered = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openDemoDialog({required bool isDanger}) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showAppDialog<bool>(
      context: context,
      title: isDanger ? l10n.galleryDialogDangerTitle : l10n.galleryDialogTitle,
      content: Text(
        isDanger ? l10n.galleryDialogDangerContent : l10n.galleryDialogContent,
      ),
      primaryActionLabel:
          isDanger ? l10n.galleryDialogDelete : l10n.galleryDialogConfirm,
      secondaryActionLabel: l10n.galleryDialogCancel,
      isDanger: isDanger,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _dialogResultMessage = result == true
          ? l10n.galleryDialogResultConfirmed
          : l10n.galleryDialogResultCancelled;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final settingsAsync = ref.watch(themeControllerProvider);
    final settings = settingsAsync.valueOrNull ?? const ThemeSettingsState();
    final controller = ref.read(themeControllerProvider.notifier);

    final selectedModeLabel = switch (_selectedMode) {
      _DemoSearchMode.keyword => l10n.modeKeywordSearch,
      _DemoSearchMode.semantic => l10n.modeSemanticSearch,
      _DemoSearchMode.image => l10n.modeImageSearch,
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _GalleryTopBar(
              title: l10n.galleryTitle,
              backLabel: l10n.galleryBackToHome,
              themeLightLabel: l10n.themeLight,
              themeDarkLabel: l10n.themeDark,
              themeSystemLabel: l10n.themeSystem,
              languageRuLabel: l10n.languageRu,
              languageEnLabel: l10n.languageEn,
              selectedThemeMode: settings.themeMode,
              selectedLocaleCode: settings.locale.languageCode,
              onBack: () => context.go('/'),
              onThemeChanged: controller.setThemeMode,
              onLocaleChanged: (code) => controller.setLocale(Locale(code)),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.xl,
                  vertical: spacing.lg,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Text(
                          l10n.gallerySubtitle,
                          style: textTheme.bodyLarge?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 1. Buttons
                        _GallerySection(
                          title: l10n.gallerySectionButtons,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                children: <Widget>[
                                  AppButton(
                                    label: l10n.galleryButtonPrimary,
                                    variant: AppButtonVariant.primary,
                                    icon: Icons.check_rounded,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonPrimary,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonSecondary,
                                    variant: AppButtonVariant.secondary,
                                    icon: Icons.tune_rounded,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonSecondary,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonGhost,
                                    variant: AppButtonVariant.ghost,
                                    icon: Icons.open_in_new_rounded,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonGhost,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonDanger,
                                    variant: AppButtonVariant.danger,
                                    icon: Icons.delete_outline_rounded,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonDanger,
                                      );
                                    }),
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.md),
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  AppButton(
                                    label: l10n.galleryButtonSmall,
                                    size: AppButtonSize.sm,
                                    variant: AppButtonVariant.secondary,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonSmall,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonMedium,
                                    size: AppButtonSize.md,
                                    variant: AppButtonVariant.secondary,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonMedium,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonLarge,
                                    size: AppButtonSize.lg,
                                    variant: AppButtonVariant.secondary,
                                    onPressed: () => setState(() {
                                      _lastButtonMessage = l10n
                                          .galleryButtonClicked(
                                        l10n.galleryButtonLarge,
                                      );
                                    }),
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonLoading,
                                    isLoading: true,
                                    onPressed: () {},
                                  ),
                                  AppButton(
                                    label: l10n.galleryButtonDisabled,
                                    onPressed: null,
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.md),
                              SizedBox(
                                width: 280,
                                child: AppButton(
                                  label: l10n.galleryButtonExpanded,
                                  variant: AppButtonVariant.secondary,
                                  expanded: true,
                                  onPressed: () => setState(() {
                                    _lastButtonMessage = l10n
                                        .galleryButtonClicked(
                                      l10n.galleryButtonExpanded,
                                    );
                                  }),
                                ),
                              ),
                              if (_lastButtonMessage != null) ...<Widget>[
                                SizedBox(height: spacing.sm),
                                Text(
                                  _lastButtonMessage!,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 2. Large Search Field
                        _GallerySection(
                          title: l10n.gallerySectionSearch,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              AppSearchField(
                                key: const Key('gallery_search_field'),
                                controller: _searchController,
                                hintText: l10n.gallerySearchHint,
                                onChanged: (value) =>
                                    setState(() => _searchQuery = value),
                                onSubmitted: (value) =>
                                    setState(() => _searchQuery = value),
                                trailing: AppButton(
                                  label: l10n.gallerySearchActionLabel,
                                  size: AppButtonSize.sm,
                                  onPressed: () => setState(() {
                                    _searchQuery = _searchController.text;
                                  }),
                                ),
                              ),
                              SizedBox(height: spacing.sm),
                              Text(
                                _searchQuery.isEmpty
                                    ? l10n.gallerySearchEmptyQuery
                                    : l10n.gallerySearchQueryLabel(_searchQuery),
                                key: const Key('gallery_search_query_output'),
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 3. Mode Chips
                        _GallerySection(
                          title: l10n.gallerySectionModes,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                children: <Widget>[
                                  ModeChip(
                                    key: const Key('mode_chip_keyword'),
                                    label: l10n.modeKeywordSearch,
                                    icon: Icons.text_fields_rounded,
                                    selected: _selectedMode ==
                                        _DemoSearchMode.keyword,
                                    onSelected: (_) => setState(() {
                                      _selectedMode = _DemoSearchMode.keyword;
                                    }),
                                  ),
                                  ModeChip(
                                    key: const Key('mode_chip_semantic'),
                                    label: l10n.modeSemanticSearch,
                                    icon: Icons.hub_outlined,
                                    selected: _selectedMode ==
                                        _DemoSearchMode.semantic,
                                    onSelected: (_) => setState(() {
                                      _selectedMode = _DemoSearchMode.semantic;
                                    }),
                                  ),
                                  ModeChip(
                                    key: const Key('mode_chip_image_disabled'),
                                    label: l10n.modeImageSearch,
                                    icon: Icons.image_search_outlined,
                                    enabled: false,
                                    soonLabel: l10n.modeSoonLabel,
                                    tooltip: l10n.modeImageSoonTooltip,
                                    onSelected: (_) => setState(() {
                                      _selectedMode = _DemoSearchMode.image;
                                    }),
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.sm),
                              Text(
                                l10n.gallerySelectedMode(selectedModeLabel),
                                key: const Key('gallery_selected_mode_output'),
                                style: textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 4. Status Badges (all 5 statuses)
                        _GallerySection(
                          title: l10n.gallerySectionStatuses,
                          child: Wrap(
                            spacing: spacing.sm,
                            runSpacing: spacing.sm,
                            children: <Widget>[
                              StatusBadge(
                                status: PatentStatus.active,
                                label: l10n.statusActive,
                              ),
                              StatusBadge(
                                status: PatentStatus.pending,
                                label: l10n.statusPending,
                              ),
                              StatusBadge(
                                status: PatentStatus.expired,
                                label: l10n.statusExpired,
                              ),
                              StatusBadge(
                                status: PatentStatus.revoked,
                                label: l10n.statusRevoked,
                              ),
                              StatusBadge(
                                status: PatentStatus.unknown,
                                label: l10n.statusUnknown,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 5. Match Score Indicators (ring & bar across 92%, 64%, 28%)
                        _GallerySection(
                          title: l10n.gallerySectionMatchScore,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: spacing.lg,
                                runSpacing: spacing.md,
                                children: <Widget>[
                                  MatchScoreIndicator(
                                    score: 92,
                                    style: MatchScoreStyle.ring,
                                    label: l10n.matchScoreHigh,
                                  ),
                                  MatchScoreIndicator(
                                    score: 64,
                                    style: MatchScoreStyle.ring,
                                    label: l10n.matchScoreMedium,
                                  ),
                                  MatchScoreIndicator(
                                    score: 28,
                                    style: MatchScoreStyle.ring,
                                    label: l10n.matchScoreLow,
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.md),
                              Wrap(
                                spacing: spacing.lg,
                                runSpacing: spacing.md,
                                children: <Widget>[
                                  MatchScoreIndicator(
                                    score: 92,
                                    style: MatchScoreStyle.bar,
                                    label: l10n.matchScoreLabel,
                                  ),
                                  MatchScoreIndicator(
                                    score: 64,
                                    style: MatchScoreStyle.bar,
                                    label: l10n.matchScoreLabel,
                                  ),
                                  MatchScoreIndicator(
                                    score: 28,
                                    style: MatchScoreStyle.bar,
                                    label: l10n.matchScoreLabel,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 6. Patent Card Placeholder
                        _GallerySection(
                          title: l10n.gallerySectionPatentCard,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              PatentCardPlaceholder(
                                title: l10n.galleryPatentSampleTitle,
                                summary: l10n.galleryPatentSampleSummary,
                                country: l10n.galleryPatentSampleCountry,
                                number: l10n.galleryPatentSampleNumber,
                                date: l10n.galleryPatentSampleDate,
                                status: PatentStatus.active,
                                statusLabel: l10n.statusActive,
                                matchScore: 92,
                                onTap: () => setState(() {
                                  _lastCardMessage =
                                      l10n.galleryPatentCardTapped(
                                    l10n.galleryPatentSampleNumber,
                                  );
                                }),
                              ),
                              if (_lastCardMessage != null) ...<Widget>[
                                SizedBox(height: spacing.sm),
                                Text(
                                  _lastCardMessage!,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 7. Dialog Trigger
                        _GallerySection(
                          title: l10n.gallerySectionDialog,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                children: <Widget>[
                                  AppButton(
                                    key: const Key('gallery_open_dialog_button'),
                                    label: l10n.galleryDialogTrigger,
                                    variant: AppButtonVariant.primary,
                                    onPressed: () =>
                                        _openDemoDialog(isDanger: false),
                                  ),
                                  AppButton(
                                    key: const Key(
                                      'gallery_open_danger_dialog_button',
                                    ),
                                    label: l10n.galleryDialogDangerTrigger,
                                    variant: AppButtonVariant.danger,
                                    onPressed: () =>
                                        _openDemoDialog(isDanger: true),
                                  ),
                                ],
                              ),
                              if (_dialogResultMessage != null) ...<Widget>[
                                SizedBox(height: spacing.sm),
                                Text(
                                  _dialogResultMessage!,
                                  key: const Key('gallery_dialog_result'),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.accent,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 8. Tooltips
                        _GallerySection(
                          title: l10n.gallerySectionTooltips,
                          child: Wrap(
                            spacing: spacing.md,
                            runSpacing: spacing.sm,
                            children: <Widget>[
                              AppTooltip(
                                message: l10n.galleryTooltipMessage,
                                child: AppButton(
                                  label: l10n.galleryTooltipTarget,
                                  variant: AppButtonVariant.secondary,
                                  icon: Icons.info_outline_rounded,
                                  onPressed: () {},
                                ),
                              ),
                              AppTooltip(
                                message: l10n.galleryTooltipSecondaryMessage,
                                child: AppButton(
                                  label: l10n.galleryTooltipSecondaryTarget,
                                  variant: AppButtonVariant.ghost,
                                  icon: Icons.keyboard_outlined,
                                  onPressed: () {},
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 9. Empty State
                        _GallerySection(
                          title: l10n.gallerySectionEmptyState,
                          child: Container(
                            decoration: BoxDecoration(
                              color: colors.background,
                              borderRadius: BorderRadius.circular(radii.md),
                              border: Border.all(color: colors.border),
                            ),
                            child: Column(
                              children: <Widget>[
                                EmptyState(
                                  icon: Icons.manage_search_rounded,
                                  title: l10n.galleryEmptyTitle,
                                  description: l10n.galleryEmptyDescription,
                                  actionLabel: l10n.galleryEmptyAction,
                                  onAction: () => setState(() {
                                    _emptyActionTriggered = true;
                                  }),
                                ),
                                if (_emptyActionTriggered) ...<Widget>[
                                  Padding(
                                    padding: EdgeInsets.only(bottom: spacing.md),
                                    child: Text(
                                      l10n.galleryEmptyActionTriggered,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: spacing.lg),

                        // 10. Skeleton Loaders
                        _GallerySection(
                          title: l10n.gallerySectionSkeletons,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                l10n.gallerySkeletonBoxLabel,
                                style: textTheme.labelMedium,
                              ),
                              SizedBox(height: spacing.sm),
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.sm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  const SkeletonBox(width: 140, height: 20),
                                  const SkeletonBox(width: 220, height: 14),
                                  SkeletonBox(
                                    width: 84,
                                    height: 28,
                                    borderRadius: BorderRadius.circular(
                                      radii.pill,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.md),
                              Text(
                                l10n.gallerySkeletonCardLabel,
                                style: textTheme.labelMedium,
                              ),
                              SizedBox(height: spacing.sm),
                              const PatentCardSkeleton(),
                            ],
                          ),
                        ),
                      ],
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

class _GalleryTopBar extends StatelessWidget {
  const _GalleryTopBar({
    required this.title,
    required this.backLabel,
    required this.themeLightLabel,
    required this.themeDarkLabel,
    required this.themeSystemLabel,
    required this.languageRuLabel,
    required this.languageEnLabel,
    required this.selectedThemeMode,
    required this.selectedLocaleCode,
    required this.onBack,
    required this.onThemeChanged,
    required this.onLocaleChanged,
  });

  final String title;
  final String backLabel;
  final String themeLightLabel;
  final String themeDarkLabel;
  final String themeSystemLabel;
  final String languageRuLabel;
  final String languageEnLabel;
  final ThemeMode selectedThemeMode;
  final String selectedLocaleCode;
  final VoidCallback onBack;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<String> onLocaleChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: 56,
      padding: EdgeInsets.symmetric(horizontal: spacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: <Widget>[
          AppButton(
            key: const Key('gallery_back_button'),
            label: backLabel,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.sm,
            icon: Icons.arrow_back_rounded,
            onPressed: onBack,
          ),
          SizedBox(width: spacing.md),
          Flexible(
            child: Text(
              title,
              style: textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Spacer(),
          SegmentedButton<ThemeMode>(
            key: const Key('gallery_theme_mode_selector'),
            showSelectedIcon: false,
            segments: <ButtonSegment<ThemeMode>>[
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text(themeLightLabel),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text(themeDarkLabel),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text(themeSystemLabel),
              ),
            ],
            selected: <ThemeMode>{selectedThemeMode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onThemeChanged(selection.first);
              }
            },
          ),
          SizedBox(width: spacing.md),
          SegmentedButton<String>(
            key: const Key('gallery_locale_selector'),
            showSelectedIcon: false,
            segments: <ButtonSegment<String>>[
              ButtonSegment<String>(
                value: 'ru',
                label: Text(languageRuLabel),
              ),
              ButtonSegment<String>(
                value: 'en',
                label: Text(languageEnLabel),
              ),
            ],
            selected: <String>{selectedLocaleCode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onLocaleChanged(selection.first);
              }
            },
          ),
        ],
      ),
    );
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(title, style: textTheme.titleLarge),
            ),
            SizedBox(height: spacing.md),
            child,
          ],
        ),
      ),
    );
  }
}
