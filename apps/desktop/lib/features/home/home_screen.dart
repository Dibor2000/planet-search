import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/appearance_controls.dart';
import '../../app/database_provider.dart';
import '../../app/router.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../modes/advanced_search_panel.dart';
import '../modes/copyright_results_list.dart';
import '../modes/patentability_report_view.dart';
import '../patent_detail/patent_detail_controller.dart';
import '../search_results/widgets/patent_results_list.dart';
import '../search_results/widgets/results_toolbar.dart';
import '../settings/settings_controller.dart';
import 'home_controller.dart';
import 'search_mode.dart';
import 'widgets/history_sidebar.dart';
import 'widgets/search_progress_view.dart';

/// Breakpoint below which the history sidebar moves into a slide-out [Drawer].
const double kHomeSidebarBreakpoint = 840;

/// Main patent search workspace featuring SQLite history sidebar, hero-to-top
/// search bar transition, real-time progress view, and ranked patent cards.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;

  @override
  void initState() {
    super.initState();
    final initialQuery = ref.read(homeControllerProvider).activeQuery ?? '';
    _searchController = TextEditingController(text: initialQuery);
    _searchFocusNode = FocusNode();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submitCurrentQuery() async {
    await ref
        .read(homeControllerProvider.notifier)
        .submitSearch(_searchController.text);
  }

  void _focusSearchBar() {
    _searchFocusNode.requestFocus();
    final text = _searchController.text;
    if (text.isNotEmpty) {
      _searchController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: text.length,
      );
    }
  }

  Future<void> _openSaveSearchDialog(HomeState homeState) async {
    final query = homeState.activeQuery?.trim() ?? '';
    if (query.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;

    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SaveSearchDialog(initialName: query),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;

    await ref.read(savedSearchesRepositoryProvider).create(
          name: name.trim(),
          query: query,
          mode: homeState.activeMode.storageKey,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.saveSearchSavedMessage(name.trim()))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final motionDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 300);
    final panelSizeDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 240);
    final modeSwitchDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 220);

    ref.listen<HomeState>(homeControllerProvider, (previous, next) {
      if (previous?.activeQuery != next.activeQuery) {
        final targetText = next.activeQuery ?? '';
        if (_searchController.text != targetText) {
          _searchController.value = TextEditingValue(
            text: targetText,
            selection: TextSelection.collapsed(offset: targetText.length),
          );
        }
      }
    });

    final homeState = ref.watch(homeControllerProvider);
    final controller = ref.read(homeControllerProvider.notifier);
    final isPatentabilityMode =
        homeState.selectedMode == SearchMode.patentability;
    final isAdvancedMode = homeState.selectedMode == SearchMode.advanced;
    final isIdle = !isPatentabilityMode && !homeState.showResultsWorkspace;
    final hasResults = !isPatentabilityMode &&
        (homeState.hasPatentResults || homeState.hasCopyrightResults);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < kHomeSidebarBreakpoint;

        return CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                _focusSearchBar,
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                _focusSearchBar,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
          drawer: isNarrow
              ? Drawer(
                  width: 292,
                  backgroundColor: colors.surface,
                  child: SafeArea(
                    child: Builder(
                      builder: (drawerContext) => HistorySidebar(
                        onCollapse: () => Navigator.of(drawerContext).pop(),
                        onItemSelected: (_) =>
                            Navigator.of(drawerContext).pop(),
                      ),
                    ),
                  ),
                )
              : null,
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isNarrow)
                  AnimatedContainer(
                    key: const Key('desktop_history_sidebar_container'),
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    width: homeState.sidebarCollapsed ? 0 : 280,
                    child: ClipRect(
                      child: OverflowBox(
                        minWidth: 280,
                        maxWidth: 280,
                        alignment: Alignment.centerLeft,
                        child: IgnorePointer(
                          ignoring: homeState.sidebarCollapsed,
                          child: ExcludeSemantics(
                            excluding: homeState.sidebarCollapsed,
                            child: AnimatedOpacity(
                              duration: disableAnimations
                                  ? Duration.zero
                                  : const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                              opacity: homeState.sidebarCollapsed ? 0.0 : 1.0,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  border: Border(
                                    right: BorderSide(color: colors.border),
                                  ),
                                ),
                                child: HistorySidebar(
                                  onCollapse: () =>
                                      controller.setSidebarCollapsed(true),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _HomeTopBar(
                        isNarrow: isNarrow,
                        isSidebarCollapsed: homeState.sidebarCollapsed,
                        availableWidth: isNarrow || homeState.sidebarCollapsed
                            ? constraints.maxWidth
                            : constraints.maxWidth - 280,
                        onExpandSidebar: () =>
                            controller.setSidebarCollapsed(false),
                        onOpenLibrary: () => context.go('/library'),
                        onOpenGallery: () => context.go('/gallery'),
                      ),
                      Expanded(
                        child: hasResults
                            ? Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: spacing.lg,
                                  vertical: 8,
                                ),
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1120,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Padding(
                                          padding: EdgeInsets.only(
                                            bottom: spacing.sm,
                                          ),
                                          child: _SearchBarWithModes(
                                            selectedMode:
                                                homeState.selectedMode,
                                            searchController: _searchController,
                                            searchFocusNode: _searchFocusNode,
                                            onSelectMode: controller.selectMode,
                                            onSubmit: _submitCurrentQuery,
                                            centeredModes: false,
                                            compact: true,
                                            hasActiveSearch:
                                                homeState.hasActiveSearch,
                                            onSaveSearch: () =>
                                                _openSaveSearchDialog(
                                              homeState,
                                            ),
                                          ),
                                        ),
                                        AnimatedSize(
                                          duration: panelSizeDuration,
                                          curve: Curves.easeOutCubic,
                                          alignment: Alignment.topCenter,
                                          child: _buildModeAnimatedSwitcher(
                                            duration: modeSwitchDuration,
                                            disableAnimations:
                                                disableAnimations,
                                            child: isAdvancedMode
                                                ? (homeState.showAdvancedForm
                                                    ? Padding(
                                                        key: const ValueKey<
                                                            String>(
                                                          'results_panel_advanced_open',
                                                        ),
                                                        padding:
                                                            EdgeInsets.only(
                                                          bottom: spacing.md,
                                                        ),
                                                        child:
                                                            AdvancedSearchPanel(
                                                          params: homeState
                                                              .advancedParams,
                                                          onChanged: controller
                                                              .setAdvancedParams,
                                                          onSubmit:
                                                              _submitCurrentQuery,
                                                          onReset: controller
                                                              .resetAdvancedParams,
                                                          isSearching: homeState
                                                              .isSearching,
                                                        ),
                                                      )
                                                    : Align(
                                                        key: const ValueKey<
                                                            String>(
                                                          'results_panel_advanced_collapsed',
                                                        ),
                                                        alignment:
                                                            Alignment.centerLeft,
                                                        child: Padding(
                                                          padding:
                                                              EdgeInsets.only(
                                                            bottom: spacing.sm,
                                                          ),
                                                          child: AppButton(
                                                            key: const Key(
                                                              'advanced_toggle_filters_button',
                                                            ),
                                                            label: l10n
                                                                .advancedSearchEditFiltersButton,
                                                            variant:
                                                                AppButtonVariant
                                                                    .secondary,
                                                            size: AppButtonSize
                                                                .sm,
                                                            icon: Icons
                                                                .tune_rounded,
                                                            onPressed: controller
                                                                .toggleAdvancedForm,
                                                          ),
                                                        ),
                                                      ))
                                                : SizedBox.shrink(
                                                    key: ValueKey<String>(
                                                      'results_panel_${homeState.selectedMode.name}',
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        Expanded(
                                          child: _buildModeAnimatedSwitcher(
                                            duration: modeSwitchDuration,
                                            disableAnimations:
                                                disableAnimations,
                                            child: homeState.hasCopyrightResults
                                                ? CopyrightResultsList(
                                                    key: ValueKey<String>(
                                                      'stage_copyright_${homeState.activeMode.name}_${homeState.activeQuery}_${homeState.copyrightResult!.items.length}',
                                                    ),
                                                    activeQuery:
                                                        homeState.activeQuery ??
                                                            '',
                                                    result: homeState
                                                        .copyrightResult!,
                                                    onResetSearch: () {
                                                      controller
                                                          .clearActiveSearch();
                                                      _searchController.clear();
                                                    },
                                                  )
                                                : _SearchResultsSection(
                                                    key: ValueKey<String>(
                                                      'stage_results_${homeState.activeMode.name}_${homeState.activeQuery}',
                                                    ),
                                                    activeQuery:
                                                        homeState.activeQuery ??
                                                            '',
                                                    activeMode:
                                                        homeState.activeMode,
                                                    result:
                                                        homeState.searchResult!,
                                                    isSearching:
                                                        homeState.isSearching,
                                                    currentProgress: homeState
                                                        .currentProgress,
                                                    isRestoredFromCache: homeState
                                                        .isRestoredFromCache,
                                                    onCancelSearch:
                                                        controller.cancelSearch,
                                                    onRefreshCachedSearch:
                                                        controller.retrySearch,
                                                    onResetSearch: () {
                                                      controller
                                                          .clearActiveSearch();
                                                      _searchController.clear();
                                                    },
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            : LayoutBuilder(
                                builder: (context, viewportConstraints) {
                                  final verticalPadding =
                                      isIdle ? spacing.lg : spacing.md;
                                  final minContentHeight =
                                      (viewportConstraints.maxHeight -
                                              verticalPadding * 2)
                                          .clamp(0.0, double.infinity);

                                  return SingleChildScrollView(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: spacing.lg,
                                      vertical: verticalPadding,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: minContentHeight,
                                      ),
                                      child: AnimatedAlign(
                                        duration: motionDuration,
                                        curve: Curves.easeOutCubic,
                                        alignment: isIdle
                                            ? Alignment.center
                                            : Alignment.topCenter,
                                        child: AnimatedContainer(
                                          duration: motionDuration,
                                          curve: Curves.easeOutCubic,
                                          constraints: BoxConstraints(
                                            maxWidth: isIdle && !isAdvancedMode
                                                ? 740
                                                : 880,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              AnimatedSize(
                                                duration: motionDuration,
                                                curve: Curves.easeOutCubic,
                                                child: isIdle
                                                    ? _HeroHeader(
                                                        accentSubtle:
                                                            colors.accentSubtle,
                                                        accent: colors.accent,
                                                        heroIconRadius:
                                                            radii.lg,
                                                        spacing: spacing,
                                                        l10n: l10n,
                                                      )
                                                    : const SizedBox.shrink(),
                                              ),
                                              AnimatedPadding(
                                                duration: motionDuration,
                                                curve: Curves.easeOutCubic,
                                                padding: EdgeInsets.only(
                                                  top: isIdle ? spacing.xl : 0,
                                                  bottom: (isIdle &&
                                                          !isAdvancedMode &&
                                                          !isPatentabilityMode)
                                                      ? 0
                                                      : spacing.lg,
                                                ),
                                                child: _SearchBarWithModes(
                                                  selectedMode:
                                                      homeState.selectedMode,
                                                  searchController:
                                                      _searchController,
                                                  searchFocusNode:
                                                      _searchFocusNode,
                                                  onSelectMode:
                                                      controller.selectMode,
                                                  onSubmit: _submitCurrentQuery,
                                                  centeredModes: isIdle,
                                                  hasActiveSearch:
                                                      homeState.hasActiveSearch,
                                                  onSaveSearch: () =>
                                                      _openSaveSearchDialog(
                                                    homeState,
                                                  ),
                                                ),
                                              ),
                                              AnimatedSize(
                                                duration: panelSizeDuration,
                                                curve: Curves.easeOutCubic,
                                                alignment: Alignment.topCenter,
                                                child: _buildModeAnimatedSwitcher(
                                                  duration: modeSwitchDuration,
                                                  disableAnimations:
                                                      disableAnimations,
                                                  child: isPatentabilityMode
                                                      ? const KeyedSubtree(
                                                          key: ValueKey<String>(
                                                            'mode_panel_patentability',
                                                          ),
                                                          child:
                                                              PatentabilityReportView(),
                                                        )
                                                      : isAdvancedMode
                                                          ? Padding(
                                                              key: const ValueKey<
                                                                  String>(
                                                                'mode_panel_advanced',
                                                              ),
                                                              padding:
                                                                  EdgeInsets.only(
                                                                bottom:
                                                                    spacing.md,
                                                              ),
                                                              child:
                                                                  AdvancedSearchPanel(
                                                                params: homeState
                                                                    .advancedParams,
                                                                onChanged:
                                                                    controller
                                                                        .setAdvancedParams,
                                                                onSubmit:
                                                                    _submitCurrentQuery,
                                                                onReset: controller
                                                                    .resetAdvancedParams,
                                                                isSearching:
                                                                    homeState
                                                                        .isSearching,
                                                              ),
                                                            )
                                                          : SizedBox.shrink(
                                                              key: ValueKey<
                                                                  String>(
                                                                'mode_panel_${homeState.selectedMode.name}',
                                                              ),
                                                            ),
                                                ),
                                              ),
                                              _buildModeAnimatedSwitcher(
                                                duration: modeSwitchDuration,
                                                disableAnimations:
                                                    disableAnimations,
                                                child: isPatentabilityMode
                                                    ? const SizedBox.shrink(
                                                        key: ValueKey<String>(
                                                          'stage_idle_patentability',
                                                        ),
                                                      )
                                                    : _buildStageContent(
                                                        context: context,
                                                        homeState: homeState,
                                                        controller: controller,
                                                        l10n: l10n,
                                                      ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildModeAnimatedSwitcher({
    required Duration duration,
    required bool disableAnimations,
    required Widget child,
  }) {
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        );
      },
      transitionBuilder: (child, animation) {
        if (disableAnimations) {
          return child;
        }
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
        );
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: slide,
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  Widget _buildStageContent({
    required BuildContext context,
    required HomeState homeState,
    required HomeController controller,
    required AppLocalizations l10n,
  }) {
    final spacing = context.spacing;

    void resetSearch() {
      controller.clearActiveSearch();
      _searchController.clear();
    }

    if (homeState.isSearching) {
      return SearchProgressView(
        key: ValueKey<String>('stage_searching_${homeState.activeMode.name}'),
        progress: homeState.currentProgress ??
            const SearchProgress(
              stage: SearchStage.preparing,
              progress: 0.05,
              message: '',
            ),
        onCancel: controller.cancelSearch,
      );
    }

    if (homeState.searchError != null) {
      return Column(
        key: ValueKey<String>('stage_error_${homeState.activeMode.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyState(
            icon: Icons.error_outline_rounded,
            title: l10n.searchErrorTitle,
            description: l10n.searchErrorDescription,
            actionLabel: l10n.searchRetryButton,
            actionKey: const Key('search_retry_button'),
            onAction: controller.retrySearch,
          ),
          Center(
            child: AppButton(
              key: const Key('home_reset_search_button'),
              label: l10n.homeResultsBackButton,
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.sm,
              icon: Icons.arrow_back_rounded,
              onPressed: resetSearch,
            ),
          ),
        ],
      );
    }

    if (homeState.wasCancelled) {
      return Column(
        key: ValueKey<String>('stage_cancelled_${homeState.activeMode.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyState(
            icon: Icons.cancel_outlined,
            title: l10n.searchCancelledTitle,
            description: l10n.searchCancelledDescription(
              homeState.activeQuery ?? '',
            ),
            actionLabel: l10n.searchRetryButton,
            actionKey: const Key('search_retry_button'),
            onAction: controller.retrySearch,
          ),
          Center(
            child: AppButton(
              key: const Key('home_reset_search_button'),
              label: l10n.homeResultsBackButton,
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.sm,
              icon: Icons.arrow_back_rounded,
              onPressed: resetSearch,
            ),
          ),
        ],
      );
    }

    final result = homeState.searchResult;
    if (result != null && result.items.isEmpty) {
      final showVpnBanner = result.hasErrors &&
          (ref.watch(
                settingsControllerProvider
                    .select((s) => s.valueOrNull?.shouldShowVpnBanner()),
              ) ??
              true);
      return Column(
        key: ValueKey<String>('stage_empty_${homeState.activeMode.name}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showVpnBanner) ...[
            _PartialErrorBanner(
              errors: result.providerErrors,
              onDismiss: () => ref
                  .read(settingsControllerProvider.notifier)
                  .dismissVpnBannerForToday(),
            ),
            SizedBox(height: spacing.md),
          ],
          EmptyState(
            icon: Icons.search_off_rounded,
            title: l10n.searchEmptyTitle,
            description: l10n.searchEmptyDescription(
              homeState.activeQuery ?? '',
            ),
            actionLabel: l10n.homeResultsBackButton,
            actionKey: const Key('home_reset_search_button'),
            onAction: resetSearch,
          ),
        ],
      );
    }

    return SizedBox.shrink(
      key: ValueKey<String>('stage_idle_${homeState.selectedMode.name}'),
    );
  }
}

class _HomeTopBar extends StatelessWidget {
  const _HomeTopBar({
    required this.isNarrow,
    required this.isSidebarCollapsed,
    required this.availableWidth,
    required this.onExpandSidebar,
    required this.onOpenLibrary,
    required this.onOpenGallery,
  });

  final bool isNarrow;
  final bool isSidebarCollapsed;
  final double availableWidth;
  final VoidCallback onExpandSidebar;
  final VoidCallback onOpenLibrary;
  final VoidCallback onOpenGallery;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;
    final useCompactGalleryButton = availableWidth < 760;

    return Container(
      width: double.infinity,
      height: 56,
      padding: EdgeInsets.symmetric(horizontal: spacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                if (isNarrow) ...[
                  Builder(
                    builder: (scaffoldContext) => AppTooltip(
                      message: l10n.homeHistoryMenuTooltip,
                      child: IconButton(
                        key: const Key('open_history_drawer_button'),
                        icon: Icon(
                          Icons.menu_rounded,
                          size: 20,
                          color: colors.textPrimary,
                        ),
                        tooltip: l10n.homeHistoryMenuTooltip,
                        onPressed: () =>
                            Scaffold.of(scaffoldContext).openDrawer(),
                      ),
                    ),
                  ),
                  SizedBox(width: spacing.xs),
                ] else if (isSidebarCollapsed) ...[
                  AppTooltip(
                    message: l10n.homeHistoryExpandTooltip,
                    child: IconButton(
                      key: const Key('expand_history_button'),
                      icon: Icon(
                        Icons.view_sidebar_outlined,
                        size: 20,
                        color: colors.textPrimary,
                      ),
                      tooltip: l10n.homeHistoryExpandTooltip,
                      onPressed: onExpandSidebar,
                    ),
                  ),
                  SizedBox(width: spacing.xs),
                ],
                Icon(
                  Icons.manage_search_rounded,
                  size: 20,
                  color: colors.accent,
                ),
                SizedBox(width: spacing.sm),
                Flexible(
                  child: Text(
                    l10n.appTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium,
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (useCompactGalleryButton)
                AppTooltip(
                  message: l10n.homeOpenLibraryButton,
                  child: IconButton(
                    key: const Key('open_library_button'),
                    icon: Icon(
                      Icons.collections_bookmark_outlined,
                      size: 19,
                      color: colors.textSecondary,
                    ),
                    tooltip: l10n.homeOpenLibraryButton,
                    onPressed: onOpenLibrary,
                  ),
                )
              else
                AppButton(
                  key: const Key('open_library_button'),
                  label: l10n.homeOpenLibraryButton,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.sm,
                  icon: Icons.collections_bookmark_outlined,
                  onPressed: onOpenLibrary,
                ),
              SizedBox(width: spacing.xs),
              if (useCompactGalleryButton)
                AppTooltip(
                  message: l10n.openComponentGallery,
                  child: IconButton(
                    key: const Key('open_gallery_button'),
                    icon: Icon(
                      Icons.widgets_outlined,
                      size: 19,
                      color: colors.textSecondary,
                    ),
                    tooltip: l10n.openComponentGallery,
                    onPressed: onOpenGallery,
                  ),
                )
              else
                AppButton(
                  key: const Key('open_gallery_button'),
                  label: l10n.openComponentGallery,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.sm,
                  icon: Icons.widgets_outlined,
                  onPressed: onOpenGallery,
                ),
              SizedBox(width: spacing.xs),
              const AppearanceControls(),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({
    required this.accentSubtle,
    required this.accent,
    required this.heroIconRadius,
    required this.spacing,
    required this.l10n,
  });

  final Color accentSubtle;
  final Color accent;
  final double heroIconRadius;
  final AppSpacingTokens spacing;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colors = context.colors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: accentSubtle,
            borderRadius: BorderRadius.circular(heroIconRadius),
          ),
          child: Icon(
            Icons.manage_search_rounded,
            color: accent,
            size: 26,
          ),
        ),
        SizedBox(height: spacing.md),
        Text(
          l10n.emptyStateTitle,
          style: textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        SizedBox(height: spacing.xs + 2),
        Text(
          l10n.emptyStateMessage,
          style: textTheme.bodyMedium?.copyWith(
            color: colors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _SearchResultsSection extends ConsumerWidget {
  const _SearchResultsSection({
    required this.activeQuery,
    required this.activeMode,
    required this.result,
    required this.onResetSearch,
    this.isSearching = false,
    this.currentProgress,
    this.isRestoredFromCache = false,
    this.onCancelSearch,
    this.onRefreshCachedSearch,
    super.key,
  });

  final String activeQuery;
  final SearchMode activeMode;
  final ExecutedSearchResult result;
  final VoidCallback onResetSearch;
  final bool isSearching;
  final SearchProgress? currentProgress;
  final bool isRestoredFromCache;
  final VoidCallback? onCancelSearch;
  final VoidCallback? onRefreshCachedSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final isRu = Localizations.localeOf(context).languageCode == 'ru';

    final filterState = ref.watch(
      homeControllerProvider.select((s) => s.resultsFilter),
    );
    final showVpnBanner = result.hasErrors &&
        (ref.watch(
              settingsControllerProvider
                  .select((s) => s.valueOrNull?.shouldShowVpnBanner()),
            ) ??
            true);
    final filteredItems = ref.watch(filteredResultsProvider);
    final facets = ref.watch(resultsFacetsProvider);
    final controller = ref.read(homeControllerProvider.notifier);
    final shownCount = math.min(filterState.visibleCount, filteredItems.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.homeResultsHeading,
                    style: textTheme.titleMedium,
                  ),
                  Text(
                    l10n.homeResultsSummary(
                      result.items.length,
                      activeQuery,
                      activeMode.label(l10n),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: spacing.sm),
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
        if (isSearching) ...[
          SizedBox(height: spacing.xs + 2),
          Container(
            key: const Key('search_in_progress_results_banner'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: colors.accentSubtle,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(color: colors.accent.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.accent,
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    Expanded(
                      child: Text(
                        l10n.searchIntermediateResultsBanner(
                          result.items.length,
                        ),
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (onCancelSearch != null)
                      AppButton(
                        key: const Key('search_results_cancel_button'),
                        label: l10n.searchCancelButton,
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.sm,
                        onPressed: onCancelSearch,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(radii.pill),
                  child: LinearProgressIndicator(
                    value: currentProgress?.progress,
                    minHeight: 3,
                    backgroundColor: colors.surface,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
          ),
        ] else if (isRestoredFromCache) ...[
          SizedBox(height: spacing.xs + 2),
          Container(
            key: const Key('search_cached_results_banner'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.offline_pin_outlined,
                  size: 16,
                  color: colors.textSecondary,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    l10n.searchCachedResultsBanner,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                if (onRefreshCachedSearch != null)
                  AppButton(
                    key: const Key('search_refresh_cached_button'),
                    label: l10n.searchRefreshCachedButton,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    icon: Icons.refresh_rounded,
                    onPressed: onRefreshCachedSearch,
                  ),
              ],
            ),
          ),
        ],
        if (result.preparedQuery.predictedIpcs.isNotEmpty) ...[
          SizedBox(height: spacing.xs + 2),
          Wrap(
            spacing: spacing.xs + 2,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.searchPredictedIpcLabel,
                style: textTheme.labelSmall?.copyWith(
                  color: colors.textMuted,
                ),
              ),
              for (final prediction in result.preparedQuery.predictedIpcs)
                AppTooltip(
                  message: isRu ? prediction.titleRu : prediction.titleEn,
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(color: colors.border),
                    ),
                    child: Text(
                      prediction.code,
                      style: AppTypography.mono(colors, fontSize: 11).copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
        if ((result.isPartial || result.hasErrors) && showVpnBanner) ...[
          SizedBox(height: spacing.xs + 2),
          _PartialErrorBanner(
            errors: result.providerErrors,
            onDismiss: () => ref
                .read(settingsControllerProvider.notifier)
                .dismissVpnBannerForToday(),
          ),
        ],
        SizedBox(height: spacing.xs + 2),
        ResultsToolbar(
          shownCount: shownCount,
          filteredCount: filteredItems.length,
          totalCount: result.items.length,
          filterState: filterState,
          facets: facets,
          onSortFieldChanged: controller.setSortField,
          onToggleSortDirection: controller.toggleSortDirection,
          onToggleCountry: controller.toggleCountryFilter,
          onToggleStatus: controller.toggleStatusFilter,
          onYearFromChanged: controller.setYearFrom,
          onYearToChanged: controller.setYearTo,
          onIpcPrefixChanged: controller.setIpcPrefix,
          onResetFilters: controller.resetResultsFilters,
        ),
        SizedBox(height: spacing.xs + 2),
        Expanded(
          child: PatentResultsList(
            items: filteredItems,
            visibleCount: filterState.visibleCount,
            totalUnfilteredCount: result.items.length,
            hasActiveFilters: filterState.hasActiveFilters,
            onLoadMore: controller.loadMoreResults,
            onResetFilters: controller.resetResultsFilters,
            onPatentTap: (patent) {
              final highlightTerms = _collectHighlightTerms(
                result.preparedQuery,
              );
              context.push(
                buildPatentDetailLocation(patent.number, fallbackId: patent.id),
                extra: PatentDetailRouteArgs(
                  patent: patent,
                  highlightTerms: highlightTerms,
                ),
              );
            },
          ),
        ),
      ],
    );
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

    for (final token in prepared.normalized.tokens) {
      addTerm(token);
    }
    for (final term in prepared.translatedTerms) {
      addTerm(term);
    }
    for (final syn in prepared.expandedSynonyms) {
      addTerm(syn);
    }
    if (prepared.extractedPatentNumber != null) {
      addTerm(prepared.extractedPatentNumber!);
    }

    return List<String>.unmodifiable(terms);
  }
}

class _PartialErrorBanner extends StatelessWidget {
  const _PartialErrorBanner({
    required this.errors,
    required this.onDismiss,
  });

  final List<ProviderFailure> errors;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final providerList = errors.map((e) => e.providerId).join(', ');

    return Container(
      key: const Key('search_partial_warning_banner'),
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
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: colors.statusPending,
          ),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              l10n.searchPartialErrorBanner(providerList),
              style: textTheme.bodySmall?.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          AppTooltip(
            message: l10n.vpnBannerDismissTooltip,
            child: IconButton(
              key: const Key('dismiss_vpn_banner_button'),
              onPressed: onDismiss,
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
    );
  }
}

class _SearchBarWithModes extends StatelessWidget {
  const _SearchBarWithModes({
    required this.selectedMode,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSelectMode,
    required this.onSubmit,
    required this.centeredModes,
    this.compact = false,
    this.hasActiveSearch = false,
    this.onSaveSearch,
  });

  final SearchMode selectedMode;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<SearchMode> onSelectMode;
  final VoidCallback onSubmit;
  final bool centeredModes;
  final bool compact;
  final bool hasActiveSearch;
  final VoidCallback? onSaveSearch;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final hintText = switch (selectedMode) {
      SearchMode.byNumber => l10n.homeSearchHintByNumber,
      SearchMode.copyright => l10n.homeSearchHintCopyright,
      SearchMode.standard ||
      SearchMode.advanced ||
      SearchMode.patentability =>
        l10n.homeSearchHint,
    };

    return Column(
      crossAxisAlignment:
          centeredModes ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
      children: [
        AppSearchField(
          key: const Key('home_search_field'),
          controller: searchController,
          focusNode: searchFocusNode,
          hintText: hintText,
          compact: compact,
          clearTooltip: l10n.homeSearchClearTooltip,
          onSubmitted: (_) => onSubmit(),
          trailing: AppButton(
            key: const Key('home_search_submit_button'),
            label: l10n.homeSearchSubmitLabel,
            size: AppButtonSize.sm,
            onPressed: onSubmit,
          ),
        ),
        SizedBox(height: compact ? spacing.xs + 2 : spacing.md),
        Wrap(
          alignment:
              centeredModes ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: compact ? spacing.xs + 2 : spacing.sm,
          runSpacing: compact ? spacing.xs : spacing.sm,
          children: [
            for (final mode in SearchMode.values)
              ModeChip(
                key: Key('search_mode_chip_${mode.name}'),
                label: mode.label(l10n),
                icon: mode.icon,
                selected: selectedMode == mode,
                enabled: mode.isEnabled,
                dense: compact,
                soonLabel: mode.isEnabled ? null : l10n.modeSoonLabel,
                tooltip: mode.isEnabled ? null : l10n.searchModeSoonTooltip,
                onSelected: mode.isEnabled ? (_) => onSelectMode(mode) : null,
              ),
            if (hasActiveSearch && onSaveSearch != null)
              AppButton(
                key: const Key('save_search_button'),
                label: l10n.homeSaveSearchButton,
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                icon: Icons.bookmark_add_outlined,
                onPressed: onSaveSearch,
              ),
          ],
        ),
      ],
    );
  }
}

class _SaveSearchDialog extends StatefulWidget {
  const _SaveSearchDialog({required this.initialName});

  final String initialName;

  @override
  State<_SaveSearchDialog> createState() => _SaveSearchDialogState();
}

class _SaveSearchDialogState extends State<_SaveSearchDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AppDialog(
      title: l10n.saveSearchDialogTitle,
      content: TextField(
        key: const Key('save_search_name_input'),
        controller: _nameController,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.saveSearchNameLabel,
          hintText: l10n.saveSearchNameHint,
          border: const OutlineInputBorder(),
        ),
      ),
      secondaryActionKey: const Key('save_search_cancel_button'),
      secondaryActionLabel: l10n.saveSearchCancelButton,
      onSecondaryAction: () => Navigator.of(context).pop(),
      primaryActionKey: const Key('save_search_confirm_button'),
      primaryActionLabel: l10n.saveSearchConfirmButton,
      onPrimaryAction: () {
        final value = _nameController.text.trim();
        if (value.isEmpty) return;
        Navigator.of(context).pop(value);
      },
    );
  }
}
