import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/translation_providers.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/settings/settings_screen.dart';

class _BuiltPackArchive {
  const _BuiltPackArchive({
    required this.zipBytes,
    required this.manifest,
  });

  final List<int> zipBytes;
  final LanguagePackManifest manifest;
}

_BuiltPackArchive _buildValidPackArchive(LanguagePackManifest baseManifest) {
  final modelBytes = utf8.encode('ctranslate2-int8-stub-model-weights');
  final modelSha = sha256.convert(modelBytes).toString();
  final innerManifest = baseManifest.copyWith(
    schemaVersion: 1,
    totalUncompressedBytes: modelBytes.length,
    files: <LanguagePackFileEntry>[
      LanguagePackFileEntry(
        path: 'model.bin',
        sizeBytes: modelBytes.length,
        sha256: modelSha,
      ),
    ],
  );
  final manifestBytes = utf8.encode(jsonEncode(innerManifest.toJson()));

  final archive = Archive()
    ..addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes))
    ..addFile(ArchiveFile('model.bin', modelBytes.length, modelBytes));
  final zipBytes = ZipEncoder().encode(archive);
  final archiveSha = sha256.convert(zipBytes).toString();

  return _BuiltPackArchive(
    zipBytes: zipBytes,
    manifest: innerManifest.copyWith(
      archiveSizeBytes: zipBytes.length,
      archiveSha256: archiveSha,
    ),
  );
}

class _StreamingMockHttpClient extends http.BaseClient {
  _StreamingMockHttpClient({required this.onSend});

  final Future<http.StreamedResponse> Function(http.BaseRequest request) onSend;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return onSend(request);
  }
}

