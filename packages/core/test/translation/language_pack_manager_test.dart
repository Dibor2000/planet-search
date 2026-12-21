import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _ChunkedMockHttpClient extends http.BaseClient {
  _ChunkedMockHttpClient(this._handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest request)
      _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return _handler(request);
  }
}

Uint8List _buildSamplePackZip({
  String packId = 'patent-translator-en-ru',
  String version = '0.1.0',
  bool wrapInRootDir = true,
  String? overrideFileSha256,
}) {
  final modelBytes = utf8.encode('MOCK_CT2_INT8_MODEL_WEIGHTS_' * 32);
  final spmBytes = utf8.encode('MOCK_SENTENCEPIECE_MODEL');
  final modelHash = overrideFileSha256 ?? sha256.convert(modelBytes).toString();
  final spmHash = sha256.convert(spmBytes).toString();

  final manifestMap = <String, dynamic>{
    'schemaVersion': 1,
    'packId': packId,
    'srcLang': 'en',
    'tgtLang': 'ru',
    'version': version,
    'baseModel': 'Helsinki-NLP/opus-mt-en-ru',
    'license': 'CC-BY-4.0',
    'commercialAllowed': true,
    'quantization': 'int8',
    'totalUncompressedBytes': modelBytes.length + spmBytes.length,
    'files': <Map<String, dynamic>>[
      <String, dynamic>{
        'path': 'ct2_model/model.bin',
        'sizeBytes': modelBytes.length,
        'sha256': modelHash,
      },
      <String, dynamic>{
        'path': 'tokenizer/source.spm',
        'sizeBytes': spmBytes.length,
        'sha256': spmHash,
      },
    ],
    'runtime': <String, dynamic>{
      'engine': 'ctranslate2',
      'beamSize': 4,
      'maxDecodingLength': 256,
    },
  };

  final prefix = wrapInRootDir ? '$packId-$version/' : '';
  final archive = Archive()
    ..addFile(
      ArchiveFile.string('${prefix}manifest.json', jsonEncode(manifestMap)),
    )
    ..addFile(ArchiveFile.bytes('${prefix}ct2_model/model.bin', modelBytes))
    ..addFile(ArchiveFile.bytes('${prefix}tokenizer/source.spm', spmBytes));

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _buildArgosModelZip({
  String rootFolder = 'translate-en_ru-1_9',
  bool wrapInRootDir = true,
}) {
  final metadataBytes = utf8.encode(
    jsonEncode(<String, dynamic>{
      'package_version': '1.9',
      'from_code': 'en',
      'to_code': 'ru',
    }),
  );
  final modelBytes = utf8.encode('ARGOS_CT2_INT8_MODEL_WEIGHTS_' * 16);
  final spmBytes = utf8.encode('ARGOS_SENTENCEPIECE_MODEL');

  final prefix = wrapInRootDir ? '$rootFolder/' : '';
  final archive = Archive()
    ..addFile(ArchiveFile.bytes('${prefix}metadata.json', metadataBytes))
    ..addFile(ArchiveFile.bytes('${prefix}model/model.bin', modelBytes))
    ..addFile(ArchiveFile.bytes('${prefix}sentencepiece.model', spmBytes));

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('lang_pack_mgr_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('defaultLanguagePackCatalog', () {
    test('contains OPUS-MT CC-BY-4.0 packs for en, ru, de, zh, ja with argos-net URLs', () {
      final catalog = defaultLanguagePackCatalog();
      final pairs = catalog.map((m) => m.pairKey).toList();
      expect(
        pairs,
        containsAll(<String>['en->ru', 'ru->en', 'de->en', 'zh->en', 'ja->en']),
      );
      for (final item in catalog) {
        expect(item.license, equals('CC-BY-4.0'));
        expect(item.commercialAllowed, isTrue);
        expect(item.quantization, equals('int8'));
        expect(item.baseModel, startsWith('Helsinki-NLP/opus-mt'));
        expect(item.downloadUrl, startsWith('https://argos-net.com/v1/'));
        expect(item.downloadUrl, endsWith('.argosmodel'));
        expect(item.downloadUrl, isNot(contains('releases.patentsearch.local')));
        expect(item.archiveSha256, equals(''));
      }
    });
  });

  group('LanguagePackManager', () {
    test('downloads with progress, verifies SHA-256, extracts, checks integrity, and deletes',
        () async {
      final zipBytes = _buildSamplePackZip();
      final zipSha256 = sha256.convert(zipBytes).toString();

      final client = _ChunkedMockHttpClient((request) async {
        final mid = zipBytes.length ~/ 2;
        final controller = StreamController<List<int>>();
        scheduleMicrotask(() async {
          controller.add(zipBytes.sublist(0, mid));
          await Future<void>.delayed(const Duration(milliseconds: 5));
          controller.add(zipBytes.sublist(mid));
          await controller.close();
        });
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: zipBytes.length,
        );
      });

      final manifest = LanguagePackManifest(
        packId: 'patent-translator-en-ru',
        srcLang: 'en',
        tgtLang: 'ru',
        version: '0.1.0',
        baseModel: 'Helsinki-NLP/opus-mt-en-ru',
        license: 'CC-BY-4.0',
        downloadUrl: 'https://example.test/en-ru.zip',
        archiveSizeBytes: zipBytes.length,
        archiveSha256: zipSha256,
      );

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: client,
        catalog: <LanguagePackManifest>[manifest],
      );

      final initialPacks = await manager.listPacks();
      expect(initialPacks, hasLength(1));
      expect(initialPacks.first.status, equals(LanguagePackStatus.notInstalled));

      final events = await manager.downloadPack(manifest).toList();
      expect(
        events.map((e) => e.status),
        containsAllInOrder(<LanguagePackStatus>[
          LanguagePackStatus.downloading,
          LanguagePackStatus.verifying,
          LanguagePackStatus.extracting,
          LanguagePackStatus.installed,
        ]),
      );
      expect(events.last.progress, equals(1.0));
      expect(events.last.installedPack, isNotNull);

      expect(await manager.verifyPackIntegrity('patent-translator-en-ru'), isTrue);

      final byId =
          await manager.getInstalledPack(packId: 'patent-translator-en-ru');
      final byLang =
          await manager.getInstalledPack(sourceLang: 'en', targetLang: 'ru');
      expect(byId, isNotNull);
      expect(byLang, isNotNull);
      expect(
        File('${byId!.directoryPath}${Platform.pathSeparator}ct2_model${Platform.pathSeparator}model.bin')
            .existsSync(),
        isTrue,
      );

      final listed = await manager.listPacks();
      expect(listed.first.status, equals(LanguagePackStatus.installed));

      // Tampering with extracted model file causes integrity verification to fail.
      final modelFile = File(
        '${byId.directoryPath}${Platform.pathSeparator}ct2_model${Platform.pathSeparator}model.bin',
      );
      await modelFile.writeAsString('CORRUPTED_BYTES');
      expect(await manager.verifyPackIntegrity('patent-translator-en-ru'), isFalse);
      expect(
        await manager.getInstalledPack(sourceLang: 'en', targetLang: 'ru'),
        isNull,
      );

      // Delete removes pack directory cleanly.
      expect(await manager.deletePack('patent-translator-en-ru'), isTrue);
      expect(await manager.deletePack('patent-translator-en-ru'), isFalse);
      final afterDelete = await manager.listPacks();
      expect(afterDelete.first.status, equals(LanguagePackStatus.notInstalled));
    });

    test('rejects archive on SHA-256 mismatch without leaving partial install',
        () async {
      final zipBytes = _buildSamplePackZip();
      final client = _ChunkedMockHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(zipBytes),
          200,
          contentLength: zipBytes.length,
        );
      });

      final manifest = LanguagePackManifest(
        packId: 'patent-translator-en-ru',
        srcLang: 'en',
        tgtLang: 'ru',
        version: '0.1.0',
        baseModel: 'Helsinki-NLP/opus-mt-en-ru',
        license: 'CC-BY-4.0',
        downloadUrl: 'https://example.test/en-ru.zip',
        archiveSizeBytes: zipBytes.length,
        archiveSha256: '0' * 64,
      );

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: client,
        catalog: <LanguagePackManifest>[manifest],
      );

      final events = await manager.downloadPack(manifest).toList();
      expect(events.last.status, equals(LanguagePackStatus.error));
      expect(events.last.errorMessage, contains('SHA-256'));
      expect(
        await manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        isNull,
      );
    });

    test('rejects pack when internal extracted file hash mismatches manifest',
        () async {
      final zipBytes = _buildSamplePackZip(overrideFileSha256: 'f' * 64);
      final zipSha256 = sha256.convert(zipBytes).toString();

      final client = _ChunkedMockHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(zipBytes),
          200,
          contentLength: zipBytes.length,
        );
      });

      final manifest = LanguagePackManifest(
        packId: 'patent-translator-en-ru',
        srcLang: 'en',
        tgtLang: 'ru',
        version: '0.1.0',
        baseModel: 'Helsinki-NLP/opus-mt-en-ru',
        license: 'CC-BY-4.0',
        downloadUrl: 'https://example.test/en-ru.zip',
        archiveSizeBytes: zipBytes.length,
        archiveSha256: zipSha256,
      );

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: client,
        catalog: <LanguagePackManifest>[manifest],
      );

      final events = await manager.downloadPack(manifest).toList();
      expect(events.last.status, equals(LanguagePackStatus.error));
      expect(events.last.errorMessage, contains('integrity'));
      expect(
        await manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        isNull,
      );
    });

    test('supports cancellation mid-download via CancellationToken', () async {
      final zipBytes = _buildSamplePackZip();
      final token = CancellationToken();

      final client = _ChunkedMockHttpClient((request) async {
        final controller = StreamController<List<int>>();
        final mid = zipBytes.length ~/ 2;
        scheduleMicrotask(() async {
          controller.add(zipBytes.sublist(0, mid));
          await Future<void>.delayed(const Duration(milliseconds: 25));
          if (!controller.isClosed) {
            controller.add(zipBytes.sublist(mid));
            await controller.close();
          }
        });
        return http.StreamedResponse(
          controller.stream,
          200,
          contentLength: zipBytes.length,
        );
      });

      final manifest = LanguagePackManifest(
        packId: 'patent-translator-en-ru',
        srcLang: 'en',
        tgtLang: 'ru',
        version: '0.1.0',
        baseModel: 'Helsinki-NLP/opus-mt-en-ru',
        license: 'CC-BY-4.0',
        downloadUrl: 'https://example.test/en-ru.zip',
        archiveSizeBytes: zipBytes.length,
        archiveSha256: sha256.convert(zipBytes).toString(),
      );

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: client,
        catalog: <LanguagePackManifest>[manifest],
      );

      final events = <PackDownloadProgress>[];
      await for (final event
          in manager.downloadPack(manifest, cancellationToken: token)) {
        events.add(event);
        if (event.status == LanguagePackStatus.downloading &&
            event.bytesReceived > 0) {
          token.cancel();
        }
      }

      expect(events.last.status, equals(LanguagePackStatus.cancelled));
      expect(
        await manager.getInstalledPack(packId: 'patent-translator-en-ru'),
        isNull,
      );
    });

    test('installs .argosmodel archive without manifest.json and generates local SHA-256 manifest',
        () async {
      final zipBytes = _buildArgosModelZip();
      final client = _ChunkedMockHttpClient((request) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(zipBytes),
          200,
          contentLength: zipBytes.length,
        );
      });

      const manifest = LanguagePackManifest(
        packId: 'patent-translator-en-ru',
        srcLang: 'en',
        tgtLang: 'ru',
        version: '1.9',
        baseModel: 'Helsinki-NLP/opus-mt-en-ru',
        license: 'CC-BY-4.0',
        downloadUrl: 'https://argos-net.com/v1/translate-en_ru-1_9.argosmodel',
        archiveSizeBytes: 195746693,
        archiveSha256: '',
      );

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: client,
        catalog: const <LanguagePackManifest>[manifest],
      );

      final events = await manager.downloadPack(manifest).toList();
      expect(events.last.status, equals(LanguagePackStatus.installed));
      expect(events.last.installedPack, isNotNull);
      expect(events.last.installedPack!.manifest.files, hasLength(3));

      expect(await manager.verifyPackIntegrity('patent-translator-en-ru'), isTrue);
      final packs = await manager.listPacks();
      expect(packs.single.status, equals(LanguagePackStatus.installed));
      expect(packs.single.isInstalled, isTrue);

      final installed =
          await manager.getInstalledPack(sourceLang: 'en', targetLang: 'ru');
      expect(installed, isNotNull);
      expect(
        File('${installed!.directoryPath}${Platform.pathSeparator}model${Platform.pathSeparator}model.bin')
            .existsSync(),
        isTrue,
      );
    });

    test('treats pack_info.json-only installer directories as notInstalled', () async {
      final placeholderDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}patent-translator-en-ru',
      );
      await placeholderDir.create(recursive: true);
      await File('${placeholderDir.path}${Platform.pathSeparator}pack_info.json')
          .writeAsString('{"packId":"patent-translator-en-ru"}');

      final manager = LanguagePackManager(
        packsDirectory: tempDir,
        httpClient: _ChunkedMockHttpClient(
          (_) async => http.StreamedResponse(const Stream.empty(), 404),
        ),
        catalog: defaultLanguagePackCatalog(),
      );

      final packs = await manager.listPacks();
      final enRu =
          packs.firstWhere((p) => p.manifest.packId == 'patent-translator-en-ru');
      expect(enRu.status, equals(LanguagePackStatus.notInstalled));
    });
  });
}
