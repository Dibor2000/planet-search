import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/app/translation_providers.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_services.dart';
import 'package:path/path.dart' as p;

class _E2ePatentProvider implements PatentProvider {
  _E2ePatentProvider(this.patent);

  final Patent patent;

  @override
  String get id => 'e2e_provider';

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsPdf: true,
        supportedCountries: <String>['US', 'EP'],
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    return SearchResult(
      items: <Patent>[
        Patent(
          id: patent.id,
          source: patent.source,
          number: patent.number,
          country: patent.country,
          title: patent.title,
          abstract: patent.abstract,
          language: patent.language,
          status: patent.status,
          filingDate: patent.filingDate,
          pubDate: patent.pubDate,
          ipc: patent.ipc,
          cpc: patent.cpc,
          score: patent.score,
        ),
      ],
      totalCount: 1,
    );
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    return patent;
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      const <PatentImage>[];

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      patent.pdfUrl;
}

class _CountingTranslationBackend implements TranslationBackend {
  int batchCallCount = 0;

  @override
  String get backendId => 'e2e_nmt';

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async =>
      sourceLang == 'en' && targetLang == 'ru';

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    batchCallCount++;
    return texts.map((text) {
      if (text.contains('Solid-state lithium separator')) {
        return 'Твердотельный литиевый сепаратор';
      }
      if (text.contains('ceramic garnet electrolyte')) {
        return 'Композитный сепаратор использует керамический гранатовый электролит.';
      }
      if (text.contains('comprising a garnet layer')) {
        return '1. Сепаратор батареи, содержащий слой граната.';
      }
      if (text.contains('manufacturing method')) {
        return 'Подробный способ изготовления твердотельной ячейки.';
      }
      return '[RU] $text';
    }).toList(growable: false);
  }

  @override
  Future<void> dispose() async {}
}

class _StreamingPdfHttpClient extends http.BaseClient {
  _StreamingPdfHttpClient(this.pdfBytes);

  final List<int> pdfBytes;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream<List<int>>.fromIterable(<List<int>>[
        pdfBytes.sublist(0, pdfBytes.length ~/ 2),
        pdfBytes.sublist(pdfBytes.length ~/ 2),
      ]),
      200,
      contentLength: pdfBytes.length,
    );
  }
}