http.Client _unusedHttpClient() {
  return _StreamingMockHttpClient(
    onSend: (_) async => http.StreamedResponse(
      const Stream<List<int>>.empty(),
      404,
    ),
  );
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

  Directory createTempPacksDir(WidgetTester tester) {
    final dir = Directory.systemTemp.createTempSync('desktop_packs_test_');
    addTearDown(() async {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (!dir.existsSync()) return;
        try {
          dir.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          if (attempt == 4) return;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
      }
    });
    return dir;
  }

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxRounds = 300,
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

  Future<void> pumpIoAndUi(
    WidgetTester tester, {
    int rounds = 15,
    Duration delay = const Duration(milliseconds: 20),
  }) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(delay));
      await tester.pump();
    }
  }

  Future<void> openSettingsWithManager(
    WidgetTester tester, {
    required AppDatabase db,
    required LanguagePackManager manager,
    bool switchToEnglish = true,
  }) async {
    if (switchToEnglish) {
      await DriftSettingsRepository(db).setSetting('locale', 'en');
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          languagePackManagerProvider.overrideWith((ref) async {
            ref.onDispose(manager.dispose);
            return manager;
          }),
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

    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await pumpUntilFound(
      tester,
      find.byKey(const Key('language_pack_row_patent-translator-en-ru')),
    );
  }

  testWidgets(
    'offlineTranslatorProvider wires CTranslate2FfiBackend, GlossaryTranslator fallback, and TranslationCacheRepository',
    (tester) async {
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);
      final fakeClient = _unusedHttpClient();

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          languagePackManagerProvider.overrideWith((ref) async {
            final mgr = LanguagePackManager(
              packsDirectory: packsDir,
              httpClient: fakeClient,
            );
            ref.onDispose(mgr.dispose);
            return mgr;
          }),
        ],
      );
      addTearDown(container.dispose);

      final manager = await tester.runAsync(
        () => container.read(languagePackManagerProvider.future),
      );
      expect(manager!.packsDirectory.path, packsDir.path);

      final translator = await tester.runAsync(
        () => container.read(offlineTranslatorProvider.future),
      );
      expect(translator, isA<OfflineTranslatorService>());

      final result = await tester.runAsync(
        () => translator!.translate(
          const TranslationRequest(
            text: 'battery electrode',
            sourceLang: 'en',
            targetLang: 'ru',
          ),
        ),
      );
      expect(result, isNotNull);
      expect(result!.translatedText.trim(), isNotEmpty);
    },
  );

  testWidgets(
    'Settings lists all 5 catalog language packs with size, license badge, and status',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);
      final manager = LanguagePackManager(
        packsDirectory: packsDir,
        httpClient: _unusedHttpClient(),
      );

      await openSettingsWithManager(tester, db: db, manager: manager);

      final section = find.byKey(const Key('language_packs_section'));
      await tester.ensureVisible(section);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('language_packs_vpn_hint')), findsOneWidget);
      expect(find.textContaining('VPN'), findsWidgets);

      const expectedPackIds = <String>[
        'patent-translator-en-ru',
        'patent-translator-ru-en',
        'patent-translator-de-en',
        'patent-translator-zh-en',
        'patent-translator-ja-en',
      ];

      for (final id in expectedPackIds) {
        expect(find.byKey(Key('language_pack_row_$id')), findsOneWidget);
        expect(find.byKey(Key('language_pack_license_$id')), findsOneWidget);
        expect(find.byKey(Key('language_pack_status_$id')), findsOneWidget);
        expect(find.byKey(Key('language_pack_download_$id')), findsOneWidget);
      }

      expect(find.text('EN → RU'), findsOneWidget);
      expect(find.text('RU → EN'), findsOneWidget);
      expect(find.text('DE → EN'), findsOneWidget);
      expect(find.text('ZH → EN'), findsOneWidget);
      expect(find.text('JA → EN'), findsOneWidget);
      expect(find.text('CC-BY-4.0'), findsNWidgets(5));
      expect(find.text('Not installed'), findsNWidgets(5));
      expect(find.textContaining('187 MB'), findsOneWidget);
      expect(find.textContaining('OPUS-MT'), findsNothing);
      expect(find.textContaining('Helsinki-NLP'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Downloading a pack shows live LinearProgressIndicator + Cancel button and transitions to Installed',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);

      final baseCatalog = defaultLanguagePackCatalog();
      final builtEnRu = _buildValidPackArchive(baseCatalog.first);
      final catalog = <LanguagePackManifest>[
        builtEnRu.manifest,
        ...baseCatalog.skip(1),
      ];

      final chunkController = StreamController<List<int>>();
      addTearDown(() {
        if (!chunkController.isClosed) {
          unawaited(chunkController.close());
        }
      });

      final httpClient = _StreamingMockHttpClient(
        onSend: (_) async => http.StreamedResponse(
          chunkController.stream,
          200,
          contentLength: builtEnRu.zipBytes.length,
        ),
      );

      final manager = LanguagePackManager(
        packsDirectory: packsDir,
        httpClient: httpClient,
        catalog: catalog,
      );

      await openSettingsWithManager(tester, db: db, manager: manager);

      final downloadBtn = find.byKey(
        const Key('language_pack_download_patent-translator-en-ru'),
      );
      await tester.ensureVisible(downloadBtn);
      await tester.pumpAndSettle();

      await tester.tap(downloadBtn);
      await tester.pump();

      // Emit first half of the zip so LinearProgressIndicator is live.
      final half = builtEnRu.zipBytes.length ~/ 2;
      chunkController.add(builtEnRu.zipBytes.sublist(0, half));

      final progressFinder = find.byKey(
        const Key('language_pack_progress_patent-translator-en-ru'),
      );
      final cancelFinder = find.byKey(
        const Key('language_pack_cancel_patent-translator-en-ru'),
      );
      await pumpUntilFound(tester, progressFinder);
      await pumpIoAndUi(tester, rounds: 5);

      expect(progressFinder, findsOneWidget);
      expect(cancelFinder, findsOneWidget);
      final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
      expect(indicator.value, isNotNull);
      expect(indicator.value!, greaterThan(0.0));
      expect(indicator.value!, lessThan(1.0));

      // Finish streaming the remainder and close.
      chunkController.add(builtEnRu.zipBytes.sublist(half));
      unawaited(chunkController.close());

      final deleteFinder = find.byKey(
        const Key('language_pack_delete_patent-translator-en-ru'),
      );
      await pumpUntilFound(tester, deleteFinder);

      expect(progressFinder, findsNothing);
      expect(cancelFinder, findsNothing);
      expect(deleteFinder, findsOneWidget);
      expect(find.text('Installed'), findsOneWidget);
      expect(
        await tester.runAsync(
          () => manager.verifyPackIntegrity('patent-translator-en-ru'),
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cancelling an active download stops cleanly without installing',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);

      final baseCatalog = defaultLanguagePackCatalog();
      final builtEnRu = _buildValidPackArchive(baseCatalog.first);
      final catalog = <LanguagePackManifest>[
        builtEnRu.manifest,
        ...baseCatalog.skip(1),
      ];

      final chunkController = StreamController<List<int>>();
      addTearDown(() {
        if (!chunkController.isClosed) {
          unawaited(chunkController.close());
        }
      });

      final httpClient = _StreamingMockHttpClient(
        onSend: (_) async => http.StreamedResponse(
          chunkController.stream,
          200,
          contentLength: builtEnRu.zipBytes.length,
        ),
      );

      final manager = LanguagePackManager(
        packsDirectory: packsDir,
        httpClient: httpClient,
        catalog: catalog,
      );

      await openSettingsWithManager(tester, db: db, manager: manager);

      final downloadBtn = find.byKey(
        const Key('language_pack_download_patent-translator-en-ru'),
      );
      await tester.ensureVisible(downloadBtn);
      await tester.pumpAndSettle();

      await tester.tap(downloadBtn);
      await tester.pump();
      chunkController.add(builtEnRu.zipBytes.sublist(0, 64));

      final cancelFinder = find.byKey(
        const Key('language_pack_cancel_patent-translator-en-ru'),
      );
      await pumpUntilFound(tester, cancelFinder);
      expect(cancelFinder, findsOneWidget);

      await tester.tap(cancelFinder);
      await pumpUntilFound(tester, downloadBtn);

      expect(cancelFinder, findsNothing);
      expect(downloadBtn, findsOneWidget);
      expect(
        find.byKey(const Key('language_pack_error_patent-translator-en-ru')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SHA-256 mismatch surfaces error feedback in Settings and does not install pack',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);

      final baseCatalog = defaultLanguagePackCatalog();
      final builtEnRu = _buildValidPackArchive(baseCatalog.first);
      final mismatchedManifest = builtEnRu.manifest.copyWith(
        archiveSha256:
            '0000000000000000000000000000000000000000000000000000000000000000',
      );
      final catalog = <LanguagePackManifest>[
        mismatchedManifest,
        ...baseCatalog.skip(1),
      ];

      final httpClient = _StreamingMockHttpClient(
        onSend: (_) async => http.StreamedResponse(
          Stream<List<int>>.value(builtEnRu.zipBytes),
          200,
          contentLength: builtEnRu.zipBytes.length,
        ),
      );

      final manager = LanguagePackManager(
        packsDirectory: packsDir,
        httpClient: httpClient,
        catalog: catalog,
      );

      await openSettingsWithManager(tester, db: db, manager: manager);

      final downloadBtn = find.byKey(
        const Key('language_pack_download_patent-translator-en-ru'),
      );
      await tester.ensureVisible(downloadBtn);
      await tester.pumpAndSettle();

      await tester.tap(downloadBtn);
      final errorBanner = find.byKey(
        const Key('language_pack_error_patent-translator-en-ru'),
      );
      await pumpUntilFound(tester, errorBanner);

      expect(errorBanner, findsOneWidget);
      expect(find.textContaining('SHA-256'), findsOneWidget);
      expect(
        find.descendant(
          of: errorBanner,
          matching: find.textContaining('VPN'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('language_pack_delete_patent-translator-en-ru')),
        findsNothing,
      );
      expect(
        await tester.runAsync(
          () => manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        ),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Deleting an installed pack requires confirmation dialog and removes pack from disk',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final packsDir = createTempPacksDir(tester);

      final baseCatalog = defaultLanguagePackCatalog();
      final builtEnRu = _buildValidPackArchive(baseCatalog.first);
      final catalog = <LanguagePackManifest>[
        builtEnRu.manifest,
        ...baseCatalog.skip(1),
      ];

      final httpClient = _StreamingMockHttpClient(
        onSend: (_) async => http.StreamedResponse(
          Stream<List<int>>.value(builtEnRu.zipBytes),
          200,
          contentLength: builtEnRu.zipBytes.length,
        ),
      );

      final manager = LanguagePackManager(
        packsDirectory: packsDir,
        httpClient: httpClient,
        catalog: catalog,
      );

      // Install pack before opening Settings.
      await tester.runAsync(() async {
        await manager.downloadPack(builtEnRu.manifest).drain<void>();
      });

      await openSettingsWithManager(tester, db: db, manager: manager);

      final deleteBtn = find.byKey(
        const Key('language_pack_delete_patent-translator-en-ru'),
      );
      await tester.ensureVisible(deleteBtn);
      await tester.pumpAndSettle();
      expect(deleteBtn, findsOneWidget);
      expect(find.text('Installed'), findsOneWidget);

      // Tap Delete -> Cancel preserves installed pack.
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);
      expect(find.text('Delete language pack?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(deleteBtn, findsOneWidget);
      expect(
        await tester.runAsync(
          () => manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        ),
        isNotNull,
      );

      // Tap Delete -> Confirm Delete removes pack from disk and restores Download.
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pump();

      final downloadBtn = find.byKey(
        const Key('language_pack_download_patent-translator-en-ru'),
      );
      await pumpUntilFound(tester, downloadBtn);

      expect(deleteBtn, findsNothing);
      expect(downloadBtn, findsOneWidget);
      expect(
        await tester.runAsync(
          () => manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        ),
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
