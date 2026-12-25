import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _FakeTranslationBackend implements TranslationBackend {
  _FakeTranslationBackend({
    required this.onTranslateBatch,
  });

  final Future<List<String>> Function(
    List<String> texts,
    String sourceLang,
    String targetLang,
  ) onTranslateBatch;

  bool available = true;
  int batchCallCount = 0;
  final List<List<String>> recordedBatches = <List<String>>[];

  @override
  String get backendId => 'fake_ct2';

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async {
    return available && sourceLang == 'en' && targetLang == 'ru';
  }

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();
    batchCallCount++;
    recordedBatches.add(List<String>.from(texts));
    return onTranslateBatch(texts, sourceLang, targetLang);
  }

  @override
  Future<void> dispose() async {}
}

PatentDictionary _sampleDictionary() {
  return PatentDictionary(
    glossaryEntries: const <GlossaryEntry>[
      GlossaryEntry(
        id: 'gl-1',
        en: 'embodiment',
        ru: 'вариант осуществления',
        domain: 'legal',
        pos: 'noun',
        ruVariants: <String>['воплощение', 'реализация'],
      ),
      GlossaryEntry(
        id: 'gl-2',
        en: 'hydraulic actuator',
        ru: 'гидравлический привод',
        domain: 'mechanical',
        pos: 'noun',
      ),
    ],
  );
}

