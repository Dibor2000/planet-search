import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/auth_controller.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/router.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/app/secure_key_storage.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_screen.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_services.dart';
import 'package:patent_search_desktop/features/settings/update_controller.dart';
import 'package:path/path.dart' as p;

class _SignedInAuthController extends AuthController {
  @override
  Future<AuthState> build() async => const AuthState(
        isFirstRunCompleted: true,
        isSessionEntered: true,
      );
}

void main() {
  group('MacOsSecureKeyStorage', () {
    test('reads existing key directly from macOS security CLI', () async {
      final calls = <(String, List<String>)>[];
      final storage = MacOsSecureKeyStorage(
        processRunner: (exe, args) async {
          calls.add((exe, args));
          return ProcessResult(0, 0, 'abcdef123456\n', '');
        },
        supportDirProvider: () async =>
            Directory.systemTemp.createTempSync('mac_key_test_'),
      );

      final key = await storage.getOrCreateKey();
      expect(key, equals('abcdef123456'));
      expect(calls, hasLength(1));
      expect(calls.first.$1, equals('/usr/bin/security'));
      expect(calls.first.$2, contains('find-generic-password'));
    });

    test('generates and writes 64-char hex key when Keychain entry is missing',
        () async {
      String? writtenKey;
      final storage = MacOsSecureKeyStorage(
        processRunner: (exe, args) async {
          if (args.contains('find-generic-password')) {
            return ProcessResult(0, 44, '', 'SecKeychainSearchCopyNext: item not found');
          }
          if (args.contains('add-generic-password')) {
            final idx = args.indexOf('-w');
            writtenKey = args[idx + 1];
            return ProcessResult(0, 0, '', '');
          }
          return ProcessResult(0, 0, '', '');
        },
        supportDirProvider: () async =>
            Directory.systemTemp.createTempSync('mac_key_test_'),
      );

      final key = await storage.getOrCreateKey();
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(key), isTrue);
      expect(writtenKey, equals(key));
    });

    test('falls back to app support key file if security CLI fails', () async {
      final tempDir = Directory.systemTemp.createTempSync('mac_key_fallback_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final storage = MacOsSecureKeyStorage(
        processRunner: (exe, args) async {
          if (exe == '/usr/bin/security') {
            return ProcessResult(0, 1, '', 'Keychain locked');
          }
          return ProcessResult(0, 0, '', '');
        },
        supportDirProvider: () async => tempDir,
      );

      final first = await storage.getOrCreateKey();
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(first), isTrue);

      final keyFile =
          File(p.join(tempDir.path, MacOsSecureKeyStorage.fallbackKeyFileName));
      expect(keyFile.existsSync(), isTrue);
      expect(keyFile.readAsStringSync().trim(), equals(first));

      // Second read returns the persisted fallback key.
      final second = await storage.getOrCreateKey();
      expect(second, equals(first));
    });

    test('mirrors Keychain-saved key to fallback file for lock recovery',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('mac_key_mirror_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      var keychainLocked = false;
      final storage = MacOsSecureKeyStorage(
        processRunner: (exe, args) async {
          if (keychainLocked) {
            return ProcessResult(0, 1, '', 'Keychain locked');
          }
          if (args.contains('find-generic-password')) {
            return ProcessResult(0, 44, '', 'item not found');
          }
          if (args.contains('add-generic-password')) {
            return ProcessResult(0, 0, '', '');
          }
          return ProcessResult(0, 0, '', '');
        },
        supportDirProvider: () async => tempDir,
      );

      final created = await storage.getOrCreateKey();
      final keyFile =
          File(p.join(tempDir.path, MacOsSecureKeyStorage.fallbackKeyFileName));
      expect(keyFile.existsSync(), isTrue);
      expect(keyFile.readAsStringSync().trim(), equals(created));

      keychainLocked = true;
      final recovered = await storage.getOrCreateKey();
      expect(recovered, equals(created));
    });
  });

  group('resolveDefaultUpdateManifestUri', () {
    test('selects manifest URL based on platform and macOS version', () {
      expect(
        resolveDefaultUpdateManifestUri(
          isMacOS: false,
          osVersion: 'Windows 11',
          envOverride: '',
        ).toString(),
        equals(kDefaultUpdateManifestUrl),
      );
      expect(
        resolveDefaultUpdateManifestUri(
          isMacOS: true,
          osVersion: 'Version 11.7.11 (Build 20G1443)',
          envOverride: '',
        ).toString(),
        equals(kDefaultMacOsBigSurUpdateManifestUrl),
      );
      expect(
        resolveDefaultUpdateManifestUri(
          isMacOS: true,
          osVersion: 'Version 15.2 (Build 24C101)',
          envOverride: '',
        ).toString(),
        equals(kDefaultMacOsUpdateManifestUrl),
      );
      expect(
        resolveDefaultUpdateManifestUri(
          isMacOS: true,
          osVersion: 'Version 11.7.11',
          envOverride: 'https://example.test/custom_manifest.json',
        ).toString(),
        equals('https://example.test/custom_manifest.json'),
      );
    });
  });

  group('macOS launchers', () {
    test('MacOsExternalUrlLauncher rejects non-HTTP/HTTPS URLs cleanly',
        () async {
      const launcher = MacOsExternalUrlLauncher();
      expect(await launcher.launch('file:///etc/passwd'), isFalse);
      expect(await launcher.launch('javascript:alert(1)'), isFalse);
      expect(await launcher.launch(''), isFalse);
    });

    test('MacOsUpdateInstallerLauncher returns false for missing file',
        () async {
      const launcher = MacOsUpdateInstallerLauncher();
      final missing = File(
        p.join(Directory.systemTemp.path, 'does_not_exist_12345.dmg'),
      );
      expect(await launcher.launch(missing), isFalse);
    });
  });

  group('parseSafeHttpUrl', () {
    test('accepts standard HTTPS URL', () {
      final uri = parseSafeHttpUrl('https://patents.google.com/patent/US123B2');
      expect(uri, isNotNull);
      expect(uri!.scheme, equals('https'));
      expect(uri.host, equals('patents.google.com'));
    });

    test('tolerates Cyrillic, spaces, and lone percent signs', () {
      final uri = parseSafeHttpUrl('https://ru.wikipedia.org/wiki/Тест 100%');
      expect(uri, isNotNull);
      expect(uri!.scheme, equals('https'));
      expect(uri.host, equals('ru.wikipedia.org'));
      expect(uri.toString(), contains('%25'));
    });

    test('rejects unsafe and invalid URLs', () {
      expect(parseSafeHttpUrl('file:///etc/passwd'), isNull);
      expect(parseSafeHttpUrl('javascript:alert(1)'), isNull);
      expect(parseSafeHttpUrl(''), isNull);
      expect(parseSafeHttpUrl('https://'), isNull);
    });
  });

  group('buildPatentDetailLocation and routerProvider', () {
    test('falls back cleanly when patent number is empty', () {
      expect(
        buildPatentDetailLocation('', fallbackId: 'fallback-42'),
        equals('/patent/fallback-42'),
      );
      expect(
        buildPatentDetailLocation('   ', fallbackId: '  '),
        equals('/patent/item'),
      );
    });

    testWidgets(
      'navigates to patent numbers containing %, truncated escapes, /, and Unicode',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            authControllerProvider.overrideWith(_SignedInAuthController.new),
            patentProvidersProvider.overrideWith(
              (ref) async => const <PatentProvider>[],
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const PatentSearchApp(),
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(routerProvider);
        final testNumbers = <String>[
          'WEB-100%',
          'SLUG-%D0%9F%D',
          '10.1038/s41586-020-2649-2',
          'Патент №123',
        ];

        for (final number in testNumbers) {
          unawaited(router.push(buildPatentDetailLocation(number)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Failed for $number');
          expect(
            find.byType(PatentDetailScreen),
            findsOneWidget,
            reason: 'Expected PatentDetailScreen for $number',
          );
          expect(
            find.textContaining('Illegal percent encoding'),
            findsNothing,
            reason: 'Unexpected URI error for $number',
          );
          router.pop();
          await tester.pumpAndSettle();
        }

        unawaited(
          router.push(buildPatentDetailLocation('', fallbackId: 'fallback-42')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(PatentDetailScreen), findsOneWidget);
        expect(find.textContaining('Illegal percent encoding'), findsNothing);
      },
    );
  });
}
