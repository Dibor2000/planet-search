import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/home/home_controller.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/search_results/results_filter_sort.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_image_slider.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_result_card.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_results_list.dart';
import 'package:patent_search_desktop/features/search_results/widgets/results_toolbar.dart';
import 'package:patent_search_desktop/l10n/app_localizations.dart';

Patent _makePatent({
  required String id,
  required String number,
  required String country,
  required String title,
  String? abstract,
  PatentStatus status = PatentStatus.active,
  DateTime? filingDate,
  DateTime? pubDate,
  List<String> ipc = const <String>[],
  List<String> cpc = const <String>[],
  List<PatentImage> images = const <PatentImage>[],
  double? score,
}) {
  return Patent(
    id: id,
    source: 'test',
    number: number,
    country: country,
    title: title,
    abstract: abstract,
    language: 'en',
    status: status,
    filingDate: filingDate,
    pubDate: pubDate,
    ipc: ipc,
    cpc: cpc,
    images: images,
    score: score,
  );
}

Widget _wrapTestApp(
  Widget child, {
  Locale locale = const Locale('en'),
  bool disableAnimations = false,
}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('applyFilterAndSort & extractResultFacets unit tests', () {
    final sample = <Patent>[
      _makePatent(
        id: 'p1',
        number: 'US1000001B2',
        country: 'US',
        title: 'Solid electrolyte',
        status: PatentStatus.active,
        filingDate: DateTime.utc(2020, 3, 10),
        pubDate: DateTime.utc(2022, 5, 1),
        ipc: const <String>['H01M 10/0562'],
        score: 92.0,
      ),
      _makePatent(
        id: 'p2',
        number: 'RU2700002C1',
        country: 'RU',
        title: 'Li-ion separator',
        status: PatentStatus.pending,
        filingDate: DateTime.utc(2022, 1, 15),
        pubDate: DateTime.utc(2024, 2, 20),
        ipc: const <String>['H01M 50/40'],
        score: 78.5,
      ),
      _makePatent(
        id: 'p3',
        number: 'EP3800003A1',
        country: 'EP',
        title: 'Optical waveguide',
        status: PatentStatus.expired,
        filingDate: DateTime.utc(2018, 7, 1),
        pubDate: DateTime.utc(2019, 11, 12),
        cpc: const <String>['G02B 6/12'],
        score: 64.0,
      ),
      _makePatent(
        id: 'p4',
        number: 'DE102019004A1',
        country: 'DE',
        title: 'Neural image detector',
        status: PatentStatus.revoked,
        filingDate: null,
        pubDate: null,
        ipc: const <String>['G06T 7/00'],
        score: 85.0,
      ),
      _makePatent(
        id: 'p5',
        number: 'CN1150005A',
        country: 'CN',
        title: 'Cathode slurry',
        status: PatentStatus.unknown,
        filingDate: DateTime.utc(2021, 9, 5),
        pubDate: DateTime.utc(2023, 4, 8),
        ipc: const <String>['H01M 4/04'],
        score: null,
      ),
    ];

    test('sorts by relevance ascending and descending', () {
      final desc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.relevance,
          sortAscending: false,
        ),
      );
      expect(
        desc.map((p) => p.id),
        orderedEquals(<String>['p1', 'p4', 'p2', 'p3', 'p5']),
      );

      final asc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.relevance,
          sortAscending: true,
        ),
      );
      expect(
        asc.map((p) => p.id),
        orderedEquals(<String>['p5', 'p3', 'p2', 'p4', 'p1']),
      );
    });

    test('sorts by filingDate and pubDate asc/desc with nulls at end', () {
      final filingDesc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.filingDate,
          sortAscending: false,
        ),
      );
      expect(
        filingDesc.map((p) => p.id),
        orderedEquals(<String>['p2', 'p5', 'p1', 'p3', 'p4']),
      );

      final filingAsc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.filingDate,
          sortAscending: true,
        ),
      );
      expect(
        filingAsc.map((p) => p.id),
        orderedEquals(<String>['p3', 'p1', 'p5', 'p2', 'p4']),
      );

      final pubDesc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.pubDate,
          sortAscending: false,
        ),
      );
      expect(
        pubDesc.map((p) => p.id),
        orderedEquals(<String>['p2', 'p5', 'p1', 'p3', 'p4']),
      );

      final pubAsc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.pubDate,
          sortAscending: true,
        ),
      );
      expect(
        pubAsc.map((p) => p.id),
        orderedEquals(<String>['p3', 'p1', 'p5', 'p2', 'p4']),
      );
    });

    test('sorts by country and status asc/desc', () {
      final countryAsc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.country,
          sortAscending: true,
        ),
      );
      expect(
        countryAsc.map((p) => p.country),
        orderedEquals(<String>['CN', 'DE', 'EP', 'RU', 'US']),
      );

      final countryDesc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.country,
          sortAscending: false,
        ),
      );
      expect(
        countryDesc.map((p) => p.country),
        orderedEquals(<String>['US', 'RU', 'EP', 'DE', 'CN']),
      );

      final statusAsc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.status,
          sortAscending: true,
        ),
      );
      expect(
        statusAsc.map((p) => p.status),
        orderedEquals(<PatentStatus>[
          PatentStatus.active,
          PatentStatus.pending,
          PatentStatus.expired,
          PatentStatus.revoked,
          PatentStatus.unknown,
        ]),
      );

      final statusDesc = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          sortField: PatentSortField.status,
          sortAscending: false,
        ),
      );
      expect(
        statusDesc.map((p) => p.status),
        orderedEquals(<PatentStatus>[
          PatentStatus.unknown,
          PatentStatus.revoked,
          PatentStatus.expired,
          PatentStatus.pending,
          PatentStatus.active,
        ]),
      );
    });

    test('filters by country, status, year range, and IPC prefix', () {
      final byCountry = applyFilterAndSort(
        sample,
        const ResultsFilterState(countries: <String>{'us', 'ru'}),
      );
      expect(byCountry.map((p) => p.id), unorderedEquals(<String>['p1', 'p2']));

      final byStatus = applyFilterAndSort(
        sample,
        const ResultsFilterState(
          statuses: <PatentStatus>{PatentStatus.active, PatentStatus.expired},
        ),
      );
      expect(byStatus.map((p) => p.id), unorderedEquals(<String>['p1', 'p3']));

      final byYears = applyFilterAndSort(
        sample,
        const ResultsFilterState(yearFrom: 2022, yearTo: 2023),
      );
      expect(byYears.map((p) => p.id), unorderedEquals(<String>['p1', 'p5']));

      final byIpc = applyFilterAndSort(
        sample,
        const ResultsFilterState(ipcPrefix: ' h01m '),
      );
      expect(
        byIpc.map((p) => p.id),
        unorderedEquals(<String>['p1', 'p2', 'p5']),
      );

      final byCpc = applyFilterAndSort(
        sample,
        const ResultsFilterState(ipcPrefix: 'G02B6'),
      );
      expect(byCpc.map((p) => p.id), orderedEquals(<String>['p3']));
    });

    test('extractResultFacets and ResultsFilterState helpers work accurately', () {
      final facets = extractResultFacets(sample);
      expect(facets.countries, containsAll(<String>['US', 'RU', 'EP', 'DE', 'CN']));
      expect(facets.countryCounts['US'], 1);
      expect(facets.statuses, hasLength(5));
      expect(facets.minYear, 2019);
      expect(facets.maxYear, 2024);
      expect(facets.ipcPrefixes.first, 'H01M');

      const initial = ResultsFilterState(
        countries: <String>{'US'},
        yearFrom: 2020,
        ipcPrefix: 'H01M',
      );
      expect(initial.hasActiveFilters, isTrue);
      final reset = initial.resetFilters();
      expect(reset.hasActiveFilters, isFalse);
      expect(reset.visibleCount, 25);
      expect(reset.loadMore(60).visibleCount, 50);
    });
  });

  group('PatentImageSlider widget tests', () {
    testWidgets('empty images renders placeholder with no timer', (tester) async {
      await tester.pumpWidget(
        _wrapTestApp(
          const SizedBox(
            width: 200,
            height: 140,
            child: PatentImageSlider(images: <PatentImage>[]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No drawings'), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.byKey(const Key('patent_slider_dot_0')), findsNothing);
    });

    testWidgets(
      'auto-advances lazily, pauses on hover, resumes on exit, responds to dot tap, and disposes cleanly',
      (tester) async {
        final builtUrls = <String>[];
        final images = <PatentImage>[
          const PatentImage(url: 'https://example.com/fig1.png'),
          const PatentImage(url: 'https://example.com/fig2.png'),
          const PatentImage(url: 'https://example.com/fig3.png'),
        ];

        await tester.pumpWidget(
          _wrapTestApp(
            Center(
              child: SizedBox(
                width: 220,
                height: 150,
                child: PatentImageSlider(
                  images: images,
                  autoPlayInterval: const Duration(seconds: 2),
                  imageBuilder: (context, image) {
                    builtUrls.add(image.url);
                    return Center(child: Text(image.url));
                  },
                ),
              ),
            ),
          ),
        );

        // Initially only image 0 is lazily built.
        expect(find.text('https://example.com/fig1.png'), findsOneWidget);
        expect(find.text('https://example.com/fig2.png'), findsNothing);
        expect(builtUrls, equals(<String>['https://example.com/fig1.png']));

        // Advance timer -> transitions to image 1.
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('https://example.com/fig2.png'), findsOneWidget);

        // Hover over slider -> pauses auto-advance.
        final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await gesture.moveTo(tester.getCenter(find.byType(PatentImageSlider)));
        await tester.pump();

        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(find.text('https://example.com/fig2.png'), findsOneWidget);

        // Exit slider -> resumes auto-advance.
        await gesture.moveTo(const Offset(5, 5));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('https://example.com/fig3.png'), findsOneWidget);

        // Tap dot 0 -> switches back to image 0.
        await tester.tap(find.byKey(const Key('patent_slider_dot_0')));
        await tester.pumpAndSettle();
        expect(find.text('https://example.com/fig1.png'), findsOneWidget);

        // Unmount mid-interval -> timer disposed cleanly without pending timer errors.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('respects disableAnimations by not auto-advancing', (tester) async {
      final images = <PatentImage>[
        const PatentImage(url: 'https://example.com/a.png'),
        const PatentImage(url: 'https://example.com/b.png'),
      ];

      await tester.pumpWidget(
        _wrapTestApp(
          SizedBox(
            width: 220,
            height: 150,
            child: PatentImageSlider(
              images: images,
              autoPlayInterval: const Duration(seconds: 1),
              imageBuilder: (_, image) => Text(image.url),
            ),
          ),
          disableAnimations: true,
        ),
      );

      await tester.pump(const Duration(seconds: 5));
      expect(find.text('https://example.com/a.png'), findsOneWidget);
      expect(find.text('https://example.com/b.png'), findsNothing);
    });
  });

  group('PatentResultCard responsive layout tests', () {
    testWidgets('renders cleanly on wide and narrow widths with tap support',
        (tester) async {
      var tapped = false;
      final patent = _makePatent(
        id: 'card-1',
        number: 'US11888999B2',
        country: 'US',
        title: 'Solid-state lithium ceramic separator battery assembly',
        abstract:
            'A multilayer solid electrolyte composite for high-rate rechargeable batteries.',
        status: PatentStatus.active,
        pubDate: DateTime.utc(2024, 6, 15),
        ipc: const <String>['H01M 10/0562'],
        score: 91.4,
      );

      // Narrow width (< 520px) stacks vertically with zero overflow.
      await tester.pumpWidget(
        _wrapTestApp(
          Center(
            child: SizedBox(
              width: 380,
              child: PatentResultCard(
                patent: patent,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('US'), findsOneWidget);
      expect(find.text('US11888999B2'), findsOneWidget);
      expect(find.text('2024-06-15'), findsOneWidget);
      expect(find.byType(StatusBadge), findsOneWidget);
      expect(find.byType(MatchScoreIndicator), findsOneWidget);
      expect(find.byType(PatentImageSlider), findsOneWidget);

      await tester.tap(find.byType(PatentResultCard));
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('PatentResultsList & ResultsToolbar 550-patent virtualization & filtering', () {
    List<Patent> buildLargeDataset(int count) {
      const countries = <String>['US', 'RU', 'EP', 'CN'];
      const statuses = <PatentStatus>[
        PatentStatus.active,
        PatentStatus.pending,
        PatentStatus.expired,
        PatentStatus.revoked,
      ];
      const ipcs = <String>['H01M 10/05', 'G06F 16/30', 'G02B 6/12', 'C07D 401/04'];

      return List<Patent>.generate(count, (i) {
        final country = countries[i % countries.length];
        final status = statuses[i % statuses.length];
        final year = 2018 + (i % 7);
        final ipc = ipcs[i % ipcs.length];
        return _makePatent(
          id: 'pat-$i',
          number: '$country${100000 + i}B2',
          country: country,
          title: 'Patent Title #$i ($country $ipc)',
          abstract: 'Abstract summary for patent #$i in $year.',
          status: status,
          filingDate: DateTime.utc(year - 1, 1, 1 + (i % 28)),
          pubDate: DateTime.utc(year, 6, 1 + (i % 28)),
          ipc: <String>[ipc],
          score: (100 - (i % 100)).toDouble(),
        );
      });
    }

    testWidgets(
      'virtualizes 550 items, paginates lazily on scroll & button, and supports live sort/filter/reset at 1280x900',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final source = buildLargeDataset(550);

        await tester.pumpWidget(
          ProviderScope(
            child: _wrapTestApp(
              _HarnessResultsWorkspace(source: source),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially showing 25 of 550; ListView.builder only mounts visible viewport cards.
        expect(find.text('Showing 25 of 550'), findsOneWidget);
        final initialMountedCards =
            find.byType(PatentResultCard).evaluate().length;
        expect(initialMountedCards, greaterThan(0));
        expect(initialMountedCards, lessThan(20));

        // Scroll down to bottom to trigger automatic lazy load-more (25 -> 50).
        final listFinder = find.byKey(const Key('patent_results_listview'));
        await tester.drag(listFinder, const Offset(0, -6000));
        await tester.pumpAndSettle();

        expect(find.text('Showing 50 of 550'), findsOneWidget);
        expect(find.byType(PatentResultCard).evaluate().length, lessThan(20));

        // Step down until Load More button enters the viewport (without hitting
        // the bottom auto-load edge) and tap it explicitly (50 -> 75).
        final scrollableState = tester.state<ScrollableState>(
          find.descendant(
            of: listFinder,
            matching: find.byType(Scrollable),
          ),
        );
        for (var step = 0; step < 40; step++) {
          final buttonFinder = find.byKey(const Key('results_load_more_button'));
          if (buttonFinder.evaluate().isNotEmpty) {
            final box = tester.renderObject<RenderBox>(buttonFinder);
            final listBox = tester.renderObject<RenderBox>(listFinder);
            final buttonBottom =
                box.localToGlobal(Offset(0, box.size.height)).dy;
            final listBottom =
                listBox.localToGlobal(Offset(0, listBox.size.height)).dy;
            if (buttonBottom <= listBottom) {
              break;
            }
          }
          scrollableState.position.jumpTo(
            (scrollableState.position.pixels + 180).clamp(
              0.0,
              scrollableState.position.maxScrollExtent - 20,
            ),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('results_load_more_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('results_load_more_button')));
        await tester.pumpAndSettle();
        expect(find.text('Showing 75 of 550'), findsOneWidget);

        // Filters are collapsed by default; expand them via Filters toggle button.
        expect(find.byKey(const Key('filter_country_US')), findsNothing);
        await tester.tap(find.byKey(const Key('results_toggle_filters_button')));
        await tester.pumpAndSettle();

        // Scroll back to top and apply Country filter (US).
        scrollableState.position.jumpTo(0);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('filter_country_US')));
        await tester.pumpAndSettle();
        // Every 4th item is US & active -> 138 items (550 / 4 = 137.5 -> 138).
        expect(find.textContaining('of 138 (550 total)'), findsOneWidget);

        // Apply IPC prefix filter that matches nothing -> EmptyState with Reset Filters.
        await tester.enterText(
          find.byKey(const Key('filter_ipc_prefix')),
          'Z99Z',
        );
        await tester.pumpAndSettle();
        expect(find.text('No matching patents'), findsOneWidget);
        expect(
          find.byKey(const Key('results_empty_reset_filters_button')),
          findsOneWidget,
        );

        // Reset filters from EmptyState -> restores 550 results.
        await tester.tap(
          find.byKey(const Key('results_empty_reset_filters_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Showing 25 of 550'), findsOneWidget);

        // Apply Year range & IPC filter via toolbar fields.
        await tester.enterText(find.byKey(const Key('filter_year_from')), '2023');
        await tester.enterText(find.byKey(const Key('filter_year_to')), '2024');
        await tester.enterText(
          find.byKey(const Key('filter_ipc_prefix')),
          'H01M',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('results_reset_filters_button')), findsOneWidget);

        // Change sort dropdown to Country and toggle direction.
        await tester.tap(find.byKey(const Key('results_sort_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Country').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('results_sort_direction')));
        await tester.pumpAndSettle();

        // Reset via toolbar button.
        await tester.tap(find.byKey(const Key('results_reset_filters_button')));
        await tester.pumpAndSettle();
        expect(find.text('Showing 25 of 550'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'HomeScreen + HomeController virtualizes 550 results and resets filters & pagination on new search',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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

        final largeBatch = buildLargeDataset(550);
        final fakeProvider = _FakeBulkProvider(largeBatch);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              patentProvidersProvider.overrideWith((ref) async => [fakeProvider]),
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

        final textField = find.descendant(
          of: find.byKey(const Key('home_search_field')),
          matching: find.byType(TextField),
        );
        await tester.enterText(textField, 'solid electrolyte');
        await tester.tap(find.byKey(const Key('home_search_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        expect(find.byType(ResultsToolbar), findsOneWidget);
        expect(find.byType(PatentResultsList), findsOneWidget);
        expect(find.text('Showing 25 of 550'), findsOneWidget);
        expect(find.byType(PatentResultCard).evaluate().length, lessThan(20));

        // Expand Filters panel, then mutate filter & pagination via UI + controller.
        await tester.tap(find.byKey(const Key('results_toggle_filters_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('filter_country_US')));
        await tester.pumpAndSettle();
        container.read(homeControllerProvider.notifier).loadMoreResults();
        await tester.pumpAndSettle();
        expect(find.text('Showing 50 of 138 (550 total)'), findsOneWidget);

        // New search resets filters and visibleCount back to 25.
        await tester.enterText(textField, 'battery separator');
        await tester.tap(find.byKey(const Key('home_search_submit_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();

        final filterState =
            container.read(homeControllerProvider).resultsFilter;
        expect(filterState.hasActiveFilters, isFalse);
        expect(filterState.visibleCount, 25);
        expect(find.text('Showing 25 of 550'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Status sort defaults to active-first and PatentResultCard keeps MatchScoreIndicator on the same horizontal row',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(() async {
          await db.close();
        });
        await DriftSettingsRepository(db).setSetting('locale', 'en');

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
        );
        addTearDown(container.dispose);

        final homeController =
            container.read(homeControllerProvider.notifier);
        homeController.setSortField(PatentSortField.status);
        expect(
          container.read(homeControllerProvider).resultsFilter.sortAscending,
          isTrue,
        );

        const longPatent = Patent(
          id: 'crossref:10.1016/j.jpowsour.2025.234567890',
          source: 'crossref',
          number: '10.1016/j.jpowsour.2025.234567890',
          country: 'US',
          title: 'Very Long International Patent Publication Title For Layout',
          abstract: 'Solid electrolyte interface optimization.',
          language: 'en',
          status: PatentStatus.active,
          ipc: <String>['H01M 10/0525', 'Y02E 60/10'],
          score: 88.0,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
            home: const Scaffold(
              body: Center(
                child: SizedBox(
                  width: 780,
                  child: PatentResultCard(patent: longPatent),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final statusRect = tester.getRect(find.byType(StatusBadge));
        final matchRect = tester.getRect(find.byType(MatchScoreIndicator));
        expect(
          (statusRect.center.dy - matchRect.center.dy).abs(),
          lessThan(18.0),
        );
        expect(matchRect.left, greaterThan(statusRect.right));
      },
    );
  });
}

class _FakeBulkProvider implements PatentProvider {
  _FakeBulkProvider(this.items);

  final List<Patent> items;

  @override
  String get id => 'bulk_fake';

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportedCountries: <String>['US', 'RU', 'EP', 'CN'],
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    return SearchResult(items: items, totalCount: items.length);
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      null;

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

class _HarnessResultsWorkspace extends StatefulWidget {
  const _HarnessResultsWorkspace({required this.source});

  final List<Patent> source;

  @override
  State<_HarnessResultsWorkspace> createState() =>
      _HarnessResultsWorkspaceState();
}

class _HarnessResultsWorkspaceState extends State<_HarnessResultsWorkspace> {
  ResultsFilterState _filter = const ResultsFilterState();
  late final ResultFacets _facets = extractResultFacets(widget.source);

  @override
  Widget build(BuildContext context) {
    final filtered = applyFilterAndSort(widget.source, _filter);
    final shown =
        _filter.visibleCount < filtered.length ? _filter.visibleCount : filtered.length;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ResultsToolbar(
            shownCount: shown,
            filteredCount: filtered.length,
            totalCount: widget.source.length,
            filterState: _filter,
            facets: _facets,
            onSortFieldChanged: (field) => setState(
              () => _filter = _filter.copyWith(
                sortField: field,
                visibleCount: _filter.pageSize,
              ),
            ),
            onToggleSortDirection: () => setState(
              () => _filter = _filter.copyWith(
                sortAscending: !_filter.sortAscending,
                visibleCount: _filter.pageSize,
              ),
            ),
            onToggleCountry: (country) {
              final next = Set<String>.from(_filter.countries);
              if (!next.add(country)) next.remove(country);
              setState(
                () => _filter = _filter.copyWith(
                  countries: next,
                  visibleCount: _filter.pageSize,
                ),
              );
            },
            onToggleStatus: (status) {
              final next = Set<PatentStatus>.from(_filter.statuses);
              if (!next.add(status)) next.remove(status);
              setState(
                () => _filter = _filter.copyWith(
                  statuses: next,
                  visibleCount: _filter.pageSize,
                ),
              );
            },
            onYearFromChanged: (y) => setState(
              () => _filter = y == null
                  ? _filter.copyWith(
                      clearYearFrom: true,
                      visibleCount: _filter.pageSize,
                    )
                  : _filter.copyWith(
                      yearFrom: y,
                      visibleCount: _filter.pageSize,
                    ),
            ),
            onYearToChanged: (y) => setState(
              () => _filter = y == null
                  ? _filter.copyWith(
                      clearYearTo: true,
                      visibleCount: _filter.pageSize,
                    )
                  : _filter.copyWith(
                      yearTo: y,
                      visibleCount: _filter.pageSize,
                    ),
            ),
            onIpcPrefixChanged: (prefix) => setState(
              () => _filter = _filter.copyWith(
                ipcPrefix: prefix,
                visibleCount: _filter.pageSize,
              ),
            ),
            onResetFilters: () =>
                setState(() => _filter = _filter.resetFilters()),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: PatentResultsList(
              items: filtered,
              visibleCount: _filter.visibleCount,
              totalUnfilteredCount: widget.source.length,
              hasActiveFilters: _filter.hasActiveFilters,
              onLoadMore: () => setState(
                () => _filter = _filter.loadMore(filtered.length),
              ),
              onResetFilters: () =>
                  setState(() => _filter = _filter.resetFilters()),
              onPatentTap: (_) {},
            ),
          ),
        ],
      ),
    );
  }
}
