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
import 'package:patent_search_desktop/features/patent_detail/patent_detail_controller.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_services.dart';
import 'package:patent_search_desktop/features/patent_detail/widgets/highlighted_text.dart';
import 'package:patent_search_desktop/features/patent_detail/widgets/patent_gallery.dart';
import 'package:patent_search_desktop/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

class _FakePatentProvider implements PatentProvider {
  _FakePatentProvider(this.patent);

  final Patent patent;

  @override
  String get id => 'fake_patent_provider';

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsImages: true,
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
  }) async {
    return patent.images;
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    return patent.pdfUrl;
  }
}

class _FakeExternalUrlLauncher implements ExternalUrlLauncher {
  final List<String> launchedUrls = <String>[];
  bool nextResult = true;

  @override
  Future<bool> launch(String url) async {
    launchedUrls.add(url);
    return nextResult;
  }
}

class _ControlledTranslationBackend implements TranslationBackend {
  _ControlledTranslationBackend({
    required this.onTranslate,
  });

  final Future<List<String>> Function(List<String> texts) onTranslate;

  @override
  String get backendId => 'controlled_fake_nmt';

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async {
    return sourceLang == 'en' && targetLang == 'ru';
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
    if (cancellationToken?.isCancelled == true) {
      throw const TranslationCancelledException();
    }
    final result = await onTranslate(texts);
    if (cancellationToken?.isCancelled == true) {
      throw const TranslationCancelledException();
    }
    return result;
  }

  @override
  Future<void> dispose() async {}
}

class _StreamingMockHttpClient extends http.BaseClient {
  _StreamingMockHttpClient({required this.onSend});

  final Future<http.StreamedResponse> Function(http.BaseRequest request) onSend;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => onSend(request);
}

Patent _buildRichPatent({List<PatentImage> images = const <PatentImage>[]}) {
  return Patent(
    id: 'us_11842019_b2',
    source: 'fake_patent_provider',
    number: 'US11842019B2',
    country: 'US',
    kind: 'B2',
    title: 'Solid-state battery electrolyte membrane',
    abstract:
        'A solid-state battery membrane improves ion conductivity and cycle stability.',
    claims:
        '1. A solid-state electrolyte membrane comprising a ceramic-polymer composite.',
    description:
        'Detailed description of the battery electrolyte layer and manufacturing process.',
    language: 'en',
    status: PatentStatus.active,
    filingDate: DateTime.utc(2021, 4, 12),
    pubDate: DateTime.utc(2023, 12, 19),
    priorityDate: DateTime.utc(2020, 4, 15),
    applicants: const <String>['VoltCore Labs Inc.'],
    inventors: const <String>['Elena Ivanova', 'Marcus Chen'],
    ipc: const <String>['H01M 10/0562'],
    cpc: const <String>['H01M 10/0525'],
    images: images,
    pdfUrl: 'https://example.org/patents/US11842019B2.pdf',
    sourceUrl: 'https://example.org/patent/US11842019B2',
    familyId: 'FAM-99421',
    citations: const <PatentCitation>[
      PatentCitation(number: 'US10123456B2', title: 'Prior electrolyte'),
      PatentCitation(number: 'EP3555555A1', title: 'Polymer separator'),
    ],
    score: 91.4,
  );
}

Future<AppDatabase> _createReadyDb(WidgetTester tester) async {
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
  final authRepo = LocalAuthRepository(db);
  await authRepo.continueAsGuest(displayName: 'Guest');
  await authRepo.markFirstRunCompleted();
  await DriftSettingsRepository(db).setSetting('locale', 'en');
  return db;
}

