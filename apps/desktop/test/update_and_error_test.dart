import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/error_boundary.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/settings/settings_screen.dart';
import 'package:patent_search_desktop/features/settings/update_controller.dart';
import 'package:patent_search_desktop/l10n/app_localizations.dart';

class _ThrowingBuildWidget extends StatelessWidget {
  const _ThrowingBuildWidget();

  @override
  Widget build(BuildContext context) {
    throw StateError('Simulated widget render crash');
  }
}

class _FakeUpdateHttpClient extends http.BaseClient {
  _FakeUpdateHttpClient(this.onSend);

  final Future<http.StreamedResponse> Function(http.BaseRequest request) onSend;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => onSend(request);
}

class _FakeInstallerLauncher implements UpdateInstallerLauncher {
  final List<File> launchedFiles = <File>[];
  bool result = true;

  @override
  Future<bool> launch(File installerFile) async {
    launchedFiles.add(installerFile);
    return result;
  }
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

  group('AppErrorBoundary', () {
    testWidgets(
      'installGlobalHooks catches widget build failure, logs, copies details, and triggers Back to Home',
      (tester) async {
        final previousOnError = FlutterError.onError;
        final previousPlatformError = PlatformDispatcher.instance.onError;
        final previousErrorWidgetBuilder = ErrorWidget.builder;

        addTearDown(() {
          FlutterError.onError = previousOnError;
          PlatformDispatcher.instance.onError = previousPlatformError;
          ErrorWidget.builder = previousErrorWidgetBuilder;
        });

        final capturedErrors = <FlutterErrorDetails>[];
        var backToHomeCalled = false;
        String? copiedClipboard;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<dynamic, dynamic>;
            copiedClipboard = args['text'] as String?;
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        AppErrorBoundary.installGlobalHooks(
          onBackToHome: () => backToHomeCalled = true,
          onFlutterError: capturedErrors.add,
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: const Scaffold(
              body: _ThrowingBuildWidget(),
            ),
          ),
        );
        await tester.pump();

        expect(capturedErrors, isNotEmpty);
        expect(
          find.byKey(const Key('app_error_recovery_view')),
          findsOneWidget,
        );
        expect(find.text('Something went wrong'), findsOneWidget);
        expect(
          find.textContaining('Simulated widget render crash'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('error_boundary_copy_button')));
        await tester.pump();
        expect(copiedClipboard, contains('Simulated widget render crash'));
        expect(find.text('Copied'), findsOneWidget);

        await tester.tap(find.byKey(const Key('error_boundary_home_button')));
        await tester.pump();
        expect(backToHomeCalled, isTrue);
      },
    );

    testWidgets(
      'AppErrorBoundary captureError transitions to recovery UI in RU and reset restores child',
      (tester) async {
        final boundaryKey = GlobalKey<AppErrorBoundaryState>();
        var resetCallbackInvoked = false;

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ru'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: AppTheme.light(),
            home: AppErrorBoundary(
              key: boundaryKey,
              onBackToHome: () => resetCallbackInvoked = true,
              child: const Scaffold(
                body: Center(child: Text('Normal workspace')),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Normal workspace'), findsOneWidget);
        expect(find.byKey(const Key('app_error_recovery_view')), findsNothing);

        boundaryKey.currentState!.captureError(
          StateError('Boundary failure'),
          StackTrace.current,
        );
        await tester.pumpAndSettle();

        expect(find.text('Произошла ошибка интерфейса'), findsOneWidget);
        expect(find.text('Копировать детали'), findsOneWidget);
        expect(find.text('На главную'), findsOneWidget);

        await tester.tap(find.byKey(const Key('error_boundary_home_button')));
        await tester.pumpAndSettle();

        expect(resetCallbackInvoked, isTrue);
        expect(find.text('Normal workspace'), findsOneWidget);
        expect(find.byKey(const Key('app_error_recovery_view')), findsNothing);
      },
    );
  });

  group('UpdateController & Settings About UI', () {
    testWidgets(
      'Displays update available with RU/EN changelog, streams & verifies SHA-256, and launches installer',
      (tester) async {
        await configureViewport(tester);
        final db = await createReadyDb(tester);

        final tempUpdatesDir =
            Directory.systemTemp.createTempSync('patent_update_ui_test_');
        addTearDown(() {
          if (tempUpdatesDir.existsSync()) {
            tempUpdatesDir.deleteSync(recursive: true);
          }
        });

        final installerBytes = utf8.encode('MOCK-WINDOWS-INSTALLER-PAYLOAD-V120');
        final expectedSha256 = sha256.convert(installerBytes).toString();
        final installerStreamController = StreamController<List<int>>();
        addTearDown(() {
          if (!installerStreamController.isClosed) {
            unawaited(installerStreamController.close());
          }
        });

        final manifestJson = jsonEncode(<String, dynamic>{
          'version': '1.2.0',
          'releaseDate': '2026-12-17T00:00:00Z',
          'changelogRu': 'Добавлена поддержка пакетной выгрузки.',
          'changelogEn': 'Added batch export support.',
          'downloadUrl':
              'https://updates.example.org/PatentSearch-Setup-1.2.0.exe',
          'sha256': expectedSha256,
          'sizeBytes': installerBytes.length,
        });

        final mockClient = _FakeUpdateHttpClient((request) async {
          if (request.url.path.contains('update_manifest') &&
              request.url.path.endsWith('.json')) {
            return http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(manifestJson)),
              200,
            );
          }
          return http.StreamedResponse(
            installerStreamController.stream,
            200,
            contentLength: installerBytes.length,
          );
        });
        final updateService = UpdateService(httpClient: mockClient);
        final fakeLauncher = _FakeInstallerLauncher();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              updateServiceProvider.overrideWithValue(updateService),
              updateTargetDirectoryProvider.overrideWith(
                (ref) async => tempUpdatesDir,
              ),
              updateInstallerLauncherProvider.overrideWithValue(fakeLauncher),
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

        // Navigate to Settings (starts in Russian by default).
        await tester.tap(find.byKey(const Key('open_settings_button')));
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);

        // Check updates in RU -> displays RU changelog.
        final checkUpdatesBtn =
            find.byKey(const Key('settings_check_updates_button'));
        await tester.ensureVisible(checkUpdatesBtn);
        await tester.pumpAndSettle();
        await tester.tap(checkUpdatesBtn);
        await pumpUntilFound(
          tester,
          find.byKey(const Key('settings_update_available_card')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('settings_update_available_card')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Добавлена поддержка пакетной выгрузки.'),
          findsOneWidget,
        );

        // Switch locale to EN -> changelog updates to EN immediately.
        await tester.ensureVisible(find.text('EN'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('EN'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('settings_update_available_card')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Added batch export support.'), findsOneWidget);

        // Trigger download -> verify progress bar + Cancel button.
        final downloadBtn =
            find.byKey(const Key('settings_update_download_button'));
        await tester.tap(downloadBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final half = installerBytes.length ~/ 2;
        installerStreamController.add(installerBytes.sublist(0, half));

        final progressFinder =
            find.byKey(const Key('settings_update_progress_bar'));
        await pumpUntilFound(tester, progressFinder);
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        expect(progressFinder, findsOneWidget);
        expect(
          find.byKey(const Key('settings_update_cancel_button')),
          findsOneWidget,
        );

        // Complete stream -> SHA-256 verification succeeds and Launch Installer appears.
        installerStreamController.add(installerBytes.sublist(half));
        unawaited(installerStreamController.close());

        final readyBanner = find.byKey(const Key('settings_update_ready_banner'));
        await pumpUntilFound(tester, readyBanner);
        expect(readyBanner, findsOneWidget);

        final launchBtn =
            find.byKey(const Key('settings_launch_installer_button'));
        expect(launchBtn, findsOneWidget);
        await tester.ensureVisible(launchBtn);
        await tester.pumpAndSettle();
        await tester.tap(launchBtn);
        await tester.pumpAndSettle();

        expect(fakeLauncher.launchedFiles, hasLength(1));
        expect(
          fakeLauncher.launchedFiles.first.readAsBytesSync(),
          installerBytes,
        );
        expect(
          find.byKey(const Key('settings_update_launched_text')),
          findsOneWidget,
        );

        // Privacy Policy & Legal Disclaimer dialogs open cleanly.
        final privacyBtn =
            find.byKey(const Key('settings_privacy_policy_button'));
        await tester.ensureVisible(privacyBtn);
        await tester.pumpAndSettle();
        await tester.tap(privacyBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_privacy_policy_dialog')),
          findsOneWidget,
        );
        expect(find.textContaining('Zero telemetry'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('settings_legal_dialog_close_button')),
        );
        await tester.pumpAndSettle();

        final disclaimerBtn =
            find.byKey(const Key('settings_legal_disclaimer_button'));
        await tester.tap(disclaimerBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('settings_legal_disclaimer_dialog')),
          findsOneWidget,
        );
        expect(find.textContaining('Not legal advice'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('settings_legal_dialog_close_button')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'SHA-256 mismatch shows download error banner and hides Launch Installer',
      (tester) async {
        await configureViewport(tester);
        final db = await createReadyDb(tester);

        final tempUpdatesDir =
            Directory.systemTemp.createTempSync('patent_update_badsha_test_');
        addTearDown(() {
          if (tempUpdatesDir.existsSync()) {
            tempUpdatesDir.deleteSync(recursive: true);
          }
        });

        final manifestJson = jsonEncode(<String, dynamic>{
          'version': '1.2.1',
          'releaseDate': '2026-12-17T00:00:00Z',
          'changelogRu': 'Исправление ошибок',
          'changelogEn': 'Bug fixes',
          'downloadUrl':
              'https://updates.example.org/PatentSearch-Setup-1.2.1.exe',
          'sha256':
              'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          'sizeBytes': 12,
        });

        final mockClient = _FakeUpdateHttpClient((request) async {
          if (request.url.path.contains('update_manifest') &&
              request.url.path.endsWith('.json')) {
            return http.StreamedResponse(
              Stream<List<int>>.value(utf8.encode(manifestJson)),
              200,
            );
          }
          return http.StreamedResponse(
            Stream<List<int>>.value(utf8.encode('corrupted-exe')),
            200,
            contentLength: 13,
          );
        });

        await DriftSettingsRepository(db).setSetting('locale', 'en');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              updateServiceProvider.overrideWithValue(
                UpdateService(httpClient: mockClient),
              ),
              updateTargetDirectoryProvider.overrideWith(
                (ref) async => tempUpdatesDir,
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

        await tester.tap(find.byKey(const Key('open_settings_button')));
        await tester.pumpAndSettle();

        final checkBtn = find.byKey(const Key('settings_check_updates_button'));
        await tester.ensureVisible(checkBtn);
        await tester.pumpAndSettle();
        await tester.tap(checkBtn);
        await pumpUntilFound(
          tester,
          find.byKey(const Key('settings_update_available_card')),
        );
        await tester.pumpAndSettle();

        final downloadBtn =
            find.byKey(const Key('settings_update_download_button'));
        await tester.ensureVisible(downloadBtn);
        await tester.pumpAndSettle();
        await tester.tap(downloadBtn);

        final errorBanner =
            find.byKey(const Key('settings_update_download_error_banner'));
        await pumpUntilFound(tester, errorBanner);
        expect(errorBanner, findsOneWidget);
        expect(
          find.byKey(const Key('settings_launch_installer_button')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
