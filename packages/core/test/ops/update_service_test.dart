import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _MockStreamHttpClient extends http.BaseClient {
  _MockStreamHttpClient(this._handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _handler(request);
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('update_service_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('compareSemver', () {
    test('compares major, minor, patch, prerelease, and build metadata', () {
      expect(compareSemver('1.0.0', '1.0.0'), equals(0));
      expect(compareSemver('v1.2.3', '1.2.3+build.42'), equals(0));
      expect(compareSemver('1.2.4', '1.2.3'), greaterThan(0));
      expect(compareSemver('1.3.0', '1.2.9'), greaterThan(0));
      expect(compareSemver('2.0.0', '1.9.9'), greaterThan(0));
      expect(compareSemver('1.0.0', '1.0.1'), lessThan(0));

      // Prerelease precedence per SemVer 2.0.0
      expect(compareSemver('1.0.0-alpha.1', '1.0.0'), lessThan(0));
      expect(compareSemver('1.0.0', '1.0.0-rc.1'), greaterThan(0));
      expect(compareSemver('1.0.0-alpha.1', '1.0.0-alpha.2'), lessThan(0));
      expect(compareSemver('1.0.0-alpha.2', '1.0.0-alpha.10'), lessThan(0));
      expect(compareSemver('1.0.0-1', '1.0.0-beta'), lessThan(0));
      expect(compareSemver('1.0.0-alpha', '1.0.0-alpha.1'), lessThan(0));
    });

    test('throws FormatException on invalid version strings', () {
      expect(() => compareSemver('', '1.0.0'), throwsFormatException);
      expect(() => compareSemver('1.x.0', '1.0.0'), throwsFormatException);
    });
  });

  group('UpdateManifest', () {
    test('serializes and deserializes JSON cleanly', () {
      final manifest = UpdateManifest(
        version: '1.2.0',
        releaseDate: DateTime.utc(2026, 12, 16, 10, 30),
        changelogRu: 'Исправлены ошибки',
        changelogEn: 'Bug fixes',
        downloadUrl: 'https://updates.example.com/PatentSearch-1.2.0.exe',
        sha256: 'abc123',
        sizeBytes: 1024,
        mandatory: true,
        minSupportedVersion: '1.0.0',
      );

      final roundTrip = UpdateManifest.fromJson(manifest.toJson());
      expect(roundTrip, equals(manifest));
    });
  });

  group('UpdateService.checkForUpdates', () {
    test('reports upToDate when remote version <= currentVersion', () async {
      final manifestJson = jsonEncode(<String, dynamic>{
        'version': '1.2.0',
        'releaseDate': '2026-12-16T00:00:00Z',
        'changelogRu': 'Текущая версия',
        'changelogEn': 'Current release',
        'downloadUrl': 'https://updates.example.com/installer.exe',
        'sha256': 'deadbeef',
        'sizeBytes': 512,
        'mandatory': false,
      });

      final client = _MockStreamHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(manifestJson)),
          200,
        );
      });
      final service = UpdateService(httpClient: client);

      final result = await service.checkForUpdates(
        manifestUri: Uri.parse('https://updates.example.com/manifest.json'),
        currentVersion: '1.2.0',
      );

      expect(result.status, equals(UpdateCheckStatus.upToDate));
      expect(result.isUpToDate, isTrue);
      expect(result.isUpdateAvailable, isFalse);
      expect(result.manifest?.version, equals('1.2.0'));
    });

    test('reports updateAvailable and forced status when remote is newer', () async {
      final manifestJson = jsonEncode(<String, dynamic>{
        'version': '2.0.0',
        'releaseDate': '2026-12-16T00:00:00Z',
        'changelogRu': 'Крупное обновление',
        'changelogEn': 'Major update',
        'downloadUrl': 'https://updates.example.com/PatentSearch-2.0.0.exe',
        'sha256': 'deadbeef',
        'sizeBytes': 2048,
        'mandatory': false,
        'minSupportedVersion': '1.5.0',
      });

      final client = _MockStreamHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(utf8.encode(manifestJson)),
          200,
        );
      });
      final service = UpdateService(httpClient: client);

      final result = await service.checkForUpdates(
        manifestUri: Uri.parse('https://updates.example.com/manifest.json'),
        currentVersion: '1.4.0',
      );

      expect(result.status, equals(UpdateCheckStatus.updateAvailable));
      expect(result.isUpdateAvailable, isTrue);
      expect(result.requiresForcedUpdate, isTrue);
      expect(result.manifest?.changelogEn, equals('Major update'));
    });

    test('returns error status on HTTP failure', () async {
      final client = _MockStreamHttpClient((request) async {
        return http.StreamedResponse(const Stream<List<int>>.empty(), 503);
      });
      final service = UpdateService(httpClient: client);

      final result = await service.checkForUpdates(
        manifestUri: Uri.parse('https://updates.example.com/manifest.json'),
        currentVersion: '1.0.0',
      );

      expect(result.status, equals(UpdateCheckStatus.error));
      expect(result.hasError, isTrue);
      expect(result.errorMessage, contains('503'));
    });
  });

  group('UpdateService.downloadAndVerifyInstaller', () {
    test('streams progress, verifies SHA-256, and emits ready with file', () async {
      final payload = Uint8List.fromList(
        List<int>.generate(4096, (i) => i % 251),
      );
      final expectedHash = sha256.convert(payload).toString();

      final manifest = UpdateManifest(
        version: '1.3.0',
        releaseDate: DateTime.utc(2026, 12, 16),
        changelogRu: 'Обновление',
        changelogEn: 'Update',
        downloadUrl: 'https://updates.example.com/PatentSearchSetup-1.3.0.exe',
        sha256: expectedHash,
        sizeBytes: payload.length,
      );

      final client = _MockStreamHttpClient((request) async {
        final chunk1 = payload.sublist(0, 1500);
        final chunk2 = payload.sublist(1500);
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable(<List<int>>[chunk1, chunk2]),
          200,
          contentLength: payload.length,
        );
      });
      final service = UpdateService(httpClient: client);

      final events = await service
          .downloadAndVerifyInstaller(manifest: manifest, targetDir: tempDir)
          .toList();

      expect(
        events.map((e) => e.stage),
        containsAllInOrder(<UpdateDownloadStage>[
          UpdateDownloadStage.downloading,
          UpdateDownloadStage.verifying,
          UpdateDownloadStage.ready,
        ]),
      );

      final ready = events.last;
      expect(ready.stage, equals(UpdateDownloadStage.ready));
      expect(ready.progress, equals(1.0));
      expect(ready.bytesReceived, equals(payload.length));
      expect(ready.installerFile, isNotNull);
      expect(ready.installerFile!.existsSync(), isTrue);
      expect(ready.installerFile!.readAsBytesSync(), equals(payload));
    });

    test('deletes file and emits error when SHA-256 mismatches', () async {
      final payload = utf8.encode('corrupted-installer-payload');
      final manifest = UpdateManifest(
        version: '1.3.0',
        releaseDate: DateTime.utc(2026, 12, 16),
        changelogRu: 'Обновление',
        changelogEn: 'Update',
        downloadUrl: 'https://updates.example.com/PatentSearchSetup-1.3.0.exe',
        sha256: '0' * 64,
        sizeBytes: payload.length,
      );

      final client = _MockStreamHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(payload),
          200,
          contentLength: payload.length,
        );
      });
      final service = UpdateService(httpClient: client);

      final events = await service
          .downloadAndVerifyInstaller(manifest: manifest, targetDir: tempDir)
          .toList();

      expect(events.last.stage, equals(UpdateDownloadStage.error));
      expect(events.last.errorMessage, contains('SHA-256 checksum mismatch'));
      expect(tempDir.listSync(), isEmpty);
    });

    test('supports cancellation mid-download and cleans up partial file', () async {
      final chunk = List<int>.filled(1024, 65);
      final manifest = UpdateManifest(
        version: '1.3.0',
        releaseDate: DateTime.utc(2026, 12, 16),
        changelogRu: 'Обновление',
        changelogEn: 'Update',
        downloadUrl: 'https://updates.example.com/PatentSearchSetup-1.3.0.exe',
        sha256: sha256.convert(chunk).toString(),
        sizeBytes: chunk.length * 4,
      );

      final controller = StreamController<List<int>>();
      final client = _MockStreamHttpClient((request) async {
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: chunk.length * 4,
        );
      });
      final service = UpdateService(httpClient: client);
      final cancelToken = CancellationToken();

      final events = <UpdateDownloadProgress>[];
      final done = Completer<void>();

      service
          .downloadAndVerifyInstaller(
            manifest: manifest,
            targetDir: tempDir,
            cancelToken: cancelToken,
          )
          .listen(
            (event) {
              events.add(event);
              if (event.stage == UpdateDownloadStage.downloading &&
                  event.bytesReceived > 0 &&
                  !cancelToken.isCancelled) {
                cancelToken.cancel();
              }
            },
            onDone: done.complete,
          );

      controller.add(chunk);
      await done.future;
      await controller.close();

      expect(events.last.stage, equals(UpdateDownloadStage.cancelled));
      expect(tempDir.listSync(), isEmpty);
    });
  });
}