void main() {
  Future<void> configureViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1360, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<AppDatabase> createReadyDb(WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    final authRepo = LocalAuthRepository(db);
    await authRepo.continueAsGuest(displayName: 'Guest');
    await authRepo.markFirstRunCompleted();
    return db;
  }

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxRounds = 60,
    Duration delay = const Duration(milliseconds: 20),
  }) async {
    for (var i = 0; i < maxRounds; i++) {
      if (finder.evaluate().isNotEmpty) {
        return;
      }
      await tester.runAsync(() => Future<void>.delayed(delay));
      await tester.pump();
    }
  }

  testWidgets(
    'End-to-end patent flow: Ctrl+K -> search -> detail -> offline translation + cache -> PDF download -> favorite & note SQLite persistence',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      await DriftSettingsRepository(db).setSetting('locale', 'en');
      final favRepo = DriftFavoritesRepository(db);
      final notesRepo = DriftNotesRepository(db);
      final translationCacheRepo = DriftTranslationCacheRepository(db);

      final patent = Patent(
        id: 'us_12001001_b2',
        source: 'e2e_provider',
        number: 'US12001001B2',
        country: 'US',
        kind: 'B2',
        title: 'Solid-state lithium separator',
        abstract:
            'A composite separator employs a ceramic garnet electrolyte for stability.',
        claims: '1. A battery separator comprising a garnet layer.',
        description:
            'Detailed manufacturing method for assembling the solid-state cell.',
        language: 'en',
        status: PatentStatus.active,
        filingDate: DateTime.utc(2022, 3, 1),
        pubDate: DateTime.utc(2024, 6, 15),
        applicants: const <String>['SolidIon Corp.'],
        inventors: const <String>['Alex Petrov'],
        ipc: const <String>['H01M 10/0562'],
        pdfUrl: 'https://example.org/patents/US12001001B2.pdf',
        sourceUrl: 'https://example.org/patent/US12001001B2',
        score: 94.0,
      );

      final backend = _CountingTranslationBackend();
      final emptyDictionary = PatentDictionary.fromJsonStrings(
        glossaryJson: '{"entries":[]}',
        synonymsEnJson: '{"groups":[]}',
        synonymsRuJson: '{"groups":[]}',
        ipcCpcJson: '{"entries":[]}',
      );
      final translatorService = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: GlossaryTranslator(dictionary: emptyDictionary),
        cacheRepository: translationCacheRepo,
        dictionary: emptyDictionary,
      );

      final tempDir = Directory.systemTemp.createTempSync('e2e_pdf_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final pdfOutputPath = p.join(tempDir.path, 'US12001001B2.pdf');
      final pdfBytes =
          utf8.encode('%PDF-1.4\n%End-to-end test PDF payload\n%%EOF\n');
      final pdfService =
          HttpPdfDownloadService(httpClient: _StreamingPdfHttpClient(pdfBytes));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_E2ePatentProvider(patent)],
            ),
            offlineTranslatorProvider.overrideWith((ref) async {
              ref.onDispose(() => unawaited(translatorService.dispose()));
              return translatorService;
            }),
            pdfDownloadServiceProvider.overrideWithValue(pdfService),
          ],
          child: const PatentSearchApp(),
        ),
      );
      await tester.pumpAndSettle();

      final guestBtn = find.byKey(const Key('continue_as_guest_button'));
      if (guestBtn.evaluate().isNotEmpty) {
        await tester.tap(guestBtn);
        await tester.pumpAndSettle();
      }

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      await tester.runAsync(() async {
        await container.read(queryPreparationServiceProvider.future);
        await container.read(patentProvidersProvider.future);
      });

      // 1. Trigger Ctrl+K shortcut on HomeScreen and verify search field focus.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      final searchTextFieldFinder = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      final searchTextField = tester.widget<TextField>(searchTextFieldFinder);
      expect(searchTextField.focusNode?.hasFocus, isTrue);

      // 2. Submit search query -> results list.
      await tester.enterText(searchTextFieldFinder, 'solid-state battery');
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final cardFinder = find.byKey(Key('patent_card_${patent.id}'));
      await _pumpUntilFoundHelper(tester, cardFinder);
      expect(cardFinder, findsOneWidget);

      // 3. Open PatentDetailScreen.
      await tester.tap(cardFinder);
      await _pumpUntilFoundHelper(tester, find.byType(PatentDetailScreen));
      expect(find.byType(PatentDetailScreen), findsOneWidget);
      await pumpUntilFound(tester, find.text('SolidIon Corp.'));
      await pumpUntilFound(
        tester,
        find.byWidgetPredicate(
          (w) => w.key == const Key('patent_details_loading_bar'),
        ),
        maxRounds: 1,
      );
      for (var i = 0; i < 60; i++) {
        if (find.byKey(const Key('patent_details_loading_bar')).evaluate().isEmpty) {
          break;
        }
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }

      // 4. Toggle translation ON -> verify offline translation & SQLite cache.
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await tester.pump();

      await pumpUntilFound(
        tester,
        find.text('Твердотельный литиевый сепаратор', findRichText: true),
      );
      await pumpUntilFound(
        tester,
        find.textContaining(
          'Подробный способ изготовления твердотельной ячейки',
          findRichText: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsOneWidget,
      );
      final callsAfterFirstTranslate = backend.batchCallCount;
      expect(callsAfterFirstTranslate, greaterThan(0));

      // Verify TranslationCacheRepository contains cached entries.
      final cachedEntries = await tester.runAsync(
        () => db.select(db.translationCacheEntries).get(),
      );
      expect(cachedEntries, isNotEmpty);

      // 5. Toggle translation OFF -> instant return to original English text.
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await tester.pump();
      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsNothing,
      );
      expect(
        find.text('Solid-state lithium separator', findRichText: true),
        findsOneWidget,
      );

      // Re-toggle ON -> uses in-memory/SQLite cache without extra backend calls.
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await tester.pumpAndSettle();
      expect(
        find.text('Твердотельный литиевый сепаратор', findRichText: true),
        findsOneWidget,
      );
      expect(backend.batchCallCount, callsAfterFirstTranslate);

      // 6. Download PDF -> verify saved file on disk.
      await tester.tap(find.byKey(const Key('patent_download_pdf_button')));
      await tester.pump();
      final pdfPathInput = find.byKey(const Key('patent_pdf_path_input'));
      await pumpUntilFound(tester, pdfPathInput);
      await tester.pumpAndSettle();
      await tester.enterText(
        pdfPathInput,
        pdfOutputPath,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('Download'),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('patent_pdf_saved_banner')),
      );

      final savedPdf = File(pdfOutputPath);
      expect(savedPdf.existsSync(), isTrue);
      expect(savedPdf.readAsBytesSync(), pdfBytes);

      // 7. Toggle Favorite -> verify SQLite persistence.
      await tester.tap(find.byKey(const Key('patent_favorite_button')));
      await tester.pumpAndSettle();
      expect(
        await tester.runAsync(() => favRepo.isFavorite(patent.id)),
        isTrue,
      );

      // 8. Add Note -> verify UI and SQLite persistence.
      final noteInput = find.byKey(const Key('patent_note_add_input'));
      await tester.ensureVisible(noteInput);
      await tester.pumpAndSettle();
      await tester.enterText(
        noteInput,
        'Key prior art for garnet separator claims.',
      );
      await tester.tap(find.byKey(const Key('patent_note_add_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Key prior art for garnet separator claims.'),
        findsOneWidget,
      );
      final persistedNotes = await tester.runAsync(
        () => notesRepo.getForPatent(patent.id),
      );
      expect(persistedNotes, hasLength(1));
      expect(
        persistedNotes!.first.content,
        'Key prior art for garnet separator claims.',
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pumpUntilFoundHelper(
  WidgetTester tester,
  Finder finder, {
  int maxRounds = 60,
  Duration delay = const Duration(milliseconds: 20),
}) async {
  for (var i = 0; i < maxRounds; i++) {
    if (finder.evaluate().isNotEmpty) {
      return;
    }
    await tester.runAsync(() => Future<void>.delayed(delay));
    await tester.pump();
  }
}
