import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/modes/advanced_search_panel.dart';
import 'package:patent_search_desktop/features/modes/copyright_results_list.dart';
import 'package:patent_search_desktop/features/modes/copyright_work_card.dart';
import 'package:patent_search_desktop/features/modes/patentability_report_view.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_services.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_result_card.dart';
import 'package:patent_search_desktop/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

class _FakePatentProvider implements PatentProvider {
  _FakePatentProvider(this.patents);

  final List<Patent> patents;

  @override
  String get id => 'fake_patent_provider';

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportedCountries: <String>['RU', 'EP', 'US'],
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    return SearchResult(items: patents, totalCount: patents.length);
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    final norm = publicationNumber.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    for (final patent in patents) {
      if (patent.number.toUpperCase().replaceAll(RegExp(r'\s+'), '') == norm) {
        return patent;
      }
    }
    return null;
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
      null;
}

class _FakeCopyrightProvider implements CopyrightProvider {
  _FakeCopyrightProvider({required this.id, required this.works});

  @override
  final String id;
  final List<CopyrightWork> works;

  @override
  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  }) async {
    final q = query.trim().toLowerCase();
    return works
        .where(
          (w) =>
              w.title.toLowerCase().contains(q) ||
              w.authors.any((a) => a.toLowerCase().contains(q)) ||
              (w.doi ?? '').toLowerCase().contains(q) ||
              (w.registrationNumber ?? '').toLowerCase().contains(q) ||
              (w.abstractText ?? '').toLowerCase().contains(q),
        )
        .take(limit)
        .toList(growable: false);
  }
}

class _FakeExternalUrlLauncher implements ExternalUrlLauncher {
  final List<String> launchedUrls = <String>[];

  @override
  Future<bool> launch(String url) async {
    launchedUrls.add(url);
    return true;
  }
}

