import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/database_provider.dart';

/// Streams all active bookmarked patents from SQLite.
final libraryFavoritesStreamProvider =
    StreamProvider.autoDispose<List<FavoriteItem>>((ref) {
  return ref.watch(favoritesRepositoryProvider).watchAll();
});

/// Streams all active user-defined patent collections from SQLite.
final libraryCollectionsStreamProvider =
    StreamProvider.autoDispose<List<PatentCollection>>((ref) {
  return ref.watch(collectionsRepositoryProvider).watchAll();
});

/// Streams all active saved searches from SQLite.
final librarySavedSearchesStreamProvider =
    StreamProvider.autoDispose<List<SavedSearch>>((ref) {
  return ref.watch(savedSearchesRepositoryProvider).watchAll();
});

/// Palette of accent hex colors offered when creating a collection.
const List<String> kCollectionColorPalette = <String>[
  '#2563EB',
  '#059669',
  '#D97706',
  '#DC2626',
  '#7C3AED',
  '#0891B2',
];

/// Parses a `#RRGGBB` or `#AARRGGBB` hex string into a [Color], or `null`.
Color? parseCollectionColor(String? hex) {
  if (hex == null) return null;
  final trimmed = hex.trim().replaceFirst('#', '');
  if (trimmed.length == 6) {
    final value = int.tryParse('FF$trimmed', radix: 16);
    return value == null ? null : Color(value);
  }
  if (trimmed.length == 8) {
    final value = int.tryParse(trimmed, radix: 16);
    return value == null ? null : Color(value);
  }
  return null;
}

/// Immutable state exposed by [LibraryController].
@immutable
class LibraryState {
  const LibraryState({
    this.favorites = const AsyncLoading<List<FavoriteItem>>(),
    this.collections = const AsyncLoading<List<PatentCollection>>(),
    this.savedSearches = const AsyncLoading<List<SavedSearch>>(),
    this.selectedCollectionId,
  });

  /// Sentinel value representing favorites not assigned to any collection.
  static const String unassignedCollectionFilter = '__unassigned__';

  final AsyncValue<List<FavoriteItem>> favorites;
  final AsyncValue<List<PatentCollection>> collections;
  final AsyncValue<List<SavedSearch>> savedSearches;
  final String? selectedCollectionId;

  List<FavoriteItem> get filteredFavorites {
    final items = favorites.valueOrNull ?? const <FavoriteItem>[];
    final filter = selectedCollectionId;
    if (filter == null) {
      return items;
    }
    if (filter == unassignedCollectionFilter) {
      return items
          .where((item) => item.collectionId == null || item.collectionId!.isEmpty)
          .toList(growable: false);
    }
    return items
        .where((item) => item.collectionId == filter)
        .toList(growable: false);
  }

  LibraryState copyWith({
    AsyncValue<List<FavoriteItem>>? favorites,
    AsyncValue<List<PatentCollection>>? collections,
    AsyncValue<List<SavedSearch>>? savedSearches,
    String? selectedCollectionId,
    bool clearSelectedCollectionId = false,
  }) {
    return LibraryState(
      favorites: favorites ?? this.favorites,
      collections: collections ?? this.collections,
      savedSearches: savedSearches ?? this.savedSearches,
      selectedCollectionId: clearSelectedCollectionId
          ? null
          : (selectedCollectionId ?? this.selectedCollectionId),
    );
  }
}

/// Coordinates Library streams and SQLite CRUD actions across Favorites,
/// Collections, and Saved Searches.
class LibraryController extends AutoDisposeNotifier<LibraryState> {
  String? _selectedCollectionId;

  @override
  LibraryState build() {
    final favorites = ref.watch(libraryFavoritesStreamProvider);
    final collections = ref.watch(libraryCollectionsStreamProvider);
    final savedSearches = ref.watch(librarySavedSearchesStreamProvider);

    final activeCollectionIds = collections.valueOrNull
            ?.map((c) => c.id)
            .toSet() ??
        const <String>{};
    if (_selectedCollectionId != null &&
        _selectedCollectionId != LibraryState.unassignedCollectionFilter &&
        collections.hasValue &&
        !activeCollectionIds.contains(_selectedCollectionId)) {
      _selectedCollectionId = null;
    }

    return LibraryState(
      favorites: favorites,
      collections: collections,
      savedSearches: savedSearches,
      selectedCollectionId: _selectedCollectionId,
    );
  }

  /// Filters the Favorites tab by [collectionId] (`null` shows all favorites).
  void setCollectionFilter(String? collectionId) {
    _selectedCollectionId = collectionId;
    state = state.copyWith(
      selectedCollectionId: collectionId,
      clearSelectedCollectionId: collectionId == null,
    );
  }

  /// Creates a new [PatentCollection] in SQLite.
  Future<PatentCollection> createCollection({
    required String name,
    String? description,
    String? colorHex,
  }) {
    final trimmedName = name.trim();
    final trimmedDesc = description?.trim();
    return ref.read(collectionsRepositoryProvider).create(
          name: trimmedName,
          description:
              (trimmedDesc == null || trimmedDesc.isEmpty) ? null : trimmedDesc,
          colorHex: colorHex,
        );
  }

  /// Soft-deletes a [PatentCollection] and resets active filter if needed.
  Future<void> deleteCollection(String id) async {
    if (_selectedCollectionId == id) {
      setCollectionFilter(null);
    }
    await ref.read(collectionsRepositoryProvider).delete(id);
  }

  /// Assigns or unassigns a favorite patent to/from [collectionId].
  Future<void> moveFavoriteToCollection(
    String favoriteId,
    String? collectionId,
  ) {
    return ref
        .read(favoritesRepositoryProvider)
        .moveToCollection(favoriteId, collectionId);
  }

  /// Soft-deletes a bookmarked patent by its [favoriteId] and removes its
  /// local offline copy.
  Future<void> removeFavorite(String favoriteId) async {
    final favRepo = ref.read(favoritesRepositoryProvider);
    final current = state.favorites.valueOrNull;
    FavoriteItem? matched;
    if (current != null) {
      for (final item in current) {
        if (item.id == favoriteId) {
          matched = item;
          break;
        }
      }
    }
    await favRepo.removeById(favoriteId);
    if (matched != null) {
      await ref.read(localSearchSnapshotStoreProvider).removeFavoritePatent(
            patentId: matched.patentId,
            patentNumber: matched.patentNumber,
          );
    }
  }

  /// Persists a named [SavedSearch] in SQLite.
  Future<SavedSearch> createSavedSearch({
    required String name,
    required String query,
    required String mode,
    String? filtersJson,
  }) {
    return ref.read(savedSearchesRepositoryProvider).create(
          name: name.trim(),
          query: query.trim(),
          mode: mode,
          filtersJson: filtersJson,
        );
  }

  /// Updates `lastRunAt` timestamp on a [SavedSearch].
  Future<void> markSavedSearchRun(String id) {
    return ref.read(savedSearchesRepositoryProvider).markRun(id);
  }

  /// Soft-deletes a [SavedSearch] by [id].
  Future<void> deleteSavedSearch(String id) {
    return ref.read(savedSearchesRepositoryProvider).delete(id);
  }
}

/// Provider for [LibraryController].
final libraryControllerProvider =
    NotifierProvider.autoDispose<LibraryController, LibraryState>(
  LibraryController.new,
);