Future<void> _configureViewport(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1360, 960);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpUntilFound(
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

void main() {
  testWidgets(
    'Opening patent detail from search results renders metadata, sections, status, match score, and highlighted terms',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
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

      // Submit a search query matching terms in the patent.
      final searchField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(searchField, 'battery electrolyte');
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final cardFinder = find.byKey(Key('patent_card_${richPatent.id}'));
      await _pumpUntilFound(tester, cardFinder);
      expect(cardFinder, findsOneWidget);

      // Tap patent card to navigate to /patent/:number.
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();

      expect(find.byType(PatentDetailScreen), findsOneWidget);
      await _pumpUntilFound(tester, find.textContaining('VoltCore Labs Inc.'));

      // Verify metadata fields, status, and match score.
      expect(find.text('US11842019B2'), findsWidgets);
      expect(find.text('B2'), findsOneWidget);
      expect(find.text('2021-04-12'), findsOneWidget);
      expect(find.text('2023-12-19'), findsOneWidget);
      expect(find.text('2020-04-15'), findsOneWidget);
      expect(find.text('VoltCore Labs Inc.'), findsOneWidget);
      expect(find.text('Elena Ivanova; Marcus Chen'), findsOneWidget);
      expect(find.text('H01M 10/0562'), findsOneWidget);
      expect(find.text('H01M 10/0525'), findsOneWidget);
      expect(find.text('FAM-99421'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byType(StatusBadge), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.byType(MatchScoreIndicator), findsOneWidget);
      final scoreIndicator = tester.widget<MatchScoreIndicator>(
        find.byType(MatchScoreIndicator),
      );
      expect(scoreIndicator.score, greaterThan(0));
      expect(scoreIndicator.score, lessThanOrEqualTo(100));

      // Verify enriched sections render.
      expect(
        find.textContaining('improves ion conductivity', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('ceramic-polymer composite', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('manufacturing process', findRichText: true),
        findsOneWidget,
      );

      // Verify HighlightedText emits highlighted TextSpans for matched query terms.
      final highlightedWidgets = tester
          .widgetList<HighlightedText>(find.byType(HighlightedText))
          .toList();
      expect(highlightedWidgets, isNotEmpty);
      expect(
        highlightedWidgets.any(
          (w) => w.terms.any((t) => t.toLowerCase() == 'battery'),
        ),
        isTrue,
      );

      final spans = HighlightedText.buildSpans(
        text: richPatent.title,
        terms: const <String>['battery', 'electrolyte'],
        baseStyle: const TextStyle(fontWeight: FontWeight.w400),
        matchStyle: const TextStyle(
          backgroundColor: Color(0xFFEAF1F7),
          fontWeight: FontWeight.w600,
        ),
      );
      expect(
        spans.where((s) => s.style?.backgroundColor != null).map((s) => s.text),
        containsAll(<String>['battery', 'electrolyte']),
      );

      // Verify Back button returns to search results.
      await tester.tap(find.byKey(const Key('patent_back_button')));
      await tester.pumpAndSettle();
      expect(find.byType(PatentDetailScreen), findsNothing);
      expect(cardFinder, findsOneWidget);
    },
  );

  testWidgets(
    'Instant toggle of patent_translate_toggle translates blocks progressively and switches back to original immediately',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();

      final abstractGate = Completer<void>();
      final claimsGate = Completer<void>();
      final descriptionGate = Completer<void>();

      final backend = _ControlledTranslationBackend(
        onTranslate: (texts) async {
          final joined = texts.join(' ');
          if (joined.contains('membrane') && !joined.contains('conductivity')) {
            return <String>['Твердотельная мембрана электролита батареи'];
          }
          if (joined.contains('conductivity')) {
            await abstractGate.future;
            return <String>['Твердотельная мембрана повышает проводимость ионов.'];
          }
          if (joined.contains('ceramic-polymer')) {
            await claimsGate.future;
            return <String>['1. Мембрана, содержащая керамико-полимерный композит.'];
          }
          if (joined.contains('manufacturing')) {
            await descriptionGate.future;
            return <String>['Подробное описание слоя электролита и процесса.'];
          }
          return texts;
        },
      );

      final dictionary = PatentDictionary.fromJsonStrings(
        glossaryJson: '{"entries":[]}',
        synonymsEnJson: '{"groups":[]}',
        synonymsRuJson: '{"groups":[]}',
        ipcCpcJson: '{"entries":[]}',
      );
      final translatorService = OfflineTranslatorService(
        primaryBackend: backend,
        fallbackTranslator: GlossaryTranslator(dictionary: dictionary),
        cacheRepository: DriftTranslationCacheRepository(db),
        dictionary: dictionary,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
            offlineTranslatorProvider.overrideWith((ref) async {
              ref.onDispose(() => unawaited(translatorService.dispose()));
              return translatorService;
            }),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: richPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toggle translation ON -> badge appears immediately, title translates first,
      // abstract waits at gate with progressive indicator.
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await tester.pump();

      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsOneWidget,
      );
      expect(find.text('Machine translation'), findsOneWidget);

      await _pumpUntilFound(
        tester,
        find.text('Твердотельная мембрана электролита батареи', findRichText: true),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('patent_translating_abstract')),
      );
      expect(
        find.byKey(const Key('patent_translating_abstract')),
        findsOneWidget,
      );

      // Complete abstract, then claims, then description progressively.
      abstractGate.complete();
      await _pumpUntilFound(
        tester,
        find.textContaining('повышает проводимость ионов', findRichText: true),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('patent_translating_claims')),
      );

      claimsGate.complete();
      await _pumpUntilFound(
        tester,
        find.textContaining('керамико-полимерный композит', findRichText: true),
      );
      await _pumpUntilFound(
        tester,
        find.byKey(const Key('patent_translating_description')),
      );

      descriptionGate.complete();
      await _pumpUntilFound(
        tester,
        find.textContaining('Подробное описание слоя электролита', findRichText: true),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('patent_translating_description')),
        findsNothing,
      );

      // Instant switch back to original!
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await tester.pump();

      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsNothing,
      );
      expect(
        find.text('Solid-state battery electrolyte membrane', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('improves ion conductivity', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Favorite toggle persists state to FavoritesRepository',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();
      final favRepo = DriftFavoritesRepository(db);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: richPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        await tester.runAsync(() => favRepo.isFavorite(richPatent.id)),
        isFalse,
      );

      await tester.tap(find.byKey(const Key('patent_favorite_button')));
      await tester.pumpAndSettle();

      expect(
        await tester.runAsync(() => favRepo.isFavorite(richPatent.id)),
        isTrue,
      );

      await tester.tap(find.byKey(const Key('patent_favorite_button')));
      await tester.pumpAndSettle();

      expect(
        await tester.runAsync(() => favRepo.isFavorite(richPatent.id)),
        isFalse,
      );
    },
  );

  testWidgets(
    'Copy link, Open source, and streaming PDF download write file to disk with progress',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();
      final launcher = _FakeExternalUrlLauncher();

      final tempDir = Directory.systemTemp.createTempSync('patent_pdf_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final pdfOutputPath = p.join(tempDir.path, 'downloaded_patent.pdf');
      final pdfBytes = utf8.encode('%PDF-1.4\n%Mock patent PDF payload\n%%EOF\n');
      final pdfStreamController = StreamController<List<int>>();
      addTearDown(() {
        if (!pdfStreamController.isClosed) {
          unawaited(pdfStreamController.close());
        }
      });

      final httpClient = _StreamingMockHttpClient(
        onSend: (_) async => http.StreamedResponse(
          pdfStreamController.stream,
          200,
          contentLength: pdfBytes.length,
        ),
      );
      final pdfService = HttpPdfDownloadService(httpClient: httpClient);

      String? copiedClipboardText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedClipboardText = args['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
            externalUrlLauncherProvider.overrideWithValue(launcher),
            pdfDownloadServiceProvider.overrideWithValue(pdfService),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: richPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Copy link copies to clipboard.
      await tester.tap(find.byKey(const Key('patent_copy_link_button')));
      await tester.pumpAndSettle();
      expect(copiedClipboardText, richPatent.sourceUrl);
      expect(find.text('Link copied to clipboard'), findsOneWidget);

      // 2. Open source calls ExternalUrlLauncher.
      await tester.tap(find.byKey(const Key('patent_open_source_button')));
      await tester.pumpAndSettle();
      expect(launcher.launchedUrls, <String>[richPatent.sourceUrl!]);

      // 3. Download PDF opens path picker dialog, streams progress, writes file.
      await tester.tap(find.byKey(const Key('patent_download_pdf_button')));
      await tester.pump();
      final pathInput = find.byKey(const Key('patent_pdf_path_input'));
      await _pumpUntilFound(tester, pathInput);
      await tester.pumpAndSettle();

      expect(pathInput, findsOneWidget);
      await tester.enterText(pathInput, pdfOutputPath);
      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('Download'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      final half = pdfBytes.length ~/ 2;
      pdfStreamController.add(pdfBytes.sublist(0, half));

      final progressFinder =
          find.byKey(const Key('patent_pdf_progress_indicator'));
      await _pumpUntilFound(tester, progressFinder);
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(progressFinder, findsOneWidget);

      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.value, isNotNull);
      expect(indicator.value!, greaterThan(0.0));
      expect(indicator.value!, lessThan(1.0));

      pdfStreamController.add(pdfBytes.sublist(half));
      unawaited(pdfStreamController.close());

      final savedBanner = find.byKey(const Key('patent_pdf_saved_banner'));
      await _pumpUntilFound(tester, savedBanner);
      expect(savedBanner, findsOneWidget);

      final writtenFile = File(pdfOutputPath);
      expect(writtenFile.existsSync(), isTrue);
      expect(writtenFile.readAsBytesSync(), pdfBytes);
    },
  );

  testWidgets(
    'Gallery opens fullscreen viewer with InteractiveViewer, prev/next navigation, and Escape close',
    (tester) async {
      await _configureViewport(tester);

      const images = <PatentImage>[
        PatentImage(
          url: 'https://example.org/fig1.png',
          pageNumber: 1,
          description: 'Figure 1 - Membrane cross-section',
        ),
        PatentImage(
          url: 'https://example.org/fig2.png',
          pageNumber: 2,
          description: 'Figure 2 - Cell assembly',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light(),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: PatentGallery(
                images: images,
                imageBuilder: (context, image) => Container(
                  key: Key('img_${image.pageNumber}'),
                  color: const Color(0xFFEAF1F7),
                  alignment: Alignment.center,
                  child: Text('Drawing ${image.pageNumber}'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('patent_gallery_thumb_0')), findsOneWidget);
      expect(find.byKey(const Key('patent_gallery_thumb_1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('patent_gallery_thumb_0')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('patent_gallery_fullscreen_dialog')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('patent_gallery_interactive_viewer')),
        findsOneWidget,
      );
      expect(find.text('Figure 1 of 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('patent_gallery_next_button')));
      await tester.pumpAndSettle();
      expect(find.text('Figure 2 of 2'), findsOneWidget);

      await tester.tap(find.byKey(const Key('patent_gallery_prev_button')));
      await tester.pumpAndSettle();
      expect(find.text('Figure 1 of 2'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('patent_gallery_fullscreen_dialog')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Expands country/office abbreviations in parentheses in both top bar and metadata card',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);

      const usPatent = Patent(
        id: 'uspto:US10862092B2',
        source: 'uspto',
        number: 'US10862092B2',
        country: 'US',
        kind: 'B2',
        title: 'Solid-state lithium electrode',
        abstract: 'Electrode summary.',
        language: 'en',
        status: PatentStatus.active,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(usPatent)],
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: const PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: usPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('US (USA)'), findsNWidgets(2));
      expect(
        formatCountryWithName('EP', const Locale('ru')),
        equals('EP (ЕПВ)'),
      );
      expect(
        formatCountryWithName('WO', const Locale('ru')),
        equals('WO (ВОИС / PCT)'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AI Translate button prompts to configure Settings when no AI provider is set',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
            aiPatentTranslatorProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: richPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('patent_ai_translate_button')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Settings -> AI -> Own API key'),
        findsOneWidget,
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AI Translate translates blocks progressively, caches per mode, and switches between Machine and AI cleanly even when language metadata is mislabeled',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);

      // Mislabeled as 'ru' despite English title/abstract.
      const mislabeledPatent = Patent(
        id: 'fake:MISLABELED-1',
        source: 'fake_patent_provider',
        number: 'US9999999B2',
        country: 'US',
        title: 'Solid-state battery cathode',
        abstract: 'High-capacity lithium cathode material for electric vehicles.',
        claims: '1. A cathode comprising nickel and cobalt.',
        language: 'ru',
        status: PatentStatus.active,
      );

      final aiCalls = <String>[];
      final fakeMachineBackend = _ControlledTranslationBackend(
        onTranslate: (texts) async =>
            texts.map((t) => 'MT:$t').toList(growable: false),
      );
      final machineService = OfflineTranslatorService(
        primaryBackend: fakeMachineBackend,
        fallbackTranslator: GlossaryTranslator(
          dictionary: PatentDictionary.fromJsonStrings(
            glossaryJson: '{}',
            synonymsEnJson: '{}',
            synonymsRuJson: '{}',
            ipcCpcJson: '{}',
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[
                _FakePatentProvider(mislabeledPatent),
              ],
            ),
            offlineTranslatorProvider.overrideWith((ref) async {
              ref.onDispose(() => unawaited(machineService.dispose()));
              return machineService;
            }),
            aiPatentTranslatorProvider.overrideWithValue(
              ({
                required String text,
                required String sourceLang,
                required String targetLang,
                required String sectionName,
                CancellationToken? cancelToken,
              }) async {
                aiCalls.add('$sourceLang->$targetLang:$sectionName');
                return 'AI[$sectionName]: $text';
              },
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: const PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: mislabeledPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Trigger AI translation.
      await tester.tap(find.byKey(const Key('patent_ai_translate_button')));
      await _pumpUntilFound(
        tester,
        find.text('AI[title]: Solid-state battery cathode', findRichText: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI translation'), findsOneWidget);
      expect(
        find.textContaining('AI[abstract]: High-capacity', findRichText: true),
        findsOneWidget,
      );
      expect(aiCalls, contains('en->ru:title'));
      expect(aiCalls, contains('en->ru:abstract'));
      expect(aiCalls, contains('en->ru:claims'));

      final callsAfterFirstAi = aiCalls.length;

      // 2. Switch to Machine translation -> shows Machine translation badge and MT text.
      await tester.tap(find.byKey(const Key('patent_translate_toggle')));
      await _pumpUntilFound(
        tester,
        find.text('MT:Solid-state battery cathode', findRichText: true),
      );
      await tester.pumpAndSettle();
      expect(find.text('Machine translation'), findsOneWidget);

      // 3. Switch back to AI translation -> served from in-memory AI map without re-calling AI.
      await tester.tap(find.byKey(const Key('patent_ai_translate_button')));
      await tester.pumpAndSettle();
      expect(find.text('AI translation'), findsOneWidget);
      expect(
        find.text('AI[title]: Solid-state battery cathode', findRichText: true),
        findsOneWidget,
      );
      expect(aiCalls.length, callsAfterFirstAi);

      // 4. Toggle AI button again -> returns to original text.
      await tester.tap(find.byKey(const Key('patent_ai_translate_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('patent_machine_translation_badge')),
        findsNothing,
      );
      expect(
        find.text('Solid-state battery cathode', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Bookmarking saves full patent copy locally so reopening offline keeps abstract and claims',
    (tester) async {
      await _configureViewport(tester);
      final db = await _createReadyDb(tester);
      final richPatent = _buildRichPatent();

      // 1. Bookmark while patent details are loaded.
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => <PatentProvider>[_FakePatentProvider(richPatent)],
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: richPatent),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('patent_favorite_button')));
      await tester.pumpAndSettle();

      // 2. Reopen offline from a minimal shell (no source, no providers).
      final shell = Patent(
        id: richPatent.id,
        source: '',
        number: richPatent.number,
        country: '',
        title: richPatent.title,
        language: 'unknown',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('offline_reopen'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            patentProvidersProvider.overrideWith(
              (ref) async => const <PatentProvider>[],
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: PatentDetailScreen(
              args: PatentDetailRouteArgs(patent: shell),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('improves ion conductivity', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('ceramic-polymer composite', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