void main() {
  Future<void> configureViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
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

  Future<void> pumpApp(
    WidgetTester tester,
    AppDatabase db, {
    List<Override> extraOverrides = const <Override>[],
  }) async {
    await DriftSettingsRepository(db).setSetting('locale', 'en');

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(db),
          ...extraOverrides,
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
  }

  testWidgets(
    'Advanced search form inputs, filters, and submission filter patent results accurately',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      // Select Advanced mode and verify structured form appears below search bar.
      await tester.tap(find.byKey(const Key('search_mode_chip_advanced')));
      await tester.pumpAndSettle();
      expect(find.byType(AdvancedSearchPanel), findsOneWidget);

      // Fill Applicant, Inventor, IPC/CPC, Year From/To, Country RU, Status Active, and narrow Search Fields to Title.
      await tester.enterText(
        find.byKey(const Key('advanced_applicant_field')),
        'Технологии анализа',
      );
      await tester.enterText(
        find.byKey(const Key('advanced_inventor_field')),
        'Иванов',
      );
      await tester.enterText(
        find.byKey(const Key('advanced_ipc_field')),
        'G06N 3/08',
      );
      await tester.enterText(
        find.byKey(const Key('advanced_year_from_field')),
        '2022',
      );
      await tester.enterText(
        find.byKey(const Key('advanced_year_to_field')),
        '2024',
      );
      await tester.tap(find.byKey(const Key('advanced_country_RU')));
      await tester.pumpAndSettle();

      // Select Active status from dropdown.
      await tester.tap(find.byKey(const Key('advanced_status_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Active').last);
      await tester.pumpAndSettle();

      // Uncheck Abstract & Claims so only Title is checked.
      await tester.tap(find.byKey(const Key('advanced_field_abstract')));
      await tester.tap(find.byKey(const Key('advanced_field_claims')));
      await tester.pumpAndSettle();

      // Enter main query matching title of RU2798412C1 and submit via panel button.
      final mainTextField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(mainTextField, 'нейронной сети');
      await tester.tap(find.byKey(const Key('advanced_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2798412C1'), findsOneWidget);

      // Re-open filters and reset them, then search for applicant only with empty main query.
      await tester.tap(find.byKey(const Key('advanced_toggle_filters_button')));
      await tester.pumpAndSettle();
      expect(find.byType(AdvancedSearchPanel), findsOneWidget);

      await tester.tap(find.byKey(const Key('advanced_reset_button')));
      await tester.pumpAndSettle();
      await tester.enterText(mainTextField, '');
      await tester.enterText(
        find.byKey(const Key('advanced_applicant_field')),
        'Радиотехника',
      );
      await tester.tap(find.byKey(const Key('advanced_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2751004C1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'By Number mode shows tailored placeholder hint and runs direct number lookup',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      await tester.tap(find.byKey(const Key('search_mode_chip_byNumber')));
      await tester.pumpAndSettle();

      final searchField = tester.widget<AppSearchField>(
        find.byKey(const Key('home_search_field')),
      );
      expect(searchField.hintText, contains('EP3910531A1'));
      expect(searchField.hintText, contains('US11625641B2'));
      expect(searchField.hintText, contains('RU2798412C1'));

      final textField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(textField, 'RU 2798412 C1');
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2798412C1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Patentability mode analyzes idea, renders risk/features/disclaimer/prior-art, navigates to detail, and exports valid PDF',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      final priorArtPatents = <Patent>[
        const Patent(
          id: 'fake:EP3910531A1',
          source: 'epo_ops',
          number: 'EP3910531A1',
          country: 'EP',
          title: 'Distributed neural quantization engine with local index cache',
          abstract:
              'A method for quantizing convolutional neural network weights with inverted index caching.',
          claims:
              '1. A quantization engine with local inverted index caching and semantic ranking.',
          language: 'en',
          status: PatentStatus.active,
          ipc: <String>['G06N3/08'],
          score: 88.0,
        ),
      ];

      await pumpApp(
        tester,
        db,
        extraOverrides: <Override>[
          patentProvidersProvider.overrideWith(
            (ref) async => <PatentProvider>[
              _FakePatentProvider(priorArtPatents),
            ],
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_patentability')));
      await tester.pumpAndSettle();

      expect(find.byType(PatentabilityReportView), findsOneWidget);
      expect(find.byKey(const Key('patentability_idea_field')), findsOneWidget);
      expect(
        find.byKey(const Key('patentability_analyze_button')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('patentability_idea_field')),
        'Neural network weight quantization engine;\n'
        'Quantum cryptographic telemetry unit.',
      );
      await tester.tap(find.byKey(const Key('patentability_analyze_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      // Verify risk badge (Medium Risk: 1 of 2 features covered), overlap score, disclaimer, feature table, prior art, recommendations.
      expect(find.byKey(const Key('patentability_risk_badge')), findsOneWidget);
      expect(find.text('Medium Risk'), findsOneWidget);
      expect(
        find.byKey(const Key('patentability_overlap_score')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('patentability_disclaimer_banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('NOT LEGAL ADVICE'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('patentability_feature_table')),
        findsOneWidget,
      );
      expect(find.text('Covered'), findsOneWidget);
      expect(find.text('Novel'), findsOneWidget);
      expect(
        find.byKey(const Key('patentability_prior_art_list')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('patentability_recommendations')),
        findsOneWidget,
      );

      // Export PDF via path dialog and verify %PDF- header written to disk.
      final tempDir = Directory.systemTemp.createTempSync('pat_report_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final pdfFilePath = p.join(tempDir.path, 'patentability_test.pdf');

      final exportBtn =
          find.byKey(const Key('patentability_export_pdf_button'));
      await tester.ensureVisible(exportBtn);
      await tester.tap(exportBtn);
      await tester.pump();

      final pathInput = find.byKey(const Key('patentability_pdf_path_input'));
      for (var i = 0; i < 50 && pathInput.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(pathInput, findsOneWidget);
      await tester.enterText(pathInput, pdfFilePath);
      await tester.tap(find.text('Export PDF').last);
      await tester.pump();

      final savedBanner = find.byKey(const Key('patentability_pdf_saved_banner'));
      for (var i = 0; i < 50 && savedBanner.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      final exportedFile = File(pdfFilePath);
      expect(exportedFile.existsSync(), isTrue);
      final bytes = exportedFile.readAsBytesSync();
      expect(bytes.length, greaterThan(100));
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(savedBanner, findsOneWidget);

      // Clicking prior-art patent opens /patent/:number detail screen.
      final priorArtTile =
          find.byKey(const Key('patentability_prior_art_EP3910531A1'));
      await tester.ensureVisible(priorArtTile);
      await tester.tap(priorArtTile);
      await tester.pump();
      for (var i = 0;
          i < 50 && find.byType(PatentDetailScreen).evaluate().isEmpty;
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(PatentDetailScreen), findsOneWidget);
      expect(find.text('EP3910531A1'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Copyright mode searches bundled Rospatent software CSV + literature providers and renders CopyrightWorkCard',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final launcher = _FakeExternalUrlLauncher();

      final csvContent = await rootBundle.loadString(
        kRospatentSoftwareSampleAssetPath,
        cache: false,
      );
      final rospatentSoftware = RospatentSoftwareProvider.fromCsv(csvContent);

      final fakeCrossRef = _FakeCopyrightProvider(
        id: CrossRefCopyrightProvider.providerId,
        works: <CopyrightWork>[
          CopyrightWork(
            id: 'crossref:10.1000/patent-nlp',
            source: CrossRefCopyrightProvider.providerId,
            title: 'Patentability Retrieval Using Neural Indexes',
            authors: const <String>['Alice Researcher', 'Bob Engineer'],
            publisher: 'Journal of IP Informatics',
            publishedDate: DateTime.utc(2024, 5, 10),
            doi: '10.1000/patent-nlp',
            type: CopyrightWorkType.article,
            abstractText:
                'We evaluate semantic patentability ranking across multilingual corpora.',
            url: 'https://doi.org/10.1000/patent-nlp',
          ),
        ],
      );

      final fakeOpenLibrary = _FakeCopyrightProvider(
        id: OpenLibraryCopyrightProvider.providerId,
        works: <CopyrightWork>[
          CopyrightWork(
            id: 'openlibrary:/works/OL1W',
            source: OpenLibraryCopyrightProvider.providerId,
            title: 'Patentability Handbook for Software Systems',
            authors: const <String>['Clara Author'],
            publisher: 'Tech Press',
            publishedDate: DateTime.utc(2023),
            isbn: '9780123456789',
            type: CopyrightWorkType.book,
            abstractText: 'Comprehensive reference on prior art and copyright.',
            url: 'https://openlibrary.org/works/OL1W',
          ),
        ],
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: <Override>[
          externalUrlLauncherProvider.overrideWithValue(launcher),
          copyrightSearchServiceProvider.overrideWith(
            (ref) async => FederatedCopyrightSearchService(
              <CopyrightProvider>[
                rospatentSoftware,
                fakeCrossRef,
                fakeOpenLibrary,
              ],
            ),
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_copyright')));
      await tester.pumpAndSettle();

      final textField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(textField, 'Patentability');
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(CopyrightResultsList), findsOneWidget);
      expect(
        find.byKey(const Key('copyright_status_banner')),
        findsOneWidget,
      );
      expect(find.text('Mixed Status'), findsOneWidget);
      expect(find.byType(CopyrightWorkCard), findsNWidgets(3));

      // Verify work type badges (Software from bundled CSV, Article from CrossRef, Book from OpenLibrary).
      expect(find.text('Software'), findsOneWidget);
      expect(find.text('Article'), findsOneWidget);
      expect(find.text('Book'), findsOneWidget);

      // Verify authors, publishers, DOI, ISBN, and registration number from bundled CSV.
      expect(find.text('Offline Neural Patentability Checker'), findsOneWidget);
      expect(find.text('Sokolov D.A.'), findsOneWidget);
      expect(find.text('Reg. No. 2024610789'), findsOneWidget);

      expect(find.text('Alice Researcher, Bob Engineer'), findsOneWidget);
      expect(find.text('DOI: 10.1000/patent-nlp'), findsOneWidget);
      expect(find.text('ISBN: 9780123456789'), findsOneWidget);

      // Verify Open URL action triggers external launcher.
      await tester.tap(
        find.byKey(const Key('copyright_open_url_crossref:10.1000/patent-nlp')),
      );
      await tester.pumpAndSettle();
      expect(launcher.launchedUrls, <String>[
        'https://doi.org/10.1000/patent-nlp',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Patentability renders Low and High risk badges',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      final priorArt = <Patent>[
        const Patent(
          id: 'fake:US11625641B2',
          source: 'uspto',
          number: 'US11625641B2',
          country: 'US',
          title: 'Neural network weight quantization engine',
          abstract: 'Quantizing convolutional neural network weights.',
          language: 'en',
          status: PatentStatus.active,
          score: 92.0,
        ),
      ];

      await pumpApp(
        tester,
        db,
        extraOverrides: <Override>[
          patentProvidersProvider.overrideWith(
            (ref) async => <PatentProvider>[_FakePatentProvider(priorArt)],
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_patentability')));
      await tester.pumpAndSettle();

      // Low risk: completely novel features.
      await tester.enterText(
        find.byKey(const Key('patentability_idea_field')),
        'Cryogenic superconductor turbine;\nMagnetic plasma containment ring.',
      );
      await tester.tap(find.byKey(const Key('patentability_analyze_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('Low Risk'), findsOneWidget);

      // High risk: feature completely covered by US11625641B2.
      await tester.enterText(
        find.byKey(const Key('patentability_idea_field')),
        'Neural network weight quantization engine.',
      );
      await tester.tap(find.byKey(const Key('patentability_analyze_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.text('High Risk'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'CopyrightWorkCard renders Database badge and registration number from bundled CSV',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));

      final csvContent =
          File('assets/data/rospatent_software_sample.csv').readAsStringSync();
      final rospatentSoftware = RospatentSoftwareProvider.fromCsv(csvContent);
      final dbWorks = await rospatentSoftware.search('2023620456');

      expect(dbWorks, hasLength(1));
      expect(dbWorks.first.type, CopyrightWorkType.database);

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: AppTheme.light(),
          home: Scaffold(
            body: CopyrightWorkCard(work: dbWorks.first),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Database'), findsOneWidget);
      expect(find.text('Reg. No. 2023620456'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Copyright status banner renders in EN and RU even when 0 works are found, and displays mixed/open/public domain status',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      final emptyProvider = _FakeCopyrightProvider(
        id: 'empty_copy',
        works: const <CopyrightWork>[],
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: <Override>[
          copyrightSearchServiceProvider.overrideWith(
            (ref) async => FederatedCopyrightSearchService(
              <CopyrightProvider>[emptyProvider],
            ),
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_copyright')));
      await tester.pumpAndSettle();

      final textField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.enterText(textField, 'nonexistent work');
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(CopyrightResultsList), findsOneWidget);
      expect(
        find.byKey(const Key('copyright_status_banner')),
        findsOneWidget,
      );
      expect(find.text('No Copyright Found'), findsOneWidget);
      expect(find.byType(EmptyState), findsOneWidget);

      // Verify mixed status & Russian localization directly on CopyrightResultsList.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: Scaffold(
              body: CopyrightResultsList(
                activeQuery: 'open dataset',
                result: CopyrightSearchResult(
                  items: <CopyrightWork>[
                    CopyrightWork(
                      id: 'w1',
                      source: CrossRefCopyrightProvider.providerId,
                      title: 'Open Dataset Paper',
                      license: 'CC-BY-4.0',
                      publishedDate: DateTime.utc(2024, 1, 1),
                      type: CopyrightWorkType.article,
                    ),
                    CopyrightWork(
                      id: 'w2',
                      source: OpenLibraryCopyrightProvider.providerId,
                      title: 'Classic Treatise',
                      publishedDate: DateTime.utc(1920, 1, 1),
                      type: CopyrightWorkType.book,
                    ),
                  ],
                  succeededProviders: const <String>['crossref', 'openlibrary'],
                ),
                onResetSearch: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('copyright_status_banner')),
        findsOneWidget,
      );
      expect(find.text('Смешанный статус'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Smooth mode switching animates ModeChip, AnimatedSize, and AnimatedSwitcher across all 5 modes without FocusNode or layout errors',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      // Focus the main search field before switching modes to verify FocusNode stability.
      final textField = find.descendant(
        of: find.byKey(const Key('home_search_field')),
        matching: find.byType(TextField),
      );
      await tester.tap(textField);
      await tester.enterText(textField, 'solid electrolyte');
      await tester.pump();

      // Verify ModeChip uses 180ms easeOutCubic AnimatedContainer.
      final modeChipContainer = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.byKey(const Key('search_mode_chip_standard')),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(modeChipContainer.duration, const Duration(milliseconds: 180));
      expect(modeChipContainer.curve, Curves.easeOutCubic);

      // Verify HomeScreen has AnimatedSize (240ms, easeOutCubic).
      final animatedSizes = tester
          .widgetList<AnimatedSize>(find.byType(AnimatedSize))
          .where((w) => w.duration == const Duration(milliseconds: 240));
      expect(animatedSizes, isNotEmpty);
      expect(animatedSizes.first.curve, Curves.easeOutCubic);

      // Switch Standard -> Advanced -> Patentability -> By Number -> Copyright -> Standard
      // pumping mid-transition to exercise AnimatedSwitcher FadeTransition + SlideTransition.
      await tester.tap(find.byKey(const Key('search_mode_chip_advanced')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FadeTransition), findsWidgets);
      expect(find.byType(SlideTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.byType(AdvancedSearchPanel), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_mode_chip_patentability')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(FadeTransition), findsWidgets);
      expect(find.byType(SlideTransition), findsWidgets);
      await tester.pumpAndSettle();
      expect(find.byType(PatentabilityReportView), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_mode_chip_byNumber')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.byType(PatentabilityReportView), findsNothing);
      expect(
        tester
            .widget<AppSearchField>(find.byKey(const Key('home_search_field')))
            .hintText,
        contains('EP3910531A1'),
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_copyright')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AppSearchField>(find.byKey(const Key('home_search_field')))
            .hintText,
        contains('DOI'),
      );

      await tester.tap(find.byKey(const Key('search_mode_chip_standard')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.byType(AdvancedSearchPanel), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
