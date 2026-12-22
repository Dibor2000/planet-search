import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/database_provider.dart';
import '../../app/router.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../home/home_controller.dart';
import '../home/search_mode.dart';
import '../patent_detail/patent_detail_controller.dart';
import 'library_controller.dart';

/// Personal Library workspace with Favorites, Collections, and Saved Searches tabs.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _openCreateCollectionDialog() async {
    final result = await showDialog<_CreateCollectionFormResult>(
      context: context,
      builder: (_) => const _CreateCollectionDialog(),
    );
    if (result == null || !mounted) return;
    await ref.read(libraryControllerProvider.notifier).createCollection(
          name: result.name,
          description: result.description,
          colorHex: result.colorHex,
        );
  }

  Future<void> _openFavoritePatent(FavoriteItem item) async {
    final saved = await ref.read(localSearchSnapshotStoreProvider).loadFavoritePatent(
          patentId: item.patentId,
          patentNumber: item.patentNumber,
        );
    final patent = saved ??
        Patent(
          id: item.patentId,
          source: '',
          number: item.patentNumber,
          country: '',
          title: item.title,
          language: 'unknown',
        );
    if (!mounted) return;
    unawaited(
      context.push(
        buildPatentDetailLocation(
          patent.number,
          fallbackId: patent.id,
        ),
        extra: PatentDetailRouteArgs(patent: patent),
      ),
    );
  }

  void _runSavedSearch(SavedSearch savedSearch) {
    unawaited(
      ref
          .read(libraryControllerProvider.notifier)
          .markSavedSearchRun(savedSearch.id),
    );
    unawaited(
      ref.read(homeControllerProvider.notifier).runSavedSearch(savedSearch),
    );
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;
    final libraryState = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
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
              child: Row(
                children: [
                  AppButton(
                    key: const Key('library_back_button'),
                    label: l10n.libraryBackToHome,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    icon: Icons.arrow_back_rounded,
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/');
                      }
                    },
                  ),
                  SizedBox(width: spacing.sm),
                  Icon(
                    Icons.collections_bookmark_outlined,
                    size: 19,
                    color: colors.accent,
                  ),
                  SizedBox(width: spacing.sm),
                  Expanded(
                    child: Text(
                      l10n.libraryTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: colors.surface,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: colors.accent,
                  unselectedLabelColor: colors.textSecondary,
                  indicatorColor: colors.accent,
                  tabs: [
                    Tab(
                      key: const Key('library_tab_favorites'),
                      icon: const Icon(Icons.bookmark_outline_rounded, size: 18),
                      text: l10n.libraryTabFavorites,
                    ),
                    Tab(
                      key: const Key('library_tab_collections'),
                      icon: const Icon(Icons.folder_outlined, size: 18),
                      text: l10n.libraryTabCollections,
                    ),
                    Tab(
                      key: const Key('library_tab_saved_searches'),
                      icon: const Icon(Icons.saved_search_rounded, size: 18),
                      text: l10n.libraryTabSavedSearches,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _FavoritesTab(
                    libraryState: libraryState,
                    onFilterChanged: controller.setCollectionFilter,
                    onMoveToCollection: controller.moveFavoriteToCollection,
                    onOpenPatent: _openFavoritePatent,
                    onRemoveFavorite: controller.removeFavorite,
                  ),
                  _CollectionsTab(
                    libraryState: libraryState,
                    onCreateCollection: _openCreateCollectionDialog,
                    onDeleteCollection: controller.deleteCollection,
                  ),
                  _SavedSearchesTab(
                    libraryState: libraryState,
                    onRunSavedSearch: _runSavedSearch,
                    onDeleteSavedSearch: controller.deleteSavedSearch,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({
    required this.libraryState,
    required this.onFilterChanged,
    required this.onMoveToCollection,
    required this.onOpenPatent,
    required this.onRemoveFavorite,
  });

  final LibraryState libraryState;
  final ValueChanged<String?> onFilterChanged;
  final Future<void> Function(String favoriteId, String? collectionId)
      onMoveToCollection;
  final ValueChanged<FavoriteItem> onOpenPatent;
  final Future<void> Function(String favoriteId) onRemoveFavorite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return libraryState.favorites.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          error.toString(),
          style: textTheme.bodyMedium?.copyWith(color: colors.statusRevoked),
        ),
      ),
      data: (allFavorites) {
        final collections =
            libraryState.collections.valueOrNull ?? const <PatentCollection>[];
        final collectionMap = <String, PatentCollection>{
          for (final col in collections) col.id: col,
        };
        final filtered = libraryState.filteredFavorites;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ModeChip(
                        key: const Key('library_filter_all'),
                        label: l10n.libraryFilterAllCollections,
                        selected: libraryState.selectedCollectionId == null,
                        onSelected: (_) => onFilterChanged(null),
                      ),
                      ModeChip(
                        key: const Key('library_filter_unassigned'),
                        label: l10n.libraryFilterUnassigned,
                        selected: libraryState.selectedCollectionId ==
                            LibraryState.unassignedCollectionFilter,
                        onSelected: (_) => onFilterChanged(
                          LibraryState.unassignedCollectionFilter,
                        ),
                      ),
                      for (final col in collections)
                        ModeChip(
                          key: Key('library_filter_collection_${col.id}'),
                          label: col.name,
                          selected: libraryState.selectedCollectionId == col.id,
                          onSelected: (_) => onFilterChanged(col.id),
                        ),
                    ],
                  ),
                  SizedBox(height: spacing.md),
                  Expanded(
                    child: allFavorites.isEmpty
                        ? EmptyState(
                            icon: Icons.bookmark_border_rounded,
                            title: l10n.libraryFavoritesEmptyTitle,
                            description: l10n.libraryFavoritesEmptyDescription,
                          )
                        : filtered.isEmpty
                            ? EmptyState(
                                icon: Icons.filter_list_off_rounded,
                                title: l10n.libraryFavoritesFilteredEmptyTitle,
                                description: l10n
                                    .libraryFavoritesFilteredEmptyDescription,
                              )
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    SizedBox(height: spacing.sm),
                                itemBuilder: (context, index) {
                                  final fav = filtered[index];
                                  final assignedCollection =
                                      fav.collectionId != null
                                          ? collectionMap[fav.collectionId!]
                                          : null;
                                  final dropdownValue =
                                      assignedCollection?.id;
                                  final colColor = parseCollectionColor(
                                        assignedCollection?.colorHex,
                                      ) ??
                                      colors.accent;

                                  return Container(
                                    key: Key('favorite_item_${fav.id}'),
                                    padding: EdgeInsets.all(spacing.md),
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      borderRadius:
                                          BorderRadius.circular(radii.md),
                                      border: Border.all(color: colors.border),
                                    ),
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: spacing.md,
                                      runSpacing: spacing.sm,
                                      children: [
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 480,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Wrap(
                                                spacing: spacing.sm,
                                                runSpacing: spacing.xs,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Container(
                                                    padding:
                                                        EdgeInsets.symmetric(
                                                      horizontal: spacing.sm,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: colors
                                                          .surfaceElevated,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        radii.sm,
                                                      ),
                                                      border: Border.all(
                                                        color: colors.border,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      fav.patentNumber,
                                                      style: AppTypography.mono(
                                                        colors,
                                                        fontSize: 12,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                  if (assignedCollection !=
                                                      null)
                                                    Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Container(
                                                          width: 8,
                                                          height: 8,
                                                          decoration:
                                                              BoxDecoration(
                                                            color: colColor,
                                                            shape:
                                                                BoxShape.circle,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          assignedCollection
                                                              .name,
                                                          style: textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                            color: colors
                                                                .textSecondary,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                              SizedBox(height: spacing.xs),
                                              Text(
                                                fav.title,
                                                style: textTheme.titleSmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                        Wrap(
                                          spacing: spacing.sm,
                                          runSpacing: spacing.xs,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            DropdownButton<String?>(
                                              key: Key(
                                                'favorite_collection_dropdown_${fav.id}',
                                              ),
                                              value: dropdownValue,
                                              hint: Text(
                                                l10n
                                                    .libraryMoveToCollectionLabel,
                                                style: textTheme.bodySmall,
                                              ),
                                              items: [
                                                DropdownMenuItem<String?>(
                                                  value: null,
                                                  child: Text(
                                                    l10n
                                                        .libraryFilterUnassigned,
                                                  ),
                                                ),
                                                for (final col in collections)
                                                  DropdownMenuItem<String?>(
                                                    value: col.id,
                                                    child: Text(col.name),
                                                  ),
                                              ],
                                              onChanged: (nextColId) =>
                                                  onMoveToCollection(
                                                fav.id,
                                                nextColId,
                                              ),
                                            ),
                                            AppButton(
                                              key: Key(
                                                'favorite_open_${fav.id}',
                                              ),
                                              label:
                                                  l10n.libraryOpenPatentButton,
                                              variant:
                                                  AppButtonVariant.secondary,
                                              size: AppButtonSize.sm,
                                              icon: Icons.open_in_new_rounded,
                                              onPressed: () =>
                                                  onOpenPatent(fav),
                                            ),
                                            AppTooltip(
                                              message: l10n
                                                  .libraryRemoveFavoriteTooltip,
                                              child: IconButton(
                                                key: Key(
                                                  'favorite_remove_${fav.id}',
                                                ),
                                                icon: Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 19,
                                                  color: colors.statusRevoked,
                                                ),
                                                tooltip: l10n
                                                    .libraryRemoveFavoriteTooltip,
                                                onPressed: () =>
                                                    onRemoveFavorite(fav.id),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab({
    required this.libraryState,
    required this.onCreateCollection,
    required this.onDeleteCollection,
  });

  final LibraryState libraryState;
  final VoidCallback onCreateCollection;
  final Future<void> Function(String id) onDeleteCollection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return libraryState.collections.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          error.toString(),
          style: textTheme.bodyMedium?.copyWith(color: colors.statusRevoked),
        ),
      ),
      data: (collections) {
        final favorites =
            libraryState.favorites.valueOrNull ?? const <FavoriteItem>[];
        final counts = <String, int>{};
        for (final fav in favorites) {
          final colId = fav.collectionId;
          if (colId != null) {
            counts[colId] = (counts[colId] ?? 0) + 1;
          }
        }

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppButton(
                      key: const Key('create_collection_button'),
                      label: l10n.libraryCreateCollectionButton,
                      icon: Icons.create_new_folder_outlined,
                      size: AppButtonSize.sm,
                      onPressed: onCreateCollection,
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  Expanded(
                    child: collections.isEmpty
                        ? EmptyState(
                            icon: Icons.folder_open_rounded,
                            title: l10n.libraryCollectionsEmptyTitle,
                            description:
                                l10n.libraryCollectionsEmptyDescription,
                          )
                        : ListView.separated(
                            itemCount: collections.length,
                            separatorBuilder: (_, __) =>
                                SizedBox(height: spacing.sm),
                            itemBuilder: (context, index) {
                              final col = collections[index];
                              final indicatorColor =
                                  parseCollectionColor(col.colorHex) ??
                                      colors.accent;
                              final itemCount = counts[col.id] ?? 0;

                              return Container(
                                key: Key('collection_item_${col.id}'),
                                padding: EdgeInsets.all(spacing.md),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(radii.md),
                                  border: Border.all(color: colors.border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      key: Key('collection_color_${col.id}'),
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: indicatorColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    SizedBox(width: spacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            col.name,
                                            style: textTheme.titleSmall,
                                          ),
                                          if (col.description != null &&
                                              col.description!
                                                  .trim()
                                                  .isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              col.description!,
                                              style: textTheme.bodySmall
                                                  ?.copyWith(
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    SizedBox(width: spacing.md),
                                    Text(
                                      l10n.libraryCollectionItemCount(itemCount),
                                      style: textTheme.labelMedium?.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                    SizedBox(width: spacing.sm),
                                    AppTooltip(
                                      message:
                                          l10n.libraryCollectionDeleteTooltip,
                                      child: IconButton(
                                        key: Key('collection_delete_${col.id}'),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                          color: colors.statusRevoked,
                                        ),
                                        tooltip:
                                            l10n.libraryCollectionDeleteTooltip,
                                        onPressed: () =>
                                            onDeleteCollection(col.id),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SavedSearchesTab extends StatelessWidget {
  const _SavedSearchesTab({
    required this.libraryState,
    required this.onRunSavedSearch,
    required this.onDeleteSavedSearch,
  });

  final LibraryState libraryState;
  final ValueChanged<SavedSearch> onRunSavedSearch;
  final Future<void> Function(String id) onDeleteSavedSearch;

  static String _formatDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return libraryState.savedSearches.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          error.toString(),
          style: textTheme.bodyMedium?.copyWith(color: colors.statusRevoked),
        ),
      ),
      data: (searches) {
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: searches.isEmpty
                  ? EmptyState(
                      icon: Icons.saved_search_rounded,
                      title: l10n.librarySavedSearchesEmptyTitle,
                      description: l10n.librarySavedSearchesEmptyDescription,
                    )
                  : ListView.separated(
                      itemCount: searches.length,
                      separatorBuilder: (_, __) => SizedBox(height: spacing.sm),
                      itemBuilder: (context, index) {
                        final item = searches[index];
                        final mode = SearchMode.fromStorageKey(item.mode);

                        return Container(
                          key: Key('saved_search_item_${item.id}'),
                          padding: EdgeInsets.all(spacing.md),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(radii.md),
                            border: Border.all(color: colors.border),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: spacing.md,
                            runSpacing: spacing.sm,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 540),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.name,
                                      style: textTheme.titleSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.query,
                                      style: AppTypography.mono(
                                        colors,
                                        fontSize: 12,
                                      ).copyWith(color: colors.textSecondary),
                                    ),
                                    SizedBox(height: spacing.xs),
                                    Wrap(
                                      spacing: spacing.sm,
                                      runSpacing: spacing.xs,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: spacing.sm,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(
                                              radii.pill,
                                            ),
                                            border: Border.all(
                                              color: colors.border,
                                            ),
                                          ),
                                          child: Text(
                                            mode.label(l10n),
                                            style: textTheme.labelSmall,
                                          ),
                                        ),
                                        if (item.lastRunAt != null)
                                          Text(
                                            l10n.librarySavedSearchLastRun(
                                              _formatDate(item.lastRunAt!),
                                            ),
                                            style: textTheme.bodySmall?.copyWith(
                                              color: colors.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AppButton(
                                    key: Key('saved_search_run_${item.id}'),
                                    label: l10n.librarySavedSearchRunButton,
                                    size: AppButtonSize.sm,
                                    icon: Icons.play_arrow_rounded,
                                    onPressed: () => onRunSavedSearch(item),
                                  ),
                                  SizedBox(width: spacing.xs),
                                  AppTooltip(
                                    message:
                                        l10n.librarySavedSearchDeleteTooltip,
                                    child: IconButton(
                                      key: Key(
                                        'saved_search_delete_${item.id}',
                                      ),
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 19,
                                        color: colors.statusRevoked,
                                      ),
                                      tooltip:
                                          l10n.librarySavedSearchDeleteTooltip,
                                      onPressed: () =>
                                          onDeleteSavedSearch(item.id),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _CreateCollectionFormResult {
  const _CreateCollectionFormResult({
    required this.name,
    this.description,
    this.colorHex,
  });

  final String name;
  final String? description;
  final String? colorHex;
}

class _CreateCollectionDialog extends StatefulWidget {
  const _CreateCollectionDialog();

  @override
  State<_CreateCollectionDialog> createState() =>
      _CreateCollectionDialogState();
}

class _CreateCollectionDialogState extends State<_CreateCollectionDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  String _selectedColor = kCollectionColorPalette.first;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return AppDialog(
      title: l10n.libraryCreateCollectionDialogTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('collection_name_input'),
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.libraryCollectionNameLabel,
              hintText: l10n.libraryCollectionNameHint,
              border: const OutlineInputBorder(),
            ),
          ),
          SizedBox(height: spacing.md),
          TextField(
            key: const Key('collection_description_input'),
            controller: _descriptionController,
            decoration: InputDecoration(
              labelText: l10n.libraryCollectionDescriptionLabel,
              hintText: l10n.libraryCollectionDescriptionHint,
              border: const OutlineInputBorder(),
            ),
          ),
          SizedBox(height: spacing.md),
          Text(
            l10n.libraryCollectionColorLabel,
            style: textTheme.labelMedium?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.xs),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            children: [
              for (final hex in kCollectionColorPalette)
                InkWell(
                  key: Key('collection_color_option_$hex'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _selectedColor = hex),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: parseCollectionColor(hex) ?? colors.accent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _selectedColor == hex
                            ? colors.textPrimary
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      secondaryActionKey: const Key('collection_create_cancel_button'),
      secondaryActionLabel: l10n.saveSearchCancelButton,
      onSecondaryAction: () => Navigator.of(context).pop(),
      primaryActionKey: const Key('collection_create_confirm_button'),
      primaryActionLabel: l10n.libraryCollectionCreateConfirm,
      onPrimaryAction: () {
        final name = _nameController.text.trim();
        if (name.isEmpty) return;
        Navigator.of(context).pop(
          _CreateCollectionFormResult(
            name: name,
            description: _descriptionController.text.trim(),
            colorHex: _selectedColor,
          ),
        );
      },
    );
  }
}
