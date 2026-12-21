import '../models/favorite_item.dart';
import '../models/patent_cache_entry.dart';
import '../models/patent_collection.dart';
import '../models/patent_note.dart';
import '../models/saved_search.dart';
import '../models/search_history_item.dart';
import '../models/translation_cache_entry.dart';

/// Persistence contract for user search history entries.
abstract interface class SearchHistoryRepository {
  Future<SearchHistoryItem> addEntry({
    required String query,
    required String mode,
    String? filtersJson,
    int resultCount = 0,
    bool pinned = false,
    String deviceId = 'local',
  });

  Future<List<SearchHistoryItem>> getRecent({int limit = 50});

  Stream<List<SearchHistoryItem>> watchRecent({int limit = 50});

  Future<SearchHistoryItem?> getById(String id);

  Future<void> setPinned(
    String id,
    bool pinned, {
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });

  Future<void> clearAll({
    bool keepPinned = true,
    String deviceId = 'local',
  });
}

/// Persistence contract for bookmarked patents.
abstract interface class FavoritesRepository {
  Future<FavoriteItem> addFavorite({
    required String patentId,
    required String patentNumber,
    required String title,
    String? collectionId,
    String deviceId = 'local',
  });

  Future<List<FavoriteItem>> getAll({String? collectionId});

  Stream<List<FavoriteItem>> watchAll({String? collectionId});

  Future<FavoriteItem?> getByPatentId(String patentId);

  Future<bool> isFavorite(String patentId);

  Future<void> moveToCollection(
    String id,
    String? collectionId, {
    String deviceId = 'local',
  });

  Future<void> removeById(
    String id, {
    String deviceId = 'local',
  });

  Future<void> removeByPatentId(
    String patentId, {
    String deviceId = 'local',
  });
}

/// Persistence contract for user-defined patent collections.
abstract interface class CollectionsRepository {
  Future<PatentCollection> create({
    required String name,
    String? description,
    String? colorHex,
    String deviceId = 'local',
  });

  Future<PatentCollection?> getById(String id);

  Future<List<PatentCollection>> getAll();

  Stream<List<PatentCollection>> watchAll();

  Future<PatentCollection> update(
    PatentCollection collection, {
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });
}

/// Persistence contract for user notes attached to patents.
abstract interface class NotesRepository {
  Future<PatentNote> addNote({
    required String patentId,
    required String content,
    String deviceId = 'local',
  });

  Future<PatentNote?> getById(String id);

  Future<List<PatentNote>> getForPatent(String patentId);

  Stream<List<PatentNote>> watchForPatent(String patentId);

  Future<PatentNote> updateContent(
    String id,
    String content, {
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });
}

/// Persistence contract for named, reusable saved searches.
abstract interface class SavedSearchesRepository {
  Future<SavedSearch> create({
    required String name,
    required String query,
    required String mode,
    String? filtersJson,
    DateTime? lastRunAt,
    String deviceId = 'local',
  });

  Future<SavedSearch?> getById(String id);

  Future<List<SavedSearch>> getAll();

  Stream<List<SavedSearch>> watchAll();

  Future<SavedSearch> update(
    SavedSearch savedSearch, {
    String deviceId = 'local',
  });

  Future<void> markRun(
    String id, {
    DateTime? runAt,
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });
}

/// Persistence contract for cached translation results.
abstract interface class TranslationCacheRepository {
  Future<TranslationCacheEntry?> lookup({
    required String sourceHash,
    required String sourceLang,
    required String targetLang,
    required String engine,
  });

  Future<TranslationCacheEntry> put({
    required String sourceHash,
    required String sourceLang,
    required String targetLang,
    required String sourceText,
    required String translatedText,
    required String engine,
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });

  Future<void> clearAll({
    String deviceId = 'local',
  });
}

/// Persistence contract for locally cached patent documents.
abstract interface class PatentCacheRepository {
  Future<PatentCacheEntry?> getByKey(
    String patentKey, {
    bool ignoreExpired = false,
  });

  Future<PatentCacheEntry> put({
    required String patentKey,
    required String patentJson,
    DateTime? expiresAt,
    String deviceId = 'local',
  });

  Future<void> deleteByKey(
    String patentKey, {
    String deviceId = 'local',
  });

  Future<void> delete(
    String id, {
    String deviceId = 'local',
  });

  Future<int> purgeExpired({
    String deviceId = 'local',
  });
}