void main() {
  late AppDatabase db;
  late DriftTranslationCacheRepository cacheRepo;
  late PatentDictionary dictionary;
  late GlossaryTranslator fallbackTranslator;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    cacheRepo = DriftTranslationCacheRepository(db);
    dictionary = _sampleDictionary();
    fallbackTranslator = GlossaryTranslator(dictionary: dictionary);
  });

  tearDown(() async {
    await db.close();
  });

  group('OfflineTranslatorService', () {
    test('translates en->ru with protection, restoration, and glossary enforcement',
        () async {
      final backend = _FakeTranslationBackend(
        onTranslateBatch: (texts, src, tgt) async {
          return texts.map((t) {
            return t
                .replaceAll('In one embodiment, the device in',
                    'В одном воплощение устройство на')
                .replaceAll('contains', 'содержит');
          }).toList();
        },
      );

      final service = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: fallbackTranslator,
        cacheRepository: cacheRepo,
        dictionary: dictionary,
      );

      const source =
          'In one embodiment, the device in fig. 2 contains LiFePO4 (10).';
      final result = await service.translate(
        const TranslationRequest(
          text: source,
          sourceLang: 'en',
          targetLang: 'ru',
        ),
      );

      expect(result.engineId, equals('fake_ct2'));
      expect(result.preservedRefsCount, greaterThanOrEqualTo(3));
      expect(result.translatedText, contains('вариант осуществления'));
      expect(result.translatedText, contains('fig. 2'));
      expect(result.translatedText, contains('LiFePO4'));
      expect(result.translatedText, contains('(10)'));
      expect(backend.recordedBatches.single.single, isNot(contains('LiFePO4')));
      expect(backend.recordedBatches.single.single, contains('[[PT0001]]'));
    });

    test('uses TranslationCacheRepository cache hit on repeated block',
        () async {
      final backend = _FakeTranslationBackend(
        onTranslateBatch: (texts, src, tgt) async {
          return texts.map((t) => 'RU($t)').toList();
        },
      );

      final service = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: fallbackTranslator,
        cacheRepository: cacheRepo,
      );

      const req = TranslationRequest(
        text: 'A piston assembly for a pump.',
        sourceLang: 'en',
        targetLang: 'ru',
      );

      final first = await service.translate(req);
      final second = await service.translate(req);

      expect(backend.batchCallCount, equals(1));
      expect(first.translatedText, equals(second.translatedText));
      expect(second.engineId, equals('fake_ct2'));
    });

    test('translates patent fields block-by-block and skips claims when requested',
        () async {
      final backend = _FakeTranslationBackend(
        onTranslateBatch: (texts, src, tgt) async {
          return texts.map((t) => 'RU:$t').toList();
        },
      );

      final service = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: fallbackTranslator,
        cacheRepository: cacheRepo,
      );

      const patent = Patent(
        id: 'p-1',
        source: 'uspto',
        number: 'US1234567B2',
        country: 'US',
        title: 'Hydraulic actuator',
        abstract: 'First abstract block.\nSecond abstract block.',
        claims: '1. A valve.\n2. The valve of claim 1.',
        language: 'en',
      );

      final translated = await service.translatePatentFields(
        patent,
        targetLang: 'ru',
        includeClaims: true,
      );

      expect(translated.language, equals('ru'));
      expect(translated.title, equals('RU:Hydraulic actuator'));
      expect(
        translated.abstract,
        equals('RU:First abstract block.\nRU:Second abstract block.'),
      );
      expect(translated.claims, contains('1.'));
      expect(translated.claims, contains('RU:'));

      // Translating again with includeClaims=false hits cache for title + abstract.
      final callsBefore = backend.batchCallCount;
      final noClaims = await service.translatePatentFields(
        patent,
        targetLang: 'ru',
        includeClaims: false,
      );
      expect(backend.batchCallCount, equals(callsBefore));
      expect(noClaims.claims, equals(patent.claims));
    });

    test('serializes concurrent requests and honors CancellationToken', () async {
      final activeLog = <String>[];
      final firstStarted = Completer<void>();
      final releaseFirst = Completer<void>();

      final backend = _FakeTranslationBackend(
        onTranslateBatch: (texts, src, tgt) async {
          final label = texts.first;
          activeLog.add('start:$label');
          if (label == 'First block.') {
            firstStarted.complete();
            await releaseFirst.future;
          }
          activeLog.add('end:$label');
          return texts.map((t) => 'RU:$t').toList();
        },
      );

      final service = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: fallbackTranslator,
        cacheRepository: cacheRepo,
      );

      final cancelToken = CancellationToken();

      final f1 = service.translate(
        const TranslationRequest(
          text: 'First block.',
          sourceLang: 'en',
          targetLang: 'ru',
        ),
      );
      await firstStarted.future;

      final f2 = service.translate(
        const TranslationRequest(
          text: 'Cancelled block.',
          sourceLang: 'en',
          targetLang: 'ru',
        ),
        cancellationToken: cancelToken,
      );
      final f3 = service.translate(
        const TranslationRequest(
          text: 'Third block.',
          sourceLang: 'en',
          targetLang: 'ru',
        ),
      );

      cancelToken.cancel();
      await expectLater(f2, throwsA(isA<TranslationCancelledException>()));

      releaseFirst.complete();
      final r1 = await f1;
      final r3 = await f3;

      expect(r1.translatedText, equals('RU:First block.'));
      expect(r3.translatedText, equals('RU:Third block.'));
      expect(
        activeLog,
        equals(<String>[
          'start:First block.',
          'end:First block.',
          'start:Third block.',
          'end:Third block.',
        ]),
      );
    });

    test('gracefully falls back to GlossaryTranslator when native DLL is missing',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('ct2_missing_dll_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final packDir = Directory('${tempDir.path}${Platform.pathSeparator}patent-translator-en-ru');
      await packDir.create(recursive: true);
      await File('${packDir.path}${Platform.pathSeparator}manifest.json')
          .writeAsString('''
{
  "schemaVersion": 1,
  "packId": "patent-translator-en-ru",
  "srcLang": "en",
  "tgtLang": "ru",
  "version": "0.1.0",
  "baseModel": "Helsinki-NLP/opus-mt-en-ru",
  "license": "CC-BY-4.0",
  "files": []
}
''');

      final packManager = LanguagePackManager(packsDirectory: tempDir);
      final ffiBackend = CTranslate2FfiBackend(
        packManager: packManager,
        libraryPath: 'non_existent_patent_translator_ffi.dll',
      );

      expect(
        await ffiBackend.isAvailable(sourceLang: 'en', targetLang: 'ru'),
        isFalse,
      );

      final service = OfflineTranslatorService(
        primaryBackend: ffiBackend,
        fallbackTranslator: fallbackTranslator,
        cacheRepository: cacheRepo,
        packManager: packManager,
        dictionary: dictionary,
      );

      final installed = await service.getInstalledPacks();
      expect(installed, hasLength(1));
      expect(installed.first.sourceLang, equals('en'));
      expect(installed.first.targetLang, equals('ru'));

      final result = await service.translate(
        const TranslationRequest(
          text: 'hydraulic actuator US1234567B2',
          sourceLang: 'en',
          targetLang: 'ru',
        ),
      );

      expect(result.engineId, equals(GlossaryTranslator.translatorEngineId));
      expect(result.translatedText, contains('гидравлический привод'));
      expect(result.translatedText, contains('US1234567B2'));

      await service.dispose();
    });

    test('resolves 2-hop English pivot chain (de->en->ru) when direct pack is absent',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('ct2_pivot_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      Future<void> writePack(String id, String src, String tgt) async {
        final dir = Directory('${tempDir.path}${Platform.pathSeparator}$id');
        await dir.create(recursive: true);
        await File('${dir.path}${Platform.pathSeparator}manifest.json')
            .writeAsString('''
{
  "schemaVersion": 1,
  "packId": "$id",
  "srcLang": "$src",
  "tgtLang": "$tgt",
  "version": "0.1.0",
  "baseModel": "Helsinki-NLP/opus-mt-$src-$tgt",
  "license": "CC-BY-4.0",
  "files": []
}
''');
      }

      await writePack('patent-translator-de-en', 'de', 'en');

      final packManager = LanguagePackManager(packsDirectory: tempDir);
      final ffiBackend = CTranslate2FfiBackend(
        packManager: packManager,
        libraryPath: 'non_existent_patent_translator_ffi.dll',
      );

      // Missing en->ru second hop => chain unresolved.
      await expectLater(
        () => ffiBackend.translateBatch(
          const <String>['Hallo'],
          sourceLang: 'de',
          targetLang: 'ru',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('No verified language pack installed for de->ru'),
          ),
        ),
      );

      // Installing en->ru completes the 2-hop pivot chain; now it proceeds to library loading.
      await writePack('patent-translator-en-ru', 'en', 'ru');
      await expectLater(
        () => ffiBackend.translateBatch(
          const <String>['Hallo'],
          sourceLang: 'de',
          targetLang: 'ru',
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('unavailable'),
          ),
        ),
      );

      await ffiBackend.dispose();
    });
  });
}
