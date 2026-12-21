import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('PatdataCrypto', () {
    test('encrypts with PATDATA1 header, random salt/nonce, and round-trips',
        () async {
      final crypto = PatdataCrypto();
      final plaintext = utf8.encode('hello patent world' * 10);

      final encrypted1 = await crypto.encrypt(
        plaintext,
        password: 'correct-horse-battery-staple',
      );
      final encrypted2 = await crypto.encrypt(
        plaintext,
        password: 'correct-horse-battery-staple',
      );

      expect(
        ascii.decode(encrypted1.sublist(0, PatdataCrypto.magicLength)),
        equals('PATDATA1'),
      );
      expect(encrypted1.length, greaterThanOrEqualTo(PatdataCrypto.minPayloadLength));
      expect(encrypted1, isNot(equals(encrypted2)));

      final decrypted = await crypto.decrypt(
        encrypted1,
        password: 'correct-horse-battery-staple',
      );
      expect(decrypted, equals(Uint8List.fromList(plaintext)));
    });

    test('wrong password throws PatdataInvalidPasswordException', () async {
      final crypto = PatdataCrypto();
      final encrypted = await crypto.encrypt(
        utf8.encode('secret payload'),
        password: 'right-password',
      );

      await expectLater(
        () => crypto.decrypt(encrypted, password: 'wrong-password'),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );
      await expectLater(
        () => crypto.decrypt(encrypted, password: ''),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );
    });

    test('tampered ciphertext/MAC/salt/header throws auth or corruption error',
        () async {
      final crypto = PatdataCrypto();
      final encrypted = await crypto.encrypt(
        utf8.encode('authenticated payload'),
        password: 'strong-password',
      );

      // Tamper ciphertext byte.
      final tamperedCipher = Uint8List.fromList(encrypted);
      tamperedCipher[PatdataCrypto.magicLength +
          PatdataCrypto.saltLength +
          PatdataCrypto.nonceLength] ^= 0xFF;
      await expectLater(
        () => crypto.decrypt(tamperedCipher, password: 'strong-password'),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      // Tamper MAC byte.
      final tamperedMac = Uint8List.fromList(encrypted);
      tamperedMac[tamperedMac.length - 1] ^= 0x01;
      await expectLater(
        () => crypto.decrypt(tamperedMac, password: 'strong-password'),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      // Tamper salt byte (authenticated via AAD and key derivation).
      final tamperedSalt = Uint8List.fromList(encrypted);
      tamperedSalt[PatdataCrypto.magicLength] ^= 0x01;
      await expectLater(
        () => crypto.decrypt(tamperedSalt, password: 'strong-password'),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      // Tamper nonce byte.
      final tamperedNonce = Uint8List.fromList(encrypted);
      tamperedNonce[PatdataCrypto.magicLength + PatdataCrypto.saltLength] ^=
          0x01;
      await expectLater(
        () => crypto.decrypt(tamperedNonce, password: 'strong-password'),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      // Tamper magic version byte -> unsupported version.
      final unsupportedMagic = Uint8List.fromList(encrypted);
      unsupportedMagic[7] = '2'.codeUnitAt(0);
      await expectLater(
        () => crypto.decrypt(unsupportedMagic, password: 'strong-password'),
        throwsA(isA<PatdataUnsupportedVersionException>()),
      );

      // Tamper magic prefix -> corrupted header.
      final badMagic = Uint8List.fromList(encrypted);
      badMagic[0] = 'X'.codeUnitAt(0);
      await expectLater(
        () => crypto.decrypt(badMagic, password: 'strong-password'),
        throwsA(isA<PatdataCorruptedException>()),
      );

      // Truncated payload -> corrupted.
      await expectLater(
        () => crypto.decrypt(
          encrypted.sublist(0, PatdataCrypto.minPayloadLength - 1),
          password: 'strong-password',
        ),
        throwsA(isA<PatdataCorruptedException>()),
      );
    });
  });

  group('PatdataService', () {
    late AppDatabase dbA;
    late AppDatabase dbB;
    late PatdataService serviceA;
    late PatdataService serviceB;

    setUp(() {
      dbA = AppDatabase(NativeDatabase.memory());
      dbB = AppDatabase(NativeDatabase.memory());
      serviceA = PatdataService(dbA);
      serviceB = PatdataService(dbB);
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
    });

    test('full round-trip export from DB A into fresh DB B', () async {
      final collectionsA = DriftCollectionsRepository(dbA);
      final favoritesA = DriftFavoritesRepository(dbA);
      final notesA = DriftNotesRepository(dbA);
      final historyA = DriftSearchHistoryRepository(dbA);
      final savedA = DriftSavedSearchesRepository(dbA);
      final settingsA = DriftSettingsRepository(dbA);
      final translationA = DriftTranslationCacheRepository(dbA);

      final collection = await collectionsA.create(
        name: 'Solid-State Batteries',
        description: 'Electrolyte patents',
        colorHex: '#1565C0',
        deviceId: 'device-a',
      );
      final favorite = await favoritesA.addFavorite(
        patentId: 'US1000001B2',
        patentNumber: 'US1000001B2',
        title: 'Solid ceramic electrolyte',
        collectionId: collection.id,
        deviceId: 'device-a',
      );
      final note = await notesA.addNote(
        patentId: 'US1000001B2',
        content: 'Independent claim 1 covers garnet structure.',
        deviceId: 'device-a',
      );
      final history = await historyA.addEntry(
        query: 'garnet solid electrolyte',
        mode: 'keyword',
        filtersJson: '{"jurisdiction":"US"}',
        resultCount: 18,
        pinned: true,
        deviceId: 'device-a',
      );
      final saved = await savedA.create(
        name: 'LLZO Monitor',
        query: 'Li7La3Zr2O12',
        mode: 'boolean',
        filtersJson: '{"ipc":"H01M"}',
        lastRunAt: DateTime.utc(2026, 5, 10, 9, 30, 0),
        deviceId: 'device-a',
      );
      await settingsA.setSetting('theme_mode', 'dark', deviceId: 'device-a');
      await settingsA.setSetting('locale', 'ru', deviceId: 'device-a');
      final cachedTranslation = await translationA.put(
        sourceHash: 'abc123',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Solid ceramic electrolyte',
        translatedText: 'Твёрдый керамический электролит',
        engine: 'opus-mt',
        deviceId: 'device-a',
      );

      final archiveBytes = await serviceA.exportArchive(
        password: 'export-password-123',
      );

      final summary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'export-password-123',
      );

      expect(summary.schemaVersion, equals(dbA.schemaVersion));
      expect(summary.formatVersion, equals(PatdataService.currentFormatVersion));
      expect(summary.conflicts, isEmpty);
      expect(summary.totalUpdated, equals(0));
      expect(summary.totalSkipped, equals(0));
      expect(
        summary.importedCounts,
        equals(<String, int>{
          PatdataService.entityCollections: 1,
          PatdataService.entityFavorites: 1,
          PatdataService.entityNotes: 1,
          PatdataService.entitySearchHistory: 1,
          PatdataService.entitySavedSearches: 1,
          PatdataService.entitySettings: 2,
          PatdataService.entityTranslationCache: 1,
        }),
      );

      final collectionsB = await DriftCollectionsRepository(dbB).getAll();
      expect(collectionsB, equals(<PatentCollection>[collection]));

      final favB =
          await DriftFavoritesRepository(dbB).getByPatentId('US1000001B2');
      expect(favB, equals(favorite));

      final notesB =
          await DriftNotesRepository(dbB).getForPatent('US1000001B2');
      expect(notesB, equals(<PatentNote>[note]));

      final historyB = await DriftSearchHistoryRepository(dbB).getRecent();
      expect(historyB, equals(<SearchHistoryItem>[history]));

      final savedB = await DriftSavedSearchesRepository(dbB).getAll();
      expect(savedB, equals(<SavedSearch>[saved]));

      final settingsB = await DriftSettingsRepository(dbB).getAllSettings();
      expect(
        settingsB,
        equals(<String, String>{
          'theme_mode': 'dark',
          'locale': 'ru',
        }),
      );

      final translationB = await DriftTranslationCacheRepository(dbB).lookup(
        sourceHash: 'abc123',
        sourceLang: 'en',
        targetLang: 'ru',
        engine: 'opus-mt',
      );
      expect(translationB, equals(cachedTranslation));

      // Idempotent re-import produces 0 imports/updates and 0 conflicts.
      final secondSummary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'export-password-123',
      );
      expect(secondSummary.totalImported, equals(0));
      expect(secondSummary.totalUpdated, equals(0));
      expect(secondSummary.totalSkipped, equals(8));
      expect(secondSummary.conflicts, isEmpty);
    });

    test('sensitive settings keys containing token or secret are never exported',
        () async {
      final settingsA = DriftSettingsRepository(dbA);
      await settingsA.setSetting('theme_mode', 'light');
      await settingsA.setSetting('locale', 'en');
      await settingsA.setSetting('auth_token', 'super-secret-jwt-token');
      await settingsA.setSetting('oauth_refresh_token', 'refresh-xyz');
      await settingsA.setSetting('epo_consumer_secret', 'epo-secret-value');
      await settingsA.setSetting('uspto_api_key', 'uspto-key-value');
      await settingsA.setSetting('proxy_password', 'hunter2');

      final encrypted = await serviceA.exportArchive(password: 'pass123');

      // Inspect raw decrypted data.json directly to ensure secrets never enter ZIP.
      final decryptedZip = await PatdataCrypto().decrypt(
        encrypted,
        password: 'pass123',
      );
      final archive = ZipDecoder().decodeBytes(decryptedZip, verify: true);
      final dataFile = archive.findFile(PatdataService.dataEntryName)!;
      final dataJsonStr = utf8.decode(dataFile.content);

      expect(dataJsonStr, isNot(contains('super-secret-jwt-token')));
      expect(dataJsonStr, isNot(contains('refresh-xyz')));
      expect(dataJsonStr, isNot(contains('epo-secret-value')));
      expect(dataJsonStr, isNot(contains('uspto-key-value')));
      expect(dataJsonStr, isNot(contains('hunter2')));
      expect(dataJsonStr, isNot(contains('auth_token')));
      expect(dataJsonStr, isNot(contains('epo_consumer_secret')));

      final summary = await serviceB.importArchive(
        bytes: encrypted,
        password: 'pass123',
      );
      expect(summary.importedCounts[PatdataService.entitySettings], equals(2));

      final settingsB = await DriftSettingsRepository(dbB).getAllSettings();
      expect(
        settingsB,
        equals(<String, String>{
          'theme_mode': 'light',
          'locale': 'en',
        }),
      );
    });

    test('wrong password, tampered byte, and unsupported version throw expected errors',
        () async {
      await DriftSettingsRepository(dbA).setSetting('theme_mode', 'dark');
      final encrypted = await serviceA.exportArchive(password: 'valid-pass');

      await expectLater(
        () => serviceB.importArchive(
          bytes: encrypted,
          password: 'wrong-pass',
        ),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      final tampered = Uint8List.fromList(encrypted);
      tampered[tampered.length - 5] ^= 0x55;
      await expectLater(
        () => serviceB.importArchive(
          bytes: tampered,
          password: 'valid-pass',
        ),
        throwsA(isA<PatdataInvalidPasswordException>()),
      );

      // Craft a valid encrypted ZIP with unsupported schemaVersion.
      final futurePayload = jsonEncode(<String, dynamic>{
        'formatVersion': 1,
        'schemaVersion': 99,
        'exportedAt': DateTime.utc(2026, 6, 1).toIso8601String(),
        'tables': <String, dynamic>{},
      });
      final futureArchive = Archive()
        ..addFile(ArchiveFile.string(PatdataService.dataEntryName, futurePayload));
      final futureEncrypted = await PatdataCrypto().encrypt(
        ZipEncoder().encode(futureArchive),
        password: 'valid-pass',
      );

      await expectLater(
        () => serviceB.importArchive(
          bytes: futureEncrypted,
          password: 'valid-pass',
        ),
        throwsA(isA<PatdataUnsupportedVersionException>()),
      );

      // Encrypted non-ZIP payload -> PatdataCorruptedException.
      final notZipEncrypted = await PatdataCrypto().encrypt(
        utf8.encode('not-a-zip-file'),
        password: 'valid-pass',
      );
      await expectLater(
        () => serviceB.importArchive(
          bytes: notZipEncrypted,
          password: 'valid-pass',
        ),
        throwsA(isA<PatdataCorruptedException>()),
      );

      // Crafted archive with sensitive key is skipped on import too.
      final craftedPayload = jsonEncode(<String, dynamic>{
        'formatVersion': 1,
        'schemaVersion': 2,
        'exportedAt': DateTime.utc(2026, 6, 1).toIso8601String(),
        'tables': <String, dynamic>{
          'settings': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'evil-1',
              'key': 'auth_token',
              'value': 'injected-token',
              'updatedAt': DateTime.utc(2026, 6, 1).toIso8601String(),
              'deleted': false,
              'deviceId': 'evil',
              'schemaVersion': 1,
            },
          ],
        },
      });
      final craftedArchive = Archive()
        ..addFile(ArchiveFile.string(PatdataService.dataEntryName, craftedPayload));
      final craftedEncrypted = await PatdataCrypto().encrypt(
        ZipEncoder().encode(craftedArchive),
        password: 'valid-pass',
      );
      final craftedSummary = await serviceB.importArchive(
        bytes: craftedEncrypted,
        password: 'valid-pass',
      );
      expect(craftedSummary.importedCounts[PatdataService.entitySettings], equals(0));
      expect(await dbB.getSetting('auth_token'), isNull);
    });

    test(
        'LWW conflict resolution updates newer records, skips older records, '
        'records conflicts, and propagates tombstones', () async {
      final t1 = DateTime.utc(2026, 6, 1, 10, 0, 0);
      final t2 = DateTime.utc(2026, 6, 1, 10, 5, 0);
      final t3 = DateTime.utc(2026, 6, 1, 10, 10, 0);

      // Seed DB A and DB B with overlapping IDs and differing timestamps.
      // 1) Note 'note-1': DB A is newer (t2) than DB B (t1) -> A wins.
      await dbA.into(dbA.noteEntries).insert(
            NoteEntriesCompanion.insert(
              id: 'note-1',
              patentId: 'US1',
              content: 'Newer note from A',
              createdAt: t1,
              updatedAt: t2,
              deviceId: const Value<String>('device-a'),
            ),
          );
      await dbB.into(dbB.noteEntries).insert(
            NoteEntriesCompanion.insert(
              id: 'note-1',
              patentId: 'US1',
              content: 'Older note on B',
              createdAt: t1,
              updatedAt: t1,
              deviceId: const Value<String>('device-b'),
            ),
          );

      // 2) Note 'note-2': DB A is older (t1) than DB B (t2) -> B kept, A skipped.
      await dbA.into(dbA.noteEntries).insert(
            NoteEntriesCompanion.insert(
              id: 'note-2',
              patentId: 'US2',
              content: 'Stale note from A',
              createdAt: t1,
              updatedAt: t1,
              deviceId: const Value<String>('device-a'),
            ),
          );
      await dbB.into(dbB.noteEntries).insert(
            NoteEntriesCompanion.insert(
              id: 'note-2',
              patentId: 'US2',
              content: 'Fresh note on B',
              createdAt: t1,
              updatedAt: t2,
              deviceId: const Value<String>('device-b'),
            ),
          );

      // 3) Favorite 'fav-1': Soft-deleted tombstone in DB A at t3 > DB B at t1.
      await dbA.into(dbA.favoriteEntries).insert(
            FavoriteEntriesCompanion.insert(
              id: 'fav-1',
              patentId: 'EP999',
              patentNumber: 'EP999A1',
              title: 'Deleted favorite',
              createdAt: t1,
              updatedAt: t3,
              deleted: const Value<bool>(true),
              deviceId: const Value<String>('device-a'),
            ),
          );
      await dbB.into(dbB.favoriteEntries).insert(
            FavoriteEntriesCompanion.insert(
              id: 'fav-1',
              patentId: 'EP999',
              patentNumber: 'EP999A1',
              title: 'Active favorite on B',
              createdAt: t1,
              updatedAt: t1,
              deleted: const Value<bool>(false),
              deviceId: const Value<String>('device-b'),
            ),
          );

      // 4) Collection 'col-tombstone': Tombstone in DB A that never existed in DB B.
      await dbA.into(dbA.collectionEntries).insert(
            CollectionEntriesCompanion.insert(
              id: 'col-tombstone',
              name: 'Deleted on A',
              createdAt: t1,
              updatedAt: t2,
              deleted: const Value<bool>(true),
              deviceId: const Value<String>('device-a'),
            ),
          );

      final archiveBytes = await serviceA.exportArchive(password: 'sync-pass');
      final summary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'sync-pass',
        strategy: ConflictResolutionStrategy.lastWriteWins,
      );

      expect(summary.updatedCounts[PatdataService.entityNotes], equals(1));
      expect(summary.skippedCounts[PatdataService.entityNotes], equals(1));
      expect(summary.updatedCounts[PatdataService.entityFavorites], equals(1));
      expect(summary.importedCounts[PatdataService.entityCollections], equals(1));

      expect(summary.conflicts.length, equals(3));
      expect(
        summary.conflicts,
        containsAll(<PatdataConflict>[
          PatdataConflict(
            entityType: PatdataService.entityNotes,
            recordId: 'note-1',
            localUpdatedAt: t1,
            incomingUpdatedAt: t2,
            resolution: PatdataConflictResolution.incoming,
          ),
          PatdataConflict(
            entityType: PatdataService.entityNotes,
            recordId: 'note-2',
            localUpdatedAt: t2,
            incomingUpdatedAt: t1,
            resolution: PatdataConflictResolution.local,
          ),
          PatdataConflict(
            entityType: PatdataService.entityFavorites,
            recordId: 'fav-1',
            localUpdatedAt: t1,
            incomingUpdatedAt: t3,
            resolution: PatdataConflictResolution.incoming,
          ),
        ]),
      );

      // Verify persisted state in DB B.
      final notesB = DriftNotesRepository(dbB);
      expect((await notesB.getById('note-1'))?.content, equals('Newer note from A'));
      expect((await notesB.getById('note-2'))?.content, equals('Fresh note on B'));

      // Favorite tombstone propagated: invisible to repository, deleted=true in DB.
      final favoritesB = DriftFavoritesRepository(dbB);
      expect(await favoritesB.isFavorite('EP999'), isFalse);
      final rawFavRow = await (dbB.select(dbB.favoriteEntries)
            ..where((t) => t.id.equals('fav-1')))
          .getSingle();
      expect(rawFavRow.deleted, isTrue);
      expect(rawFavRow.updatedAt.toUtc(), equals(t3));

      // Collection tombstone stored in DB B and hidden from active queries.
      final collectionsB = DriftCollectionsRepository(dbB);
      expect(await collectionsB.getById('col-tombstone'), isNull);
      final rawColRow = await (dbB.select(dbB.collectionEntries)
            ..where((t) => t.id.equals('col-tombstone')))
          .getSingle();
      expect(rawColRow.deleted, isTrue);
    });

    test('handles unique-key collisions across devices and preferIncoming/preferLocal',
        () async {
      final t1 = DateTime.utc(2026, 6, 1, 8, 0, 0);
      final t2 = DateTime.utc(2026, 6, 1, 9, 0, 0);

      // Both devices independently created setting 'theme_mode' with different UUIDs.
      await dbA.into(dbA.settingsEntries).insert(
            SettingsEntriesCompanion.insert(
              id: 'set-a',
              key: 'theme_mode',
              value: 'dark',
              updatedAt: t2,
              deviceId: const Value<String>('device-a'),
            ),
          );
      await dbB.into(dbB.settingsEntries).insert(
            SettingsEntriesCompanion.insert(
              id: 'set-b',
              key: 'theme_mode',
              value: 'light',
              updatedAt: t1,
              deviceId: const Value<String>('device-b'),
            ),
          );

      final archiveBytes = await serviceA.exportArchive(password: 'pass');

      // With preferLocal, older B stays 'light'.
      final preferLocalSummary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'pass',
        strategy: ConflictResolutionStrategy.preferLocal,
      );
      expect(
        preferLocalSummary.skippedCounts[PatdataService.entitySettings],
        equals(1),
      );
      expect(await dbB.getSetting('theme_mode'), equals('light'));

      // With preferIncoming (or LWW), A wins and converges without UNIQUE error.
      final preferIncomingSummary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'pass',
        strategy: ConflictResolutionStrategy.preferIncoming,
      );
      expect(
        preferIncomingSummary.updatedCounts[PatdataService.entitySettings],
        equals(1),
      );
      expect(await dbB.getSetting('theme_mode'), equals('dark'));
    });

    test('respects selective PatdataExportOptions', () async {
      await DriftCollectionsRepository(dbA).create(name: 'Only Collections');
      await DriftFavoritesRepository(dbA).addFavorite(
        patentId: 'US555',
        patentNumber: 'US555A',
        title: 'Ignored favorite',
      );
      await DriftSettingsRepository(dbA).setSetting('locale', 'en');

      final archiveBytes = await serviceA.exportArchive(
        password: 'pass',
        options: const PatdataExportOptions(
          includeHistory: false,
          includeFavorites: false,
          includeCollections: true,
          includeNotes: false,
          includeSavedSearches: false,
          includeSettings: false,
          includeTranslationCache: false,
        ),
      );

      final summary = await serviceB.importArchive(
        bytes: archiveBytes,
        password: 'pass',
      );
      expect(summary.totalImported, equals(1));
      expect(
        summary.importedCounts,
        equals(<String, int>{PatdataService.entityCollections: 1}),
      );
      expect(await DriftFavoritesRepository(dbB).getAll(), isEmpty);
      expect(await DriftSettingsRepository(dbB).getAllSettings(), isEmpty);
    });
  });
}
