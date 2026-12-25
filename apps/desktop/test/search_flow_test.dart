import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/app/theme_controller.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/home/widgets/search_progress_view.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_result_card.dart';
import 'package:patent_search_desktop/features/settings/settings_controller.dart';
import 'package:patent_search_desktop/l10n/app_localizations_en.dart';
import 'package:patent_search_desktop/l10n/app_localizations_ru.dart';

class _ControlledFakeProvider implements PatentProvider {
  _ControlledFakeProvider({
    required this.id,
    required this.onSearch,
  });

  @override
  final String id;

  final Future<SearchResult> Function(
    SearchQuery query,
    CancellationToken? cancelToken,
  ) onSearch;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportedCountries: <String>['US', 'EP', 'RU'],
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) =>
      onSearch(query, cancelToken);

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

Patent _samplePatent({
  required String id,
  required String number,
  required String country,
  required String title,
  String? abstract,
  PatentStatus status = PatentStatus.active,
  DateTime? pubDate,
}) {
  return Patent(
    id: id,
    source: 'fake',
    number: number,
    country: country,
    title: title,
    abstract: abstract,
    language: 'en',
    status: status,
    pubDate: pubDate ?? DateTime.utc(2025, 1, 15),
  );
}

void main() {
  Future<void> configureViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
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
    bool switchToEnglish = true,
  }) async {
    if (switchToEnglish) {
      await DriftSettingsRepository(db).setSetting('locale', 'en');
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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

  Future<void> enterAndSubmitQuery(WidgetTester tester, String query) async {
    final searchField = find.byKey(const Key('home_search_field'));
    final textField = find.descendant(
      of: searchField,
      matching: find.byType(TextField),
    );
    await tester.enterText(textField, query);
    await tester.tap(find.byKey(const Key('home_search_submit_button')));
  }

  test('All SearchStage enum values have distinct RU and EN labels', () {
    final en = AppLocalizationsEn();
    final ru = AppLocalizationsRu();
    for (final stage in SearchStage.values) {
      final enLabel = SearchProgressView.localizedStageLabel(en, stage);
      final ruLabel = SearchProgressView.localizedStageLabel(ru, stage);
      expect(enLabel, isNotEmpty);
      expect(ruLabel, isNotEmpty);
      expect(enLabel, isNot(equals(ruLabel)));
    }
  });

  testWidgets(
    'Search bar transitions to top on submit and streams SearchStage labels in EN and RU',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);

      Completer<SearchResult> gate = Completer<SearchResult>();
      final fakeProvider = _ControlledFakeProvider(
        id: 'fake_provider',
        onSearch: (query, cancelToken) => gate.future,
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith((ref) async => [fakeProvider]),
        ],
      );

      // Idle centered hero state.
      final initialBarY =
          tester.getTopLeft(find.byKey(const Key('home_search_field'))).dy;
      expect(find.text('Workspace is ready'), findsOneWidget);
      expect(find.byType(SearchProgressView), findsNothing);

      // Submit English query; hold provider in flight to observe progress stage.
      await enterAndSubmitQuery(tester, 'solid electrolyte battery');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(SearchProgressView), findsOneWidget);
      expect(find.text('Searching exact matches...'), findsOneWidget);
      expect(find.byKey(const Key('search_cancel_button')), findsOneWidget);
      expect(find.byType(PatentCardSkeleton), findsNWidgets(3));
      // Predicted IPC chips from bundled ipc_cpc_index.json should appear.
      expect(find.text('Predicted IPC/CPC'), findsOneWidget);
      expect(find.byKey(const Key('predicted_ipc_H01M')), findsOneWidget);

      final activeBarY =
          tester.getTopLeft(find.byKey(const Key('home_search_field'))).dy;
      expect(activeBarY, lessThan(initialBarY));

      // Complete search so we can switch to RU cleanly.
      gate.complete(
        SearchResult(
          items: [
            _samplePatent(
              id: 'p1',
              number: 'US1234567B2',
              country: 'US',
              title: 'Solid electrolyte battery',
              abstract: 'High conductivity solid electrolyte for lithium cells.',
            ),
          ],
          totalCount: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchProgressView), findsNothing);
      expect(find.byType(PatentResultCard), findsOneWidget);

      // Switch to Russian via themeControllerProvider and verify RU SearchStage status message & IPC label.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      await container
          .read(themeControllerProvider.notifier)
          .setLocale(const Locale('ru'));
      await tester.pumpAndSettle();

      gate = Completer<SearchResult>();
      await enterAndSubmitQuery(tester, 'твердый электролит');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(SearchProgressView), findsOneWidget);
      expect(find.text('Точный поиск по патентным базам...'), findsOneWidget);
      expect(find.text('Прогноз МПК/CPC'), findsOneWidget);
      expect(find.text('Отмена'), findsOneWidget);

      gate.complete(const SearchResult(items: <Patent>[], totalCount: 0));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cancel button aborts an in-flight search via CancellationToken cleanly',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      final gate = Completer<SearchResult>();
      CancellationToken? observedToken;
      final fakeProvider = _ControlledFakeProvider(
        id: 'slow_provider',
        onSearch: (query, cancelToken) {
          observedToken = cancelToken;
          return gate.future;
        },
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith((ref) async => [fakeProvider]),
        ],
      );

      await enterAndSubmitQuery(tester, 'lidar optical sensor');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byType(SearchProgressView), findsOneWidget);
      expect(observedToken, isNotNull);
      expect(observedToken!.isCancelled, isFalse);

      // Tap Cancel button.
      await tester.tap(find.byKey(const Key('search_cancel_button')));
      await tester.pumpAndSettle();

      expect(observedToken!.isCancelled, isTrue);
      expect(find.byType(SearchProgressView), findsNothing);
      expect(find.text('Search cancelled'), findsOneWidget);
      expect(find.byKey(const Key('search_retry_button')), findsOneWidget);

      // Late resolution of the cancelled provider does not corrupt state or history.
      gate.complete(
        SearchResult(
          items: [
            _samplePatent(
              id: 'late',
              number: 'US9999999B1',
              country: 'US',
              title: 'Late result',
            ),
          ],
          totalCount: 1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsNothing);
      expect(find.text('Search cancelled'), findsOneWidget);
      expect(await historyRepo.getRecent(limit: 10), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Bundled dictionary & Rospatent sample return ranked Patent cards and persist real resultCount',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      await pumpApp(tester, db);

      await enterAndSubmitQuery(tester, 'поиска патентной документации');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2801234C2'), findsOneWidget);
      expect(
        find.text('Система поиска патентной документации'),
        findsOneWidget,
      );
      expect(find.text('2023-08-14'), findsOneWidget);

      final recent = await historyRepo.getRecent(limit: 10);
      expect(recent, hasLength(1));
      expect(recent.first.query, 'поиска патентной документации');
      expect(recent.first.resultCount, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Empty search result renders EmptyState and saves 0 resultCount',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      final emptyProvider = _ControlledFakeProvider(
        id: 'empty_provider',
        onSearch: (query, cancelToken) async =>
            const SearchResult(items: <Patent>[], totalCount: 0),
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith((ref) async => [emptyProvider]),
        ],
      );

      await enterAndSubmitQuery(tester, 'unobtainium flux capacitor');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No patents found'), findsOneWidget);
      expect(find.byType(PatentResultCard), findsNothing);

      final recent = await historyRepo.getRecent(limit: 10);
      expect(recent, hasLength(1));
      expect(recent.first.resultCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Provider failure renders Retry state and Retry recovers with results',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      var shouldFail = true;
      final flakyProvider = _ControlledFakeProvider(
        id: 'flaky_provider',
        onSearch: (query, cancelToken) async {
          if (shouldFail) {
            throw const ProviderException(
              'Temporary network outage',
              providerId: 'flaky_provider',
              statusCode: 503,
            );
          }
          return SearchResult(
            items: [
              _samplePatent(
                id: 'rec-1',
                number: 'EP4001122A1',
                country: 'EP',
                title: 'Membrane catalyst filtration module',
                abstract: 'Aqueous catalyst membrane filtration.',
              ),
              _samplePatent(
                id: 'rec-2',
                number: 'US11550011B2',
                country: 'US',
                title: 'Catalyst membrane assembly',
                abstract: 'High flux filtration membrane.',
              ),
            ],
            totalCount: 2,
          );
        },
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith((ref) async => [flakyProvider]),
        ],
      );

      await enterAndSubmitQuery(tester, 'catalyst membrane filtration');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Search failed'), findsOneWidget);
      expect(find.textContaining('VPN'), findsOneWidget);
      expect(find.byKey(const Key('search_retry_button')), findsOneWidget);
      expect(await historyRepo.getRecent(limit: 10), isEmpty);

      // Tap Retry -> provider recovers.
      shouldFail = false;
      await tester.tap(find.byKey(const Key('search_retry_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Search failed'), findsNothing);
      expect(find.byType(PatentResultCard), findsNWidgets(2));
      expect(find.text('EP4001122A1'), findsOneWidget);
      expect(find.text('US11550011B2'), findsOneWidget);

      final recent = await historyRepo.getRecent(limit: 10);
      expect(recent, hasLength(1));
      expect(recent.first.resultCount, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Partial provider error shows available Patent cards and warning banner',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);

      final goodProvider = _ControlledFakeProvider(
        id: 'good_provider',
        onSearch: (query, cancelToken) async => SearchResult(
          items: [
            _samplePatent(
              id: 'ok-1',
              number: 'US11990011B2',
              country: 'US',
              title: 'Lidar collimator photodetector',
              abstract: 'Pulsed laser lidar collimator.',
            ),
          ],
          totalCount: 1,
        ),
      );
      final failingProvider = _ControlledFakeProvider(
        id: 'failing_provider',
        onSearch: (query, cancelToken) async {
          throw const ProviderTimeoutException(
            'Timed out',
            providerId: 'failing_provider',
          );
        },
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith(
            (ref) async => [goodProvider, failingProvider],
          ),
        ],
      );

      await enterAndSubmitQuery(tester, 'lidar laser collimator');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('US11990011B2'), findsOneWidget);
      expect(
        find.byKey(const Key('search_partial_warning_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('failing_provider'), findsOneWidget);
      expect(find.textContaining('not all results'), findsOneWidget);
      expect(find.textContaining('VPN'), findsOneWidget);

      // Dismissing via × hides the VPN banner for today and persists date.
      await tester.tap(find.byKey(const Key('dismiss_vpn_banner_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search_partial_warning_banner')),
        findsNothing,
      );
      final dismissedDate = await DriftSettingsRepository(db)
          .getSetting(SettingsController.vpnBannerDismissedDateKey);
      expect(
        dismissedDate,
        equals(AppSettingsState.formatLocalDateKey(DateTime.now())),
      );
      final settingsNow = AppSettingsState(
        vpnBannerDismissedDate: dismissedDate,
      );
      expect(settingsNow.shouldShowVpnBanner(now: DateTime.now()), isFalse);
      expect(
        settingsNow.shouldShowVpnBanner(
          now: DateTime.now().add(const Duration(days: 1)),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OpenAlexOnlineProvider returns results when bundled Rospatent sample has no match',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      await DriftSettingsRepository(db).setSetting('locale', 'en');
      final csvContent = await tester.runAsync(
        () => rootBundle.loadString(kRospatentSampleAssetPath),
      );
      final rospatent = RospatentOpenDataProvider.fromCsv(csvContent!);

      final openAlexMock = MockClient((request) async {
        expect(request.url.host, 'api.openalex.org');
        expect(request.url.path, '/works');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'meta': <String, dynamic>{'count': 1, 'page': 1, 'per_page': 25},
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'https://openalex.org/W4390011223',
                'doi': 'https://doi.org/10.1000/graphene-battery',
                'display_name': 'Graphene solid-state electrolyte separator',
                'publication_date': '2025-02-10',
                'type': 'article',
                'language': 'en',
                'abstract_inverted_index': <String, List<int>>{
                  'Graphene': <int>[0],
                  'oxide': <int>[1],
                  'membrane': <int>[2],
                  'for': <int>[3],
                  'lithium': <int>[4],
                  'batteries.': <int>[5],
                },
                'authorships': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'author': <String, dynamic>{'display_name': 'Elena V. Kim'},
                    'institutions': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'display_name': 'Energy Materials Lab',
                        'country_code': 'DE',
                      },
                    ],
                  },
                ],
                'primary_location': <String, dynamic>{
                  'pdf_url': 'https://example.org/graphene.pdf',
                },
              },
            ],
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });
      final openAlex = OpenAlexOnlineProvider(rawClient: openAlexMock);

      await pumpApp(
        tester,
        db,
        switchToEnglish: false,
        extraOverrides: [
          patentProvidersProvider.overrideWith(
            (ref) async => <PatentProvider>[rospatent, openAlex],
          ),
        ],
      );

      // Query has no match in bundled Rospatent CSV, so OpenAlex results are shown.
      await enterAndSubmitQuery(tester, 'graphene oxide membrane');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('W4390011223'), findsOneWidget);
      expect(
        find.text('Graphene solid-state electrolyte separator'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shows intermediate results immediately with searching banner while slower provider is still running, then saves snapshot for instant offline history restore',
    (tester) async {
      await configureViewport(tester);
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);
      final slowGate = Completer<SearchResult>();
      var failAllProviders = false;

      final fastProvider = _ControlledFakeProvider(
        id: 'fast_mock',
        onSearch: (_, __) async {
          if (failAllProviders) {
            throw StateError('offline');
          }
          return SearchResult(
            items: [
              _samplePatent(
                id: 'fast:1',
                number: 'US1111111B2',
                country: 'US',
                title: 'Fast battery electrolyte membrane',
              ),
            ],
            totalCount: 1,
          );
        },
      );
      final slowProvider = _ControlledFakeProvider(
        id: 'slow_mock',
        onSearch: (_, __) {
          if (failAllProviders) {
            return Future<SearchResult>.error(StateError('offline'));
          }
          return slowGate.future;
        },
      );

      await pumpApp(
        tester,
        db,
        extraOverrides: [
          patentProvidersProvider.overrideWith(
            (ref) async => <PatentProvider>[fastProvider, slowProvider],
          ),
        ],
      );

      await enterAndSubmitQuery(tester, 'battery electrolyte');
      for (var i = 0; i < 40; i++) {
        if (find
            .byKey(const Key('search_in_progress_results_banner'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await tester.pump(const Duration(milliseconds: 25));
      }

      // Fast result must be visible with the in-progress intermediate banner!
      expect(find.byKey(const Key('search_in_progress_results_banner')), findsOneWidget);
      expect(find.text('US1111111B2'), findsOneWidget);
      expect(find.byKey(const Key('search_results_cancel_button')), findsOneWidget);

      // Complete the slow provider -> banner disappears and both results appear.
      slowGate.complete(
        SearchResult(
          items: [
            _samplePatent(
              id: 'slow:2',
              number: 'EP2222222A1',
              country: 'EP',
              title: 'Slow battery electrolyte composite',
            ),
          ],
          totalCount: 1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('search_in_progress_results_banner')), findsNothing);
      expect(find.text('US1111111B2'), findsOneWidget);
      expect(find.text('EP2222222A1'), findsOneWidget);

      // Simulate going offline and restoring the query from history.
      failAllProviders = true;
      await tester.tap(find.byKey(const Key('home_reset_search_button')));
      await tester.pumpAndSettle();
      expect(find.byType(PatentResultCard), findsNothing);

      final recent = await historyRepo.getRecent(limit: 5);
      expect(recent, hasLength(1));
      await tester.tap(find.byKey(Key('history_item_${recent.first.id}')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('search_cached_results_banner')), findsOneWidget);
      expect(find.text('US1111111B2'), findsOneWidget);
      expect(find.text('EP2222222A1'), findsOneWidget);
      expect(find.byKey(const Key('search_refresh_cached_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
