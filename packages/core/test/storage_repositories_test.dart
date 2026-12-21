import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late DriftSearchHistoryRepository historyRepo;
  late DriftFavoritesRepository favoritesRepo;
  late DriftCollectionsRepository collectionsRepo;
  late DriftNotesRepository notesRepo;
  late DriftSavedSearchesRepository savedSearchesRepo;
  late DriftTranslationCacheRepository translationCacheRepo;
  late DriftPatentCacheRepository patentCacheRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    historyRepo = DriftSearchHistoryRepository(db);
    favoritesRepo = DriftFavoritesRepository(db);
    collectionsRepo = DriftCollectionsRepository(db);
    notesRepo = DriftNotesRepository(db);
    savedSearchesRepo = DriftSavedSearchesRepository(db);
    translationCacheRepo = DriftTranslationCacheRepository(db);
    patentCacheRepo = DriftPatentCacheRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('DriftSearchHistoryRepository', () {
    test('supports add, pinning order, soft-delete tombstones, and clearAll',
        () async {
      final first = await historyRepo.addEntry(
        query: 'solid state battery',
        mode: 'keyword',
        filtersJson: '{"country":"US"}',
        resultCount: 42,
      );
      final second = await historyRepo.addEntry(
        query: 'silicon anode',
        mode: 'semantic',
        resultCount: 15,
      );

      await historyRepo.setPinned(first.id, true, deviceId: 'dev-pin');

      final recent = await historyRepo.getRecent();
      expect(recent.length, equals(2));
      expect(recent.first.id, equals(first.id));
      expect(recent.first.pinned, isTrue);
      expect(recent.first.deviceId, equals('dev-pin'));
      expect(recent.last.id, equals(second.id));

      await historyRepo.clearAll(keepPinned: true, deviceId: 'dev-clear');
      final afterClear = await historyRepo.getRecent();
      expect(afterClear.map((e) => e.id).toList(), equals(<String>[first.id]));

      final secondRow = await (db.select(db.searchHistoryEntries)
            ..where((t) => t.id.equals(second.id)))
          .getSingle();
      expect(secondRow.deleted, isTrue);
      expect(secondRow.deviceId, equals('dev-clear'));

      await historyRepo.delete(first.id, deviceId: 'dev-del');
      expect(await historyRepo.getById(first.id), isNull);
      expect(await historyRepo.getRecent(), isEmpty);

      final firstRow = await (db.select(db.searchHistoryEntries)
            ..where((t) => t.id.equals(first.id)))
          .getSingle();
      expect(firstRow.deleted, isTrue);
      expect(firstRow.deviceId, equals('dev-del'));
    });

    test('deduplicates repeated queries case-insensitively and preserves pinned',
        () async {
      final initial = await historyRepo.addEntry(
        query: 'Solid State Battery',
        mode: 'keyword',
        resultCount: 10,
        pinned: true,
      );
      final ruInitial = await historyRepo.addEntry(
        query: 'Литий-ионный аккумулятор',
        mode: 'keyword',
        resultCount: 5,
      );

      final repeated = await historyRepo.addEntry(
        query: '  solid state battery  ',
        mode: 'semantic',
        resultCount: 25,
        pinned: false,
      );
      final ruRepeated = await historyRepo.addEntry(
        query: 'литий-ионный аккумулятор',
        mode: 'keyword',
        resultCount: 8,
      );

      expect(repeated.id, isNot(equals(initial.id)));
      expect(repeated.pinned, isTrue);
      expect(repeated.resultCount, equals(25));
      expect(ruRepeated.id, isNot(equals(ruInitial.id)));
      expect(ruRepeated.pinned, isFalse);

      final recent = await historyRepo.getRecent();
      expect(
        recent.map((e) => e.id).toList(),
        equals(<String>[repeated.id, ruRepeated.id]),
      );

      final oldRow = await (db.select(db.searchHistoryEntries)
            ..where((t) => t.id.equals(initial.id)))
          .getSingle();
      final oldRuRow = await (db.select(db.searchHistoryEntries)
            ..where((t) => t.id.equals(ruInitial.id)))
          .getSingle();
      expect(oldRow.deleted, isTrue);
      expect(oldRuRow.deleted, isTrue);
    });
  });

  group('DriftCollectionsRepository & DriftFavoritesRepository', () {
    test('supports CRUD, collection filtering, move, soft-delete, and revive',
        () async {
      final colA = await collectionsRepo.create(
        name: 'Batteries',
        description: 'Energy storage patents',
        colorHex: '#1565C0',
      );
      final colB = await collectionsRepo.create(name: 'Semiconductors');

      final updatedColA = await collectionsRepo.update(
        colA.copyWith(name: 'Solid-State Batteries', colorHex: '#0D47A1'),
        deviceId: 'dev-edit',
      );
      expect(updatedColA.name, equals('Solid-State Batteries'));
      expect(updatedColA.colorHex, equals('#0D47A1'));
      expect(updatedColA.deviceId, equals('dev-edit'));

      final fav1 = await favoritesRepo.addFavorite(
        patentId: 'pat-1',
        patentNumber: 'US1000001B2',
        title: 'Lithium Electrolyte',
        collectionId: colA.id,
      );
      final fav2 = await favoritesRepo.addFavorite(
        patentId: 'pat-2',
        patentNumber: 'EP2000002A1',
        title: 'GaN Transistor',
        collectionId: colB.id,
      );

      expect(await favoritesRepo.isFavorite('pat-1'), isTrue);
      expect(
        (await favoritesRepo.getAll(collectionId: colA.id))
            .map((e) => e.id)
            .toList(),
        equals(<String>[fav1.id]),
      );

      await favoritesRepo.moveToCollection(fav2.id, colA.id);
      expect(
        (await favoritesRepo.getAll(collectionId: colA.id)).length,
        equals(2),
      );

      await favoritesRepo.moveToCollection(fav2.id, null);
      expect(
        (await favoritesRepo.getByPatentId('pat-2'))?.collectionId,
        isNull,
      );

      await favoritesRepo.removeByPatentId('pat-1', deviceId: 'dev-rm');
      expect(await favoritesRepo.isFavorite('pat-1'), isFalse);

      final tombstone = await (db.select(db.favoriteEntries)
            ..where((t) => t.id.equals(fav1.id)))
          .getSingle();
      expect(tombstone.deleted, isTrue);
      expect(tombstone.deviceId, equals('dev-rm'));

      final revived = await favoritesRepo.addFavorite(
        patentId: 'pat-1',
        patentNumber: 'US1000001B2',
        title: 'Lithium Electrolyte Revived',
        collectionId: colB.id,
      );
      expect(revived.id, equals(fav1.id));
      expect(revived.deleted, isFalse);
      expect(revived.title, equals('Lithium Electrolyte Revived'));

      await collectionsRepo.delete(colB.id, deviceId: 'dev-col-del');
      expect(await collectionsRepo.getById(colB.id), isNull);
      final colTombstone = await (db.select(db.collectionEntries)
            ..where((t) => t.id.equals(colB.id)))
          .getSingle();
      expect(colTombstone.deleted, isTrue);
    });
  });

  group('DriftNotesRepository', () {
    test('supports add, update, getForPatent, and soft-delete tombstone',
        () async {
      final note = await notesRepo.addNote(
        patentId: 'pat-99',
        content: 'Check claim 1 scope.',
      );
      final updated = await notesRepo.updateContent(
        note.id,
        'Check claim 1 and claim 4 scope.',
        deviceId: 'dev-note',
      );
      expect(updated.content, equals('Check claim 1 and claim 4 scope.'));
      expect(updated.deviceId, equals('dev-note'));

      final list = await notesRepo.getForPatent('pat-99');
      expect(list.length, equals(1));
      expect(list.single.id, equals(note.id));

      await notesRepo.delete(note.id, deviceId: 'dev-note-del');
      expect(await notesRepo.getForPatent('pat-99'), isEmpty);

      final row = await (db.select(db.noteEntries)
            ..where((t) => t.id.equals(note.id)))
          .getSingle();
      expect(row.deleted, isTrue);
      expect(row.deviceId, equals('dev-note-del'));
    });
  });

  group('DriftSavedSearchesRepository', () {
    test('supports create, update, markRun, and soft-delete tombstone',
        () async {
      final saved = await savedSearchesRepo.create(
        name: 'EV Chargers',
        query: 'wireless charging vehicle',
        mode: 'boolean',
        filtersJson: '{"ipc":"B60L"}',
      );
      expect(saved.lastRunAt, isNull);

      final runTime = DateTime.utc(2026, 6, 1, 12, 30, 0);
      await savedSearchesRepo.markRun(saved.id, runAt: runTime);

      final afterRun = await savedSearchesRepo.getById(saved.id);
      expect(afterRun?.lastRunAt, equals(runTime));

      final edited = await savedSearchesRepo.update(
        afterRun!.copyWith(name: 'EV Fast Chargers'),
      );
      expect(edited.name, equals('EV Fast Chargers'));

      await savedSearchesRepo.delete(saved.id);
      expect(await savedSearchesRepo.getAll(), isEmpty);

      final row = await (db.select(db.savedSearchEntries)
            ..where((t) => t.id.equals(saved.id)))
          .getSingle();
      expect(row.deleted, isTrue);
    });
  });

  group('DriftTranslationCacheRepository', () {
    test('supports lookup, upsert, soft-delete, and clearAll', () async {
      final entry = await translationCacheRepo.put(
        sourceHash: 'hash-abc',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Battery cathode',
        translatedText: 'Катод батареи',
        engine: 'argos',
      );

      final hit = await translationCacheRepo.lookup(
        sourceHash: 'hash-abc',
        sourceLang: 'en',
        targetLang: 'ru',
        engine: 'argos',
      );
      expect(hit?.id, equals(entry.id));
      expect(hit?.translatedText, equals('Катод батареи'));

      final miss = await translationCacheRepo.lookup(
        sourceHash: 'hash-abc',
        sourceLang: 'en',
        targetLang: 'de',
        engine: 'argos',
      );
      expect(miss, isNull);

      final updated = await translationCacheRepo.put(
        sourceHash: 'hash-abc',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Battery cathode',
        translatedText: 'Катод аккумулятора',
        engine: 'argos',
      );
      expect(updated.id, equals(entry.id));
      expect(updated.translatedText, equals('Катод аккумулятора'));

      await translationCacheRepo.delete(entry.id);
      expect(
        await translationCacheRepo.lookup(
          sourceHash: 'hash-abc',
          sourceLang: 'en',
          targetLang: 'ru',
          engine: 'argos',
        ),
        isNull,
      );

      final row = await (db.select(db.translationCacheEntries)
            ..where((t) => t.id.equals(entry.id)))
          .getSingle();
      expect(row.deleted, isTrue);

      await translationCacheRepo.put(
        sourceHash: 'hash-xyz',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Anode',
        translatedText: 'Анод',
        engine: 'argos',
      );
      await translationCacheRepo.clearAll();
      expect(
        await translationCacheRepo.lookup(
          sourceHash: 'hash-xyz',
          sourceLang: 'en',
          targetLang: 'ru',
          engine: 'argos',
        ),
        isNull,
      );
    });
  });

  group('DriftPatentCacheRepository', () {
    test('supports put, lookup, expiry handling, purge, and soft-delete',
        () async {
      final active = await patentCacheRepo.put(
        patentKey: 'epo:EP123456A1',
        patentJson: '{"id":"EP123456A1"}',
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 2)),
      );
      final expired = await patentCacheRepo.put(
        patentKey: 'uspto:US999999B2',
        patentJson: '{"id":"US999999B2"}',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      );

      expect(
        (await patentCacheRepo.getByKey('epo:EP123456A1'))?.id,
        equals(active.id),
      );
      expect(await patentCacheRepo.getByKey('uspto:US999999B2'), isNull);
      expect(
        (await patentCacheRepo.getByKey(
          'uspto:US999999B2',
          ignoreExpired: true,
        ))
            ?.id,
        equals(expired.id),
      );

      final purgedCount = await patentCacheRepo.purgeExpired();
      expect(purgedCount, equals(1));
      expect(
        await patentCacheRepo.getByKey(
          'uspto:US999999B2',
          ignoreExpired: true,
        ),
        isNull,
      );

      final expiredRow = await (db.select(db.patentCacheEntries)
            ..where((t) => t.id.equals(expired.id)))
          .getSingle();
      expect(expiredRow.deleted, isTrue);

      await patentCacheRepo.deleteByKey('epo:EP123456A1');
      expect(await patentCacheRepo.getByKey('epo:EP123456A1'), isNull);
    });
  });

  group('Restart persistence (file-backed SQLite)', () {
    test('persists data across AppDatabase close and reopen on same file',
        () async {
      final previousWarn = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarn;
      });
      final tempDir =
          Directory.systemTemp.createTempSync('patent_search_core_persist_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final dbFile = File('${tempDir.path}${Platform.pathSeparator}test.sqlite');

      final db1 = AppDatabase(NativeDatabase(dbFile));
      final col = await DriftCollectionsRepository(db1).create(
        name: 'Quantum',
        colorHex: '#2E7D32',
      );
      final fav = await DriftFavoritesRepository(db1).addFavorite(
        patentId: 'pat-q1',
        patentNumber: 'WO202600001A1',
        title: 'Qubit Error Correction',
        collectionId: col.id,
      );
      final hist = await DriftSearchHistoryRepository(db1).addEntry(
        query: 'qubit surface code',
        mode: 'keyword',
        resultCount: 7,
        pinned: true,
      );
      final note = await DriftNotesRepository(db1).addNote(
        patentId: 'pat-q1',
        content: 'Relevant prior art.',
      );
      final saved = await DriftSavedSearchesRepository(db1).create(
        name: 'Quantum Watch',
        query: 'qubit',
        mode: 'keyword',
      );
      await DriftTranslationCacheRepository(db1).put(
        sourceHash: 'q-hash',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Qubit',
        translatedText: 'Кубит',
        engine: 'argos',
      );
      await DriftPatentCacheRepository(db1).put(
        patentKey: 'wipo:WO202600001A1',
        patentJson: '{"title":"Qubit Error Correction"}',
      );
      await db1.close();

      final db2 = AppDatabase(NativeDatabase(dbFile));
      try {
        final collections = await DriftCollectionsRepository(db2).getAll();
        expect(collections.map((c) => c.id), equals(<String>[col.id]));

        final favRead =
            await DriftFavoritesRepository(db2).getByPatentId('pat-q1');
        expect(favRead?.id, equals(fav.id));
        expect(favRead?.collectionId, equals(col.id));

        final histRead =
            await DriftSearchHistoryRepository(db2).getById(hist.id);
        expect(histRead?.pinned, isTrue);
        expect(histRead?.query, equals('qubit surface code'));

        final notesRead =
            await DriftNotesRepository(db2).getForPatent('pat-q1');
        expect(notesRead.map((n) => n.id), equals(<String>[note.id]));

        final savedRead =
            await DriftSavedSearchesRepository(db2).getById(saved.id);
        expect(savedRead?.name, equals('Quantum Watch'));

        final transRead = await DriftTranslationCacheRepository(db2).lookup(
          sourceHash: 'q-hash',
          sourceLang: 'en',
          targetLang: 'ru',
          engine: 'argos',
        );
        expect(transRead?.translatedText, equals('Кубит'));

        final cacheRead = await DriftPatentCacheRepository(db2)
            .getByKey('wipo:WO202600001A1');
        expect(cacheRead?.patentJson, equals('{"title":"Qubit Error Correction"}'));
      } finally {
        await db2.close();
      }
    });
  });
}
