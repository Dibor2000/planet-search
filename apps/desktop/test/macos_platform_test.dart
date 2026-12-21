import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:patent_search_desktop/app/secure_key_storage.dart';
import 'package:patent_search_desktop/features/patent_detail/patent_detail_services.dart';
import 'package:patent_search_desktop/features/settings/update_controller.dart';
import 'package:path/path.dart' as p;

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
}
