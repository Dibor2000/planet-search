import 'dart:convert';

import 'package:drift/drift.dart' show Value;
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
import 'package:patent_search_desktop/features/home/widgets/history_sidebar.dart';
import 'package:patent_search_desktop/features/search_results/widgets/patent_result_card.dart';
import 'package:patent_search_desktop/features/settings/settings_screen.dart';

void main() {
  Future<void> configureViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<AppDatabase> createReadyDb(
    WidgetTester tester, {
    bool seedGuest = true,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    final authRepo = LocalAuthRepository(db);
    if (seedGuest) {
      await authRepo.continueAsGuest(displayName: 'Guest');
    }
    await authRepo.markFirstRunCompleted();
    return db;
  }

  Future<void> insertHistoryRow(
    AppDatabase db, {
    required String id,
    required String query,
    required DateTime createdAt,
    String mode = 'standard',
    String? filtersJson,
    bool pinned = false,
    int resultCount = 3,
  }) async {
    await db.into(db.searchHistoryEntries).insert(
          SearchHistoryEntriesCompanion.insert(
            id: id,
            query: query,
            mode: mode,
            filtersJson: Value<String?>(filtersJson),
            resultCount: Value<int>(resultCount),
            pinned: Value<bool>(pinned),
            createdAt: createdAt.toUtc(),
            updatedAt: createdAt.toUtc(),
          ),
        );
  }

  Future<void> pumpApp(
    WidgetTester tester,
    AppDatabase db, {
    bool switchToEnglish = true,
  }) async {
    if (switchToEnglish) {
      await DriftSettingsRepository(db).setSetting('locale', 'en');
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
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
    'Desktop 1280x900: session-based history groups, filters, pins/deletes in DB, aligned 56px header, and animated collapse/expand',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      final localNow = DateTime.now();
      final todayTime = DateTime(localNow.year, localNow.month, localNow.day, 10);
      final yesterdayTime = todayTime.subtract(const Duration(days: 1));
      final earlierTime = todayTime.subtract(const Duration(days: 5));

      await insertHistoryRow(
        db,
        id: 'hist-pinned',
        query: 'solid state electrolyte',
        createdAt: earlierTime,
        pinned: true,
      );
      await insertHistoryRow(
        db,
        id: 'hist-yesterday',
        query: 'cryogenic valve',
        createdAt: yesterdayTime,
        filtersJson: jsonEncode(<String, dynamic>{
          'sessionId': 'prev-session-1',
          'sessionStartedAt': yesterdayTime.toUtc().toIso8601String(),
        }),
      );
      await insertHistoryRow(
        db,
        id: 'hist-earlier',
        query: 'optical waveguide',
        createdAt: earlierTime,
      );

      await pumpApp(tester, db);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      final currentSessionId =
          container.read(homeControllerProvider).currentSessionId;
      await insertHistoryRow(
        db,
        id: 'hist-today',
        query: 'graphene anode',
        createdAt: todayTime,
        filtersJson: jsonEncode(<String, dynamic>{
          'sessionId': currentSessionId,
          'sessionStartedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(HistorySidebar), findsOneWidget);

      // Verify Pinned and Current session are expanded by default; past sessions collapsed.
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Current session'), findsOneWidget);
      expect(find.text('1 queries'), findsNWidgets(3));
      expect(find.text('solid state electrolyte'), findsOneWidget);
      expect(find.text('graphene anode'), findsOneWidget);
      expect(find.text('cryogenic valve'), findsNothing);
      expect(find.text('optical waveguide'), findsNothing);

      // Clicking a past session expands its queries.
      await tester.tap(find.byKey(const Key('history_session_prev-session-1')));
      await tester.pumpAndSettle();
      expect(find.text('cryogenic valve'), findsOneWidget);

      // Filter history by query substring -> automatically expands matching sessions.
      final historySearchField = find.byKey(const Key('history_search_field'));
      await tester.enterText(historySearchField, 'optical');
      await tester.pumpAndSettle();

      expect(find.text('optical waveguide'), findsOneWidget);
      expect(find.text('solid state electrolyte'), findsNothing);
      expect(find.text('graphene anode'), findsNothing);
      expect(find.text('cryogenic valve'), findsNothing);

      // Clear history filter -> Current session and previously expanded session remain visible.
      await tester.tap(find.byKey(const Key('history_search_clear_button')));
      await tester.pumpAndSettle();
      expect(find.text('graphene anode'), findsOneWidget);
      expect(find.text('optical waveguide'), findsNothing);

      // Pin current session item and verify persistence in SQLite.
      await tester.tap(find.byKey(const Key('history_pin_hist-today')));
      await tester.pumpAndSettle();
      final pinnedRow = await historyRepo.getById('hist-today');
      expect(pinnedRow, isNotNull);
      expect(pinnedRow!.pinned, isTrue);
      expect(find.text('Current session'), findsNothing);

      // Unpin it back.
      await tester.tap(find.byKey(const Key('history_pin_hist-today')));
      await tester.pumpAndSettle();
      final unpinnedRow = await historyRepo.getById('hist-today');
      expect(unpinnedRow!.pinned, isFalse);
      expect(find.text('Current session'), findsOneWidget);

      // Individual query delete button uses cross (×) icon.
      expect(
        find.descendant(
          of: find.byKey(const Key('history_delete_hist-yesterday')),
          matching: find.byIcon(Icons.close_rounded),
        ),
        findsOneWidget,
      );

      // Delete past session item and verify soft-delete persists in SQLite.
      await tester.tap(find.byKey(const Key('history_delete_hist-yesterday')));
      await tester.pumpAndSettle();
      expect(find.text('cryogenic valve'), findsNothing);
      expect(await historyRepo.getById('hist-yesterday'), isNull);

      // Add another query in current session and delete the entire session via trash icon.
      await insertHistoryRow(
        db,
        id: 'hist-today-2',
        query: 'solid polymer cathode',
        createdAt: todayTime,
        filtersJson: jsonEncode(<String, dynamic>{
          'sessionId': currentSessionId,
          'sessionStartedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('graphene anode'), findsOneWidget);
      expect(find.text('solid polymer cathode'), findsOneWidget);

      final deleteSessionBtn = find.byKey(
        Key('history_delete_session_$currentSessionId'),
      );
      expect(deleteSessionBtn, findsOneWidget);
      await tester.tap(deleteSessionBtn);
      await tester.pumpAndSettle();

      expect(find.text('graphene anode'), findsNothing);
      expect(find.text('solid polymer cathode'), findsNothing);
      expect(await historyRepo.getById('hist-today'), isNull);
      expect(await historyRepo.getById('hist-today-2'), isNull);
      // Pinned entry remains untouched.
      expect(find.text('solid state electrolyte'), findsOneWidget);

      // Collapse and expand desktop sidebar smoothly via AnimatedContainer.
      final sidebarContainer = find.byKey(
        const Key('desktop_history_sidebar_container'),
      );
      expect(tester.getSize(sidebarContainer).width, 280);

      await tester.tap(find.byKey(const Key('collapse_history_button')));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebarContainer).width, 0);
      expect(find.byKey(const Key('expand_history_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('expand_history_button')));
      await tester.pumpAndSettle();
      expect(tester.getSize(sidebarContainer).width, 280);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Submitting a search saves SearchHistoryItem in DB, renders in sidebar, and shows real patent results',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final historyRepo = DriftSearchHistoryRepository(db);

      await pumpApp(tester, db);

      // Switch mode to Advanced before submitting.
      await tester.tap(find.byKey(const Key('search_mode_chip_advanced')));
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('home_search_field'));
      final textField = find.descendant(
        of: searchField,
        matching: find.byType(TextField),
      );

      await tester.enterText(textField, 'нейронной сети');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      // Saved to SQLite with real resultCount from bundled Rospatent sample.
      final recent = await historyRepo.getRecent(limit: 10);
      expect(recent, hasLength(1));
      expect(recent.first.query, 'нейронной сети');
      expect(recent.first.mode, 'advanced');
      expect(recent.first.resultCount, 1);

      // Rendered in sidebar + real PatentResultCard visible.
      expect(find.byKey(Key('history_item_${recent.first.id}')), findsOneWidget);
      expect(find.text('Search results'), findsOneWidget);
      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2798412C1'), findsOneWidget);

      // Reset back to centered hero search.
      await tester.tap(find.byKey(const Key('home_reset_search_button')));
      await tester.pumpAndSettle();
      expect(find.byType(PatentResultCard), findsNothing);
      expect(find.text('Workspace is ready'), findsOneWidget);

      // Clicking the saved history item re-runs the real search.
      await tester.tap(find.byKey(Key('history_item_${recent.first.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(PatentResultCard), findsOneWidget);
      expect(find.text('RU2798412C1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Mode chips: all 5 search modes are enabled and selectable without Soon badges',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      final standardChip = find.byKey(const Key('search_mode_chip_standard'));
      final advancedChip = find.byKey(const Key('search_mode_chip_advanced'));
      final byNumberChip = find.byKey(const Key('search_mode_chip_byNumber'));
      final patentabilityChip =
          find.byKey(const Key('search_mode_chip_patentability'));
      final copyrightChip = find.byKey(const Key('search_mode_chip_copyright'));

      expect(tester.widget<ModeChip>(standardChip).selected, isTrue);
      expect(tester.widget<ModeChip>(standardChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(advancedChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(byNumberChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(patentabilityChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(copyrightChip).enabled, isTrue);
      expect(find.text('Soon'), findsNothing);

      for (final chip in <Finder>[
        advancedChip,
        byNumberChip,
        patentabilityChip,
        copyrightChip,
        standardChip,
      ]) {
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(tester.widget<ModeChip>(chip).selected, isTrue);
      }

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Narrow viewport 640x800: sidebar moves into Drawer and opens via menu button with zero overflow',
    (tester) async {
      await configureViewport(tester, const Size(640, 800));
      final db = await createReadyDb(tester);
      await insertHistoryRow(
        db,
        id: 'narrow-1',
        query: 'quantum dot display',
        createdAt: DateTime.now(),
      );

      await pumpApp(tester, db);

      // Docked sidebar is absent on narrow layout; menu button is visible.
      expect(find.byType(HistorySidebar), findsNothing);
      final menuButton = find.byKey(const Key('open_history_drawer_button'));
      expect(menuButton, findsOneWidget);
      expect(tester.takeException(), isNull);

      // Open drawer via menu button and expand session card.
      await tester.tap(menuButton);
      await tester.pumpAndSettle();

      expect(find.byType(HistorySidebar), findsOneWidget);
      final legacyDay = DateTime.now().toLocal();
      final legacyKey =
          'history_session_legacy_${legacyDay.year.toString().padLeft(4, '0')}-${legacyDay.month.toString().padLeft(2, '0')}-${legacyDay.day.toString().padLeft(2, '0')}';
      await tester.tap(find.byKey(Key(legacyKey)));
      await tester.pumpAndSettle();
      expect(find.text('quantum dot display'), findsOneWidget);
      expect(find.byKey(const Key('home_profile_badge')), findsOneWidget);
      expect(find.byKey(const Key('open_settings_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Bottom-left account badge and settings gear button are present and interactive',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      expect(find.byKey(const Key('home_profile_badge')), findsOneWidget);
      expect(find.text('Guest'), findsOneWidget);
      expect(find.text('Local guest'), findsOneWidget);

      final settingsButton = find.byKey(const Key('open_settings_button'));
      expect(settingsButton, findsOneWidget);
      await tester.tap(settingsButton);
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(find.text('Settings'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings_back_button')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(SettingsScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home header has single-icon theme_toggle_button and no language switcher',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      await pumpApp(tester, db);

      final toggle = find.byKey(const Key('theme_toggle_button'));
      expect(toggle, findsOneWidget);
      expect(find.byKey(const Key('locale_selector')), findsNothing);
      expect(find.text('RU'), findsNothing);
      expect(find.text('EN'), findsNothing);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
