import 'dart:io';

import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:test/test.dart';

void main() {
  test('upgrades v1 database to v2 while preserving SettingsEntries', () async {
    final tempDir =
        Directory.systemTemp.createTempSync('patent_search_core_migration_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final dbFile =
        File('${tempDir.path}${Platform.pathSeparator}migration_v1.sqlite');

    // Create a genuine v1 database matching schemaVersion == 1.
    final rawDb = sqlite.sqlite3.open(dbFile.path);
    try {
      rawDb.execute('''
        CREATE TABLE settings_entries (
          id TEXT NOT NULL PRIMARY KEY,
          key TEXT NOT NULL UNIQUE,
          value TEXT NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0,
          device_id TEXT NOT NULL DEFAULT 'local',
          schema_version INTEGER NOT NULL DEFAULT 1
        );
      ''');
      rawDb.execute('''
        INSERT INTO settings_entries (id, key, value, updated_at, deleted, device_id, schema_version)
        VALUES ('s-1', 'theme_mode', 'dark', 1700000000, 0, 'local', 1),
               ('s-2', 'locale', 'ru', 1700000001, 0, 'dev-v1', 1);
      ''');
      rawDb.execute('PRAGMA user_version = 1;');
    } finally {
      rawDb.dispose();
    }

    // Reopen with Drift AppDatabase (schemaVersion == 2) to trigger onUpgrade.
    final db = AppDatabase(NativeDatabase(dbFile));
    try {
      final settingsRepo = DriftSettingsRepository(db);
      expect(await settingsRepo.getSetting('theme_mode'), equals('dark'));
      expect(await settingsRepo.getSetting('locale'), equals('ru'));
      expect(
        await settingsRepo.getAllSettings(),
        equals(<String, String>{
          'theme_mode': 'dark',
          'locale': 'ru',
        }),
      );

      final versionRow = await db.customSelect('PRAGMA user_version;').getSingle();
      expect(versionRow.data.values.first, equals(2));

      // Verify all new v2 tables were created and are writable.
      final authRepo = LocalAuthRepository(db);
      final profile = await authRepo.continueAsGuest(displayName: 'Migrated');
      expect(profile.displayName, equals('Migrated'));
      expect(profile.schemaVersion, equals(2));

      final history = await DriftSearchHistoryRepository(db).addEntry(
        query: 'graphene',
        mode: 'keyword',
      );
      expect(history.query, equals('graphene'));

      final collection =
          await DriftCollectionsRepository(db).create(name: 'Materials');
      final favorite = await DriftFavoritesRepository(db).addFavorite(
        patentId: 'pat-m1',
        patentNumber: 'US1111111B2',
        title: 'Graphene Sheet',
        collectionId: collection.id,
      );
      expect(favorite.collectionId, equals(collection.id));

      final note = await DriftNotesRepository(db).addNote(
        patentId: 'pat-m1',
        content: 'Post-migration note',
      );
      expect(note.content, equals('Post-migration note'));

      final savedSearch = await DriftSavedSearchesRepository(db).create(
        name: 'Graphene Watch',
        query: 'graphene',
        mode: 'keyword',
      );
      expect(savedSearch.name, equals('Graphene Watch'));

      final trans = await DriftTranslationCacheRepository(db).put(
        sourceHash: 'h-1',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Graphene',
        translatedText: 'Графен',
        engine: 'argos',
      );
      expect(trans.translatedText, equals('Графен'));

      final cache = await DriftPatentCacheRepository(db).put(
        patentKey: 'uspto:US1111111B2',
        patentJson: '{"number":"US1111111B2"}',
      );
      expect(cache.patentKey, equals('uspto:US1111111B2'));
    } finally {
      await db.close();
    }
  });
}
