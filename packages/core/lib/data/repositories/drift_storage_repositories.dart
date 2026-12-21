import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/interfaces/storage_repositories.dart';
import '../../domain/models/favorite_item.dart';
import '../../domain/models/patent_cache_entry.dart';
import '../../domain/models/patent_collection.dart';
import '../../domain/models/patent_note.dart';
import '../../domain/models/saved_search.dart';
import '../../domain/models/search_history_item.dart';
import '../../domain/models/translation_cache_entry.dart';
import '../db/app_database.dart';

const Uuid _uuid = Uuid();

/// Drift-backed implementation of [SearchHistoryRepository].
class DriftSearchHistoryRepository implements SearchHistoryRepository {
  const DriftSearchHistoryRepository(this._db);

  final AppDatabase _db;

  @override
  Future<SearchHistoryItem> addEntry({
    required String query,
    required String mode,
    String? filtersJson,
    int resultCount = 0,
    bool pinned = false,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final normalizedQuery = query.trim().toLowerCase();

    return _db.transaction(() async {
      final activeRows = await (_db.select(_db.searchHistoryEntries)
            ..where((t) => t.deleted.equals(false)))
          .get();
      final duplicates = activeRows
          .where((row) => row.query.trim().toLowerCase() == normalizedQuery)
          .toList(growable: false);
      final effectivePinned = pinned || duplicates.any((row) => row.pinned);

      if (duplicates.isNotEmpty) {
        final dupIds = duplicates.map((row) => row.id).toList(growable: false);
        await (_db.update(_db.searchHistoryEntries)
              ..where((t) => t.id.isIn(dupIds)))
            .write(
          SearchHistoryEntriesCompanion(
            deleted: const Value<bool>(true),
            updatedAt: Value<DateTime>(now),
            deviceId: Value<String>(deviceId),
          ),
        );
      }

      await _db.into(_db.searchHistoryEntries).insert(
            SearchHistoryEntriesCompanion.insert(
              id: id,
              query: query,
              mode: mode,
              filtersJson: Value<String?>(filtersJson),
              resultCount: Value<int>(resultCount),
              pinned: Value<bool>(effectivePinned),
              createdAt: now,
              updatedAt: now,
              deleted: const Value<bool>(false),
              deviceId: Value<String>(deviceId),
              schemaVersion: const Value<int>(2),
            ),
          );
      final row = await (_db.select(_db.searchHistoryEntries)
            ..where((t) => t.id.equals(id)))
          .getSingle();
      return _mapRow(row);
    });
  }

  @override
  Future<List<SearchHistoryItem>> getRecent({int limit = 50}) async {
    final rows = await _recentQuery(limit: limit).get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<SearchHistoryItem>> watchRecent({int limit = 50}) {
    return _recentQuery(limit: limit)
        .watch()
        .map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<SearchHistoryItem?> getById(String id) async {
    final row = await (_db.select(_db.searchHistoryEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<void> setPinned(
    String id,
    bool pinned, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.searchHistoryEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      SearchHistoryEntriesCompanion(
        pinned: Value<bool>(pinned),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.searchHistoryEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      SearchHistoryEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> clearAll({
    bool keepPinned = true,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.searchHistoryEntries)
          ..where(
            (t) => keepPinned
                ? t.deleted.equals(false) & t.pinned.equals(false)
                : t.deleted.equals(false),
          ))
        .write(
      SearchHistoryEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  SimpleSelectStatement<$SearchHistoryEntriesTable, SearchHistoryRow>
      _recentQuery({required int limit}) {
    return _db.select(_db.searchHistoryEntries)
      ..where((t) => t.deleted.equals(false))
      ..orderBy(<OrderingTerm Function($SearchHistoryEntriesTable)>[
        (t) => OrderingTerm(expression: t.pinned, mode: OrderingMode.desc),
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
      ])
      ..limit(limit);
  }

  SearchHistoryItem _mapRow(SearchHistoryRow row) {
    return SearchHistoryItem(
      id: row.id,
      query: row.query,
      mode: row.mode,
      filtersJson: row.filtersJson,
      resultCount: row.resultCount,
      pinned: row.pinned,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [FavoritesRepository].
class DriftFavoritesRepository implements FavoritesRepository {
  const DriftFavoritesRepository(this._db);

  final AppDatabase _db;

  @override
  Future<FavoriteItem> addFavorite({
    required String patentId,
    required String patentNumber,
    required String title,
    String? collectionId,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await _db.into(_db.favoriteEntries).insert(
          FavoriteEntriesCompanion.insert(
            id: _uuid.v4(),
            patentId: patentId,
            patentNumber: patentNumber,
            title: title,
            collectionId: Value<String?>(collectionId),
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
          onConflict: DoUpdate(
            (old) => FavoriteEntriesCompanion(
              patentNumber: Value<String>(patentNumber),
              title: Value<String>(title),
              collectionId: Value<String?>(collectionId),
              updatedAt: Value<DateTime>(now),
              deleted: const Value<bool>(false),
              deviceId: Value<String>(deviceId),
            ),
            target: <Column<Object>>[_db.favoriteEntries.patentId],
          ),
        );
    final row = await (_db.select(_db.favoriteEntries)
          ..where((t) => t.patentId.equals(patentId)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<List<FavoriteItem>> getAll({String? collectionId}) async {
    final rows = await _listQuery(collectionId: collectionId).get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<FavoriteItem>> watchAll({String? collectionId}) {
    return _listQuery(collectionId: collectionId)
        .watch()
        .map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<FavoriteItem?> getByPatentId(String patentId) async {
    final row = await (_db.select(_db.favoriteEntries)
          ..where(
            (t) => t.patentId.equals(patentId) & t.deleted.equals(false),
          ))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<bool> isFavorite(String patentId) async {
    return (await getByPatentId(patentId)) != null;
  }

  @override
  Future<void> moveToCollection(
    String id,
    String? collectionId, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.favoriteEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      FavoriteEntriesCompanion(
        collectionId: Value<String?>(collectionId),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> removeById(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.favoriteEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      FavoriteEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> removeByPatentId(
    String patentId, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.favoriteEntries)
          ..where(
            (t) => t.patentId.equals(patentId) & t.deleted.equals(false),
          ))
        .write(
      FavoriteEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  SimpleSelectStatement<$FavoriteEntriesTable, FavoriteRow> _listQuery({
    String? collectionId,
  }) {
    return _db.select(_db.favoriteEntries)
      ..where((t) {
        final active = t.deleted.equals(false);
        if (collectionId == null) {
          return active;
        }
        return active & t.collectionId.equals(collectionId);
      })
      ..orderBy(<OrderingTerm Function($FavoriteEntriesTable)>[
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
      ]);
  }

  FavoriteItem _mapRow(FavoriteRow row) {
    return FavoriteItem(
      id: row.id,
      patentId: row.patentId,
      patentNumber: row.patentNumber,
      title: row.title,
      collectionId: row.collectionId,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [CollectionsRepository].
class DriftCollectionsRepository implements CollectionsRepository {
  const DriftCollectionsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<PatentCollection> create({
    required String name,
    String? description,
    String? colorHex,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _db.into(_db.collectionEntries).insert(
          CollectionEntriesCompanion.insert(
            id: id,
            name: name,
            description: Value<String?>(description),
            colorHex: Value<String?>(colorHex),
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
        );
    final row = await (_db.select(_db.collectionEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<PatentCollection?> getById(String id) async {
    final row = await (_db.select(_db.collectionEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<List<PatentCollection>> getAll() async {
    final rows = await _allQuery().get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<PatentCollection>> watchAll() {
    return _allQuery()
        .watch()
        .map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<PatentCollection> update(
    PatentCollection collection, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final affected = await (_db.update(_db.collectionEntries)
          ..where(
            (t) => t.id.equals(collection.id) & t.deleted.equals(false),
          ))
        .write(
      CollectionEntriesCompanion(
        name: Value<String>(collection.name),
        description: Value<String?>(collection.description),
        colorHex: Value<String?>(collection.colorHex),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
    if (affected == 0) {
      throw StateError('Collection ${collection.id} not found or deleted');
    }
    final row = await (_db.select(_db.collectionEntries)
          ..where((t) => t.id.equals(collection.id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.collectionEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      CollectionEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  SimpleSelectStatement<$CollectionEntriesTable, CollectionRow> _allQuery() {
    return _db.select(_db.collectionEntries)
      ..where((t) => t.deleted.equals(false))
      ..orderBy(<OrderingTerm Function($CollectionEntriesTable)>[
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.asc),
      ]);
  }

  PatentCollection _mapRow(CollectionRow row) {
    return PatentCollection(
      id: row.id,
      name: row.name,
      description: row.description,
      colorHex: row.colorHex,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [NotesRepository].
class DriftNotesRepository implements NotesRepository {
  const DriftNotesRepository(this._db);

  final AppDatabase _db;

  @override
  Future<PatentNote> addNote({
    required String patentId,
    required String content,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _db.into(_db.noteEntries).insert(
          NoteEntriesCompanion.insert(
            id: id,
            patentId: patentId,
            content: content,
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
        );
    final row = await (_db.select(_db.noteEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<PatentNote?> getById(String id) async {
    final row = await (_db.select(_db.noteEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<List<PatentNote>> getForPatent(String patentId) async {
    final rows = await _forPatentQuery(patentId).get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<PatentNote>> watchForPatent(String patentId) {
    return _forPatentQuery(patentId)
        .watch()
        .map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<PatentNote> updateContent(
    String id,
    String content, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final affected = await (_db.update(_db.noteEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      NoteEntriesCompanion(
        content: Value<String>(content),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
    if (affected == 0) {
      throw StateError('Note $id not found or deleted');
    }
    final row = await (_db.select(_db.noteEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.noteEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      NoteEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  SimpleSelectStatement<$NoteEntriesTable, NoteRow> _forPatentQuery(
    String patentId,
  ) {
    return _db.select(_db.noteEntries)
      ..where((t) => t.patentId.equals(patentId) & t.deleted.equals(false))
      ..orderBy(<OrderingTerm Function($NoteEntriesTable)>[
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
      ]);
  }

  PatentNote _mapRow(NoteRow row) {
    return PatentNote(
      id: row.id,
      patentId: row.patentId,
      content: row.content,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [SavedSearchesRepository].
class DriftSavedSearchesRepository implements SavedSearchesRepository {
  const DriftSavedSearchesRepository(this._db);

  final AppDatabase _db;

  @override
  Future<SavedSearch> create({
    required String name,
    required String query,
    required String mode,
    String? filtersJson,
    DateTime? lastRunAt,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await _db.into(_db.savedSearchEntries).insert(
          SavedSearchEntriesCompanion.insert(
            id: id,
            name: name,
            query: query,
            mode: mode,
            filtersJson: Value<String?>(filtersJson),
            lastRunAt: Value<DateTime?>(lastRunAt?.toUtc()),
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
        );
    final row = await (_db.select(_db.savedSearchEntries)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<SavedSearch?> getById(String id) async {
    final row = await (_db.select(_db.savedSearchEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<List<SavedSearch>> getAll() async {
    final rows = await _allQuery().get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<SavedSearch>> watchAll() {
    return _allQuery()
        .watch()
        .map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<SavedSearch> update(
    SavedSearch savedSearch, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final affected = await (_db.update(_db.savedSearchEntries)
          ..where(
            (t) => t.id.equals(savedSearch.id) & t.deleted.equals(false),
          ))
        .write(
      SavedSearchEntriesCompanion(
        name: Value<String>(savedSearch.name),
        query: Value<String>(savedSearch.query),
        mode: Value<String>(savedSearch.mode),
        filtersJson: Value<String?>(savedSearch.filtersJson),
        lastRunAt: Value<DateTime?>(savedSearch.lastRunAt?.toUtc()),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
    if (affected == 0) {
      throw StateError('SavedSearch ${savedSearch.id} not found or deleted');
    }
    final row = await (_db.select(_db.savedSearchEntries)
          ..where((t) => t.id.equals(savedSearch.id)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> markRun(
    String id, {
    DateTime? runAt,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    final effectiveRunAt = (runAt ?? now).toUtc();
    await (_db.update(_db.savedSearchEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      SavedSearchEntriesCompanion(
        lastRunAt: Value<DateTime?>(effectiveRunAt),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.savedSearchEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      SavedSearchEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  SimpleSelectStatement<$SavedSearchEntriesTable, SavedSearchRow> _allQuery() {
    return _db.select(_db.savedSearchEntries)
      ..where((t) => t.deleted.equals(false))
      ..orderBy(<OrderingTerm Function($SavedSearchEntriesTable)>[
        (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
      ]);
  }

  SavedSearch _mapRow(SavedSearchRow row) {
    return SavedSearch(
      id: row.id,
      name: row.name,
      query: row.query,
      mode: row.mode,
      filtersJson: row.filtersJson,
      lastRunAt: row.lastRunAt?.toUtc(),
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [TranslationCacheRepository].
class DriftTranslationCacheRepository implements TranslationCacheRepository {
  const DriftTranslationCacheRepository(this._db);

  final AppDatabase _db;

  @override
  Future<TranslationCacheEntry?> lookup({
    required String sourceHash,
    required String sourceLang,
    required String targetLang,
    required String engine,
  }) async {
    final row = await (_db.select(_db.translationCacheEntries)
          ..where(
            (t) =>
                t.sourceHash.equals(sourceHash) &
                t.sourceLang.equals(sourceLang) &
                t.targetLang.equals(targetLang) &
                t.engine.equals(engine) &
                t.deleted.equals(false),
          ))
        .getSingleOrNull();
    return row == null ? null : _mapRow(row);
  }

  @override
  Future<TranslationCacheEntry> put({
    required String sourceHash,
    required String sourceLang,
    required String targetLang,
    required String sourceText,
    required String translatedText,
    required String engine,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await _db.into(_db.translationCacheEntries).insert(
          TranslationCacheEntriesCompanion.insert(
            id: _uuid.v4(),
            sourceHash: sourceHash,
            sourceLang: sourceLang,
            targetLang: targetLang,
            sourceText: sourceText,
            translatedText: translatedText,
            engine: engine,
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
          onConflict: DoUpdate(
            (old) => TranslationCacheEntriesCompanion(
              sourceText: Value<String>(sourceText),
              translatedText: Value<String>(translatedText),
              updatedAt: Value<DateTime>(now),
              deleted: const Value<bool>(false),
              deviceId: Value<String>(deviceId),
            ),
            target: <Column<Object>>[
              _db.translationCacheEntries.sourceHash,
              _db.translationCacheEntries.sourceLang,
              _db.translationCacheEntries.targetLang,
              _db.translationCacheEntries.engine,
            ],
          ),
        );
    final row = await (_db.select(_db.translationCacheEntries)
          ..where(
            (t) =>
                t.sourceHash.equals(sourceHash) &
                t.sourceLang.equals(sourceLang) &
                t.targetLang.equals(targetLang) &
                t.engine.equals(engine),
          ))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.translationCacheEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      TranslationCacheEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> clearAll({String deviceId = 'local'}) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.translationCacheEntries)
          ..where((t) => t.deleted.equals(false)))
        .write(
      TranslationCacheEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  TranslationCacheEntry _mapRow(TranslationCacheRow row) {
    return TranslationCacheEntry(
      id: row.id,
      sourceHash: row.sourceHash,
      sourceLang: row.sourceLang,
      targetLang: row.targetLang,
      sourceText: row.sourceText,
      translatedText: row.translatedText,
      engine: row.engine,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}

/// Drift-backed implementation of [PatentCacheRepository].
class DriftPatentCacheRepository implements PatentCacheRepository {
  const DriftPatentCacheRepository(this._db);

  final AppDatabase _db;

  @override
  Future<PatentCacheEntry?> getByKey(
    String patentKey, {
    bool ignoreExpired = false,
  }) async {
    final row = await (_db.select(_db.patentCacheEntries)
          ..where(
            (t) => t.patentKey.equals(patentKey) & t.deleted.equals(false),
          ))
        .getSingleOrNull();
    if (row == null) return null;
    final entry = _mapRow(row);
    if (!ignoreExpired && entry.isExpiredAt(DateTime.now().toUtc())) {
      return null;
    }
    return entry;
  }

  @override
  Future<PatentCacheEntry> put({
    required String patentKey,
    required String patentJson,
    DateTime? expiresAt,
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await _db.into(_db.patentCacheEntries).insert(
          PatentCacheEntriesCompanion.insert(
            id: _uuid.v4(),
            patentKey: patentKey,
            patentJson: patentJson,
            expiresAt: Value<DateTime?>(expiresAt?.toUtc()),
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
          onConflict: DoUpdate(
            (old) => PatentCacheEntriesCompanion(
              patentJson: Value<String>(patentJson),
              expiresAt: Value<DateTime?>(expiresAt?.toUtc()),
              updatedAt: Value<DateTime>(now),
              deleted: const Value<bool>(false),
              deviceId: Value<String>(deviceId),
            ),
            target: <Column<Object>>[_db.patentCacheEntries.patentKey],
          ),
        );
    final row = await (_db.select(_db.patentCacheEntries)
          ..where((t) => t.patentKey.equals(patentKey)))
        .getSingle();
    return _mapRow(row);
  }

  @override
  Future<void> deleteByKey(
    String patentKey, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.patentCacheEntries)
          ..where(
            (t) => t.patentKey.equals(patentKey) & t.deleted.equals(false),
          ))
        .write(
      PatentCacheEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<void> delete(
    String id, {
    String deviceId = 'local',
  }) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.patentCacheEntries)
          ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
        .write(
      PatentCacheEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<int> purgeExpired({String deviceId = 'local'}) async {
    final now = DateTime.now().toUtc();
    return (_db.update(_db.patentCacheEntries)
          ..where(
            (t) =>
                t.deleted.equals(false) &
                t.expiresAt.isNotNull() &
                t.expiresAt.isSmallerOrEqualValue(now),
          ))
        .write(
      PatentCacheEntriesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  PatentCacheEntry _mapRow(PatentCacheRow row) {
    return PatentCacheEntry(
      id: row.id,
      patentKey: row.patentKey,
      patentJson: row.patentJson,
      expiresAt: row.expiresAt?.toUtc(),
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}
