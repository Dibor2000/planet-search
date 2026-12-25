import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException, sqlite3;

import 'secure_key_storage.dart';

/// Escapes single quotes inside a SQLite `PRAGMA key = '...'` literal.
String escapeSqlitePragmaKey(String key) => key.replaceAll("'", "''");

/// Provides the OS secure key storage used to protect the local database key.
final dbKeyStorageProvider = Provider<DbKeyStorage>((ref) {
  return createPlatformDbKeyStorage();
});

/// Opens the encrypted local SQLite3MultipleCiphers database inside the OS
/// application support directory.
///
/// Overridden in tests with an in-memory [NativeDatabase.memory()] instance.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final keyStorage = ref.watch(dbKeyStorageProvider);

  final executor = LazyDatabase(() async {
    final key = await keyStorage.getOrCreateKey();
    final escapedKey = escapeSqlitePragmaKey(key);
    final supportDir = await getApplicationSupportDirectory();
    await supportDir.create(recursive: true);
    final dbFile = File(
      p.join(supportDir.path, 'patent_search_encrypted.sqlite'),
    );

    if (await dbFile.exists() && await dbFile.length() > 0) {
      try {
        final rawCheck = sqlite3.open(dbFile.path);
        try {
          if (rawCheck.select('PRAGMA cipher_version;').isNotEmpty ||
              rawCheck.select('PRAGMA cipher;').isNotEmpty) {
            rawCheck.execute("PRAGMA key = '$escapedKey';");
            rawCheck.select('SELECT count(*) FROM sqlite_master;');
          }
        } finally {
          rawCheck.close();
        }
      } on SqliteException catch (error, stackTrace) {
        final backupPath =
            '${dbFile.path}.corrupt.${DateTime.now().millisecondsSinceEpoch}.bak';
        AppLogger('Database').warning(
          'Existing encrypted database could not be opened (${error.message}); '
          'backing up to $backupPath and creating a fresh database.',
          error,
          stackTrace,
        );
        try {
          await dbFile.rename(backupPath);
        } catch (_) {}
      }
    }

    return NativeDatabase.createInBackground(
      dbFile,
      setup: (rawDb) {
        if (rawDb.select('PRAGMA cipher_version;').isEmpty &&
            rawDb.select('PRAGMA cipher;').isEmpty) {
          throw StateError(
            'SQLite encryption support (sqlite3mc) is unavailable.',
          );
        }
        rawDb.execute("PRAGMA key = '$escapedKey';");
      },
    );
  });

  final db = AppDatabase(executor);
  ref.onDispose(db.close);
  return db;
});

/// Provides the persistence repository for application settings.
final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return DriftSettingsRepository(ref.watch(appDatabaseProvider));
});

/// Provides the local-first authentication and profile repository.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return LocalAuthRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for search history entries.
final searchHistoryRepositoryProvider =
    Provider<SearchHistoryRepository>((ref) {
  return DriftSearchHistoryRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for bookmarked patents.
final favoritesRepositoryProvider = Provider<FavoritesRepository>((ref) {
  return DriftFavoritesRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for user-defined patent collections.
final collectionsRepositoryProvider = Provider<CollectionsRepository>((ref) {
  return DriftCollectionsRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for notes attached to patents.
final notesRepositoryProvider = Provider<NotesRepository>((ref) {
  return DriftNotesRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for named saved searches.
final savedSearchesRepositoryProvider =
    Provider<SavedSearchesRepository>((ref) {
  return DriftSavedSearchesRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for cached translation results.
final translationCacheRepositoryProvider =
    Provider<TranslationCacheRepository>((ref) {
  return DriftTranslationCacheRepository(ref.watch(appDatabaseProvider));
});

/// Provides the persistence repository for locally cached patent documents.
final patentCacheRepositoryProvider = Provider<PatentCacheRepository>((ref) {
  return DriftPatentCacheRepository(ref.watch(appDatabaseProvider));
});

/// Provides the local snapshot store for offline favorite patents and recent
/// search result snapshots.
final localSearchSnapshotStoreProvider =
    Provider<LocalSearchSnapshotStore>((ref) {
  return LocalSearchSnapshotStore(
    cacheRepository: ref.watch(patentCacheRepositoryProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
  );
});
