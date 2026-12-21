import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/library/library_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_screen.dart';
import 'package:patent_search_desktop/features/transfer/transfer_wizard_screen.dart';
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
        supportedCountries: <String>['US', 'EP'],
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
    for (final patent in patents) {
      if (patent.number == publicationNumber) return patent;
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

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });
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
    await authRepo.continueAsGuest(displayName: 'Tester');
    await authRepo.markFirstRunCompleted();
    return db;
  }

  Future<void> pumpApp(
    WidgetTester tester,
    AppDatabase db, {
    List<Patent> fakePatents = const <Patent>[],
  }) async {
    await DriftSettingsRepository(db).setSetting('locale', 'en');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          patentProvidersProvider.overrideWith(
            (ref) async => <PatentProvider>[_FakePatentProvider(fakePatents)],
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

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    await tester.runAsync(() async {
      await container.read(queryPreparationServiceProvider.future);
      await container.read(patentProvidersProvider.future);
    });
  }

  Future<void> waitForAsyncCondition(
    WidgetTester tester,
    bool Function() predicate,
  ) async {
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (predicate()) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      if (predicate()) return;
    }
  }

  testWidgets(
    'LibraryScreen: create collection, add/move/remove favorite, save & run saved search',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      const samplePatent = Patent(
        id: 'epo:EP3910531A1',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        title: 'Solid-state lithium electrolyte separator',
        abstract: 'A ceramic solid electrolyte layer for batteries.',
        language: 'en',
        status: PatentStatus.active,
      );

      final favRepo = DriftFavoritesRepository(db);
      final seededFav = await favRepo.addFavorite(
        patentId: samplePatent.id,
        patentNumber: samplePatent.number,
        title: samplePatent.title,
      );

      await pumpApp(tester, db, fakePatents: [samplePatent]);

      // Run a search on HomeScreen and save it using Key('save_search_button').
      await tester.enterText(
        find.byKey(const Key('home_search_field')),
        'solid electrolyte',
      );
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('save_search_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('save_search_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('save_search_name_input')),
        'Electrolyte Watch',
      );
      await tester.tap(find.byKey(const Key('save_search_confirm_button')));
      await tester.pumpAndSettle();

      // Open Library via Key('open_library_button').
      await tester.tap(find.byKey(const Key('open_library_button')));
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);

      // 1. Collections tab: create a collection.
      await tester.tap(find.byKey(const Key('library_tab_collections')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('create_collection_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('collection_name_input')),
        'Battery Prior Art',
      );
      await tester.tap(find.byKey(const Key('collection_create_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Battery Prior Art'), findsOneWidget);
      final collections = await DriftCollectionsRepository(db).getAll();
      expect(collections, hasLength(1));
      final createdCollection = collections.first;
      expect(
        find.byKey(Key('collection_color_${createdCollection.id}')),
        findsOneWidget,
      );

      // 2. Favorites tab: move favorite to collection, filter, then remove.
      await tester.tap(find.byKey(const Key('library_tab_favorites')));
      await tester.pumpAndSettle();

      expect(find.text(samplePatent.title), findsOneWidget);
      await tester.tap(
        find.byKey(Key('favorite_collection_dropdown_${seededFav.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Battery Prior Art').last);
      await tester.pumpAndSettle();

      final movedFav = await favRepo.getByPatentId(samplePatent.id);
      expect(movedFav?.collectionId, createdCollection.id);

      // Filter by the created collection.
      await tester.tap(
        find.byKey(Key('library_filter_collection_${createdCollection.id}')),
      );
      await tester.pumpAndSettle();
      expect(find.text(samplePatent.title), findsOneWidget);

      // Remove favorite.
      await tester.tap(find.byKey(Key('favorite_remove_${seededFav.id}')));
      await tester.pumpAndSettle();
      expect(await favRepo.getAll(), isEmpty);

      // 3. Saved Searches tab: verify saved search is listed, run it -> goes to '/'.
      await tester.tap(find.byKey(const Key('library_tab_saved_searches')));
      await tester.pumpAndSettle();
      expect(find.text('Electrolyte Watch'), findsOneWidget);

      final savedList = await DriftSavedSearchesRepository(db).getAll();
      expect(savedList, hasLength(1));
      await tester.tap(
        find.byKey(Key('saved_search_run_${savedList.first.id}')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text(samplePatent.title), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'PatentDetailScreen: add, edit, and delete personal notes persisted in SQLite',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      const patent = Patent(
        id: 'uspto:US11625641B2',
        source: 'uspto',
        number: 'US11625641B2',
        country: 'US',
        title: 'Anode composition for solid-state lithium cells',
        abstract: 'Silicon-carbon composite anode with lithium salt.',
        language: 'en',
        status: PatentStatus.active,
      );

      await pumpApp(tester, db, fakePatents: [patent]);

      // Search & open PatentDetailScreen.
      await tester.enterText(
        find.byKey(const Key('home_search_field')),
        'anode composition',
      );
      await tester.tap(find.byKey(const Key('home_search_submit_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.text(patent.title));
      await waitForAsyncCondition(
        tester,
        () =>
            find.byType(PatentDetailScreen).evaluate().isNotEmpty &&
            find.byKey(const Key('patent_details_loading_bar')).evaluate().isEmpty &&
            find.byKey(const Key('patent_note_add_input')).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.byType(PatentDetailScreen), findsOneWidget);

      final notesSection = find.byKey(const Key('patent_section_notes'));
      await tester.ensureVisible(notesSection);
      await tester.pumpAndSettle();

      // Add a note.
      await tester.enterText(
        find.byKey(const Key('patent_note_add_input')),
        'Check claim 1 silicon ratio',
      );
      await tester.tap(find.byKey(const Key('patent_note_add_button')));
      await tester.pumpAndSettle();

      expect(find.text('Check claim 1 silicon ratio'), findsOneWidget);
      final notesRepo = DriftNotesRepository(db);
      final addedNotes = await notesRepo.getForPatent(patent.id);
      expect(addedNotes, hasLength(1));
      final noteId = addedNotes.first.id;

      // Edit the note.
      final editBtn = find.byKey(Key('patent_note_edit_$noteId'));
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(Key('patent_note_edit_input_$noteId')),
        'Verified claim 1 silicon-carbon ratio against prior art',
      );
      await tester.tap(find.byKey(Key('patent_note_save_$noteId')));
      await tester.pumpAndSettle();

      expect(
        find.text('Verified claim 1 silicon-carbon ratio against prior art'),
        findsOneWidget,
      );
      final updated = await notesRepo.getById(noteId);
      expect(
        updated?.content,
        'Verified claim 1 silicon-carbon ratio against prior art',
      );

      // Delete the note.
      await tester.tap(find.byKey(Key('patent_note_delete_$noteId')));
      await tester.pumpAndSettle();
      expect(await notesRepo.getForPatent(patent.id), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TransferWizardScreen: full .patdata export -> import round-trip and invalid password error',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final tempDir = Directory.systemTemp.createTempSync('patdata_ui_test_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final archivePath = p.join(tempDir.path, 'workspace.patdata');

      // 1. Source DB: seed data and export via Settings -> TransferWizardScreen.
      final sourceDb = await createReadyDb(tester);
      final col = await DriftCollectionsRepository(sourceDb).create(
        name: 'Exported Collection',
        colorHex: '#2563EB',
      );
      await DriftFavoritesRepository(sourceDb).addFavorite(
        patentId: 'epo:EP9999999A1',
        patentNumber: 'EP9999999A1',
        title: 'Quantum sensor waveguide',
        collectionId: col.id,
      );
      await DriftNotesRepository(sourceDb).addNote(
        patentId: 'epo:EP9999999A1',
        content: 'Relevant prior art note',
      );
      await DriftSavedSearchesRepository(sourceDb).create(
        name: 'Quantum Search',
        query: 'quantum waveguide',
        mode: 'standard',
      );

      await pumpApp(tester, sourceDb);
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      final exportNavBtn =
          find.byKey(const Key('settings_export_patdata_button'));
      await tester.ensureVisible(exportNavBtn);
      await tester.pumpAndSettle();
      await tester.tap(exportNavBtn);
      await tester.pumpAndSettle();
      expect(find.byType(TransferWizardScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('transfer_export_password_input')),
        'StrongPass123!',
      );
      await tester.enterText(
        find.byKey(const Key('transfer_export_confirm_password_input')),
        'StrongPass123!',
      );
      await tester.enterText(
        find.byKey(const Key('transfer_export_path_input')),
        archivePath,
      );
      final exportSubmitBtn = find.byKey(const Key('transfer_export_button'));
      await tester.ensureVisible(exportSubmitBtn);
      await tester.pumpAndSettle();
      await tester.tap(exportSubmitBtn);

      await waitForAsyncCondition(
        tester,
        () =>
            find
                .byKey(const Key('transfer_export_success_banner'))
                .evaluate()
                .isNotEmpty ||
            find
                .byKey(const Key('transfer_export_error_banner'))
                .evaluate()
                .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('transfer_export_success_banner')),
        findsOneWidget,
      );
      expect(File(archivePath).existsSync(), isTrue);

      // 2. Target DB: test wrong-password error, then valid import round-trip.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await targetDb.close();
      });
      final targetAuth = LocalAuthRepository(targetDb);
      await targetAuth.continueAsGuest(displayName: 'Target');
      await targetAuth.markFirstRunCompleted();

      await pumpApp(tester, targetDb);

      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();
      final importNavBtn =
          find.byKey(const Key('settings_import_patdata_button'));
      await tester.ensureVisible(importNavBtn);
      await tester.pumpAndSettle();
      await tester.tap(importNavBtn);
      await tester.pumpAndSettle();

      // Wrong password first.
      await tester.enterText(
        find.byKey(const Key('transfer_import_path_input')),
        archivePath,
      );
      await tester.enterText(
        find.byKey(const Key('transfer_import_password_input')),
        'WrongPass',
      );
      await tester.tap(find.byKey(const Key('transfer_import_button')));

      await waitForAsyncCondition(
        tester,
        () => find
            .byKey(const Key('transfer_import_error_banner'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('transfer_import_error_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('Invalid password'), findsOneWidget);

      // Correct password -> round-trip succeeds.
      await tester.enterText(
        find.byKey(const Key('transfer_import_password_input')),
        'StrongPass123!',
      );
      final importSubmitBtn = find.byKey(const Key('transfer_import_button'));
      await tester.ensureVisible(importSubmitBtn);
      await tester.pumpAndSettle();
      await tester.tap(importSubmitBtn);

      await waitForAsyncCondition(
        tester,
        () => find
            .byKey(const Key('transfer_import_summary_card'))
            .evaluate()
            .isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('transfer_import_summary_card')),
        findsOneWidget,
      );

      final importedCols = await DriftCollectionsRepository(targetDb).getAll();
      final importedFavs = await DriftFavoritesRepository(targetDb).getAll();
      final importedNotes = await DriftNotesRepository(targetDb)
          .getForPatent('epo:EP9999999A1');
      final importedSearches =
          await DriftSavedSearchesRepository(targetDb).getAll();

      expect(importedCols.map((c) => c.name), contains('Exported Collection'));
      expect(importedFavs.map((f) => f.patentNumber), contains('EP9999999A1'));
      expect(
        importedNotes.map((n) => n.content),
        contains('Relevant prior art note'),
      );
      expect(importedSearches.map((s) => s.name), contains('Quantum Search'));
      expect(tester.takeException(), isNull);
    },
  );
}
