import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import 'language_pack.dart';
import 'translation_backend.dart';

class _SingleDigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

/// Manages local installation, streaming download, SHA-256 verification,
/// extraction, integrity checking, and deletion of offline language packs.
class LanguagePackManager {
  LanguagePackManager({
    required Directory packsDirectory,
    http.Client? httpClient,
    List<LanguagePackManifest>? catalog,
  })  : _packsDirectory = packsDirectory,
        _httpClient = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null,
        _catalog = List<LanguagePackManifest>.unmodifiable(
          catalog ?? defaultLanguagePackCatalog(),
        );

  final Directory _packsDirectory;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final List<LanguagePackManifest> _catalog;

  Directory get packsDirectory => _packsDirectory;
  List<LanguagePackManifest> get catalog => _catalog;

  static final RegExp _validPackIdRe = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$');

  static String _joinPath(String a, String b) {
    final sep = Platform.pathSeparator;
    if (a.endsWith(sep) || a.endsWith('/')) {
      return '$a$b';
    }
    return '$a$sep$b';
  }

  Directory _packDir(String packId) {
    if (!_validPackIdRe.hasMatch(packId) || packId.contains('..')) {
      throw ArgumentError.value(packId, 'packId', 'Invalid language pack ID.');
    }
    return Directory(_joinPath(_packsDirectory.path, packId));
  }

  /// Lists all catalog language packs along with their local installation status,
  /// plus any sideloaded packs found on disk that are not in the catalog.
  Future<List<LanguagePackInfo>> listPacks() async {
    final installedById = <String, InstalledLanguagePack>{};
    final corruptedById = <String, LanguagePackManifest>{};

    if (await _packsDirectory.exists()) {
      await for (final entity in _packsDirectory.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final dirName = _basename(entity.path);
        if (dirName.startsWith('.')) continue;

        final manifestFile = File(_joinPath(entity.path, 'manifest.json'));
        if (!await manifestFile.exists()) continue;

        try {
          final parsed = LanguagePackManifest.fromJson(
            jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>,
          );
          final isValid = await _verifyDirectoryIntegrity(entity, parsed);
          if (isValid) {
            final stat = await manifestFile.stat();
            installedById[parsed.packId] = InstalledLanguagePack(
              manifest: parsed,
              directoryPath: entity.path,
              installedAt: stat.modified.toUtc(),
              status: LanguagePackStatus.installed,
            );
          } else {
            corruptedById[parsed.packId] = parsed;
          }
        } catch (_) {
          // Ignore malformed manifest directories unless matched by catalog id.
        }
      }
    }

    final results = <LanguagePackInfo>[];
    final seenIds = <String>{};

    for (final entry in _catalog) {
      seenIds.add(entry.packId);
      final installed = installedById[entry.packId];
      if (installed != null) {
        results.add(
          LanguagePackInfo(
            manifest: entry.copyWith(
              version: installed.manifest.version,
              files: installed.manifest.files,
              totalUncompressedBytes:
                  installed.manifest.totalUncompressedBytes > 0
                      ? installed.manifest.totalUncompressedBytes
                      : entry.totalUncompressedBytes,
            ),
            status: LanguagePackStatus.installed,
            installedPack: installed,
          ),
        );
      } else if (corruptedById.containsKey(entry.packId)) {
        results.add(
          LanguagePackInfo(
            manifest: entry,
            status: LanguagePackStatus.corrupted,
          ),
        );
      } else {
        final dir = _packDir(entry.packId);
        final status = await _isAbsentOrPlaceholderDir(dir)
            ? LanguagePackStatus.notInstalled
            : LanguagePackStatus.corrupted;
        results.add(LanguagePackInfo(manifest: entry, status: status));
      }
    }

    for (final entry in installedById.entries) {
      if (seenIds.add(entry.key)) {
        results.add(
          LanguagePackInfo(
            manifest: entry.value.manifest,
            status: LanguagePackStatus.installed,
            installedPack: entry.value,
          ),
        );
      }
    }

    return List<LanguagePackInfo>.unmodifiable(results);
  }

  /// Returns the installed and verified pack for [packId] or for
  /// ([sourceLang], [targetLang]), or `null` if absent or corrupted.
  Future<InstalledLanguagePack?> getInstalledPack({
    String? packId,
    String? sourceLang,
    String? targetLang,
  }) async {
    if (packId != null && packId.trim().isNotEmpty) {
      return _loadVerifiedPackDir(_packDir(packId.trim()));
    }

    if (sourceLang == null || targetLang == null) {
      throw ArgumentError(
        'Either packId or both sourceLang and targetLang must be provided.',
      );
    }

    final src = sourceLang.trim().toLowerCase();
    final tgt = targetLang.trim().toLowerCase();
    final defaultId = 'patent-translator-$src-$tgt';
    final direct = await _loadVerifiedPackDir(_packDir(defaultId));
    if (direct != null) {
      return direct;
    }

    if (!await _packsDirectory.exists()) {
      return null;
    }

    await for (final entity in _packsDirectory.list(followLinks: false)) {
      if (entity is! Directory) continue;
      if (_basename(entity.path).startsWith('.')) continue;
      final loaded = await _loadVerifiedPackDir(entity);
      if (loaded != null &&
          loaded.manifest.srcLang == src &&
          loaded.manifest.tgtLang == tgt) {
        return loaded;
      }
    }
    return null;
  }

  Future<InstalledLanguagePack?> _loadVerifiedPackDir(Directory dir) async {
    if (!await dir.exists()) return null;
    final manifestFile = File(_joinPath(dir.path, 'manifest.json'));
    if (!await manifestFile.exists()) return null;
    try {
      final manifest = LanguagePackManifest.fromJson(
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>,
      );
      final valid = await _verifyDirectoryIntegrity(dir, manifest);
      if (!valid) return null;
      final stat = await manifestFile.stat();
      return InstalledLanguagePack(
        manifest: manifest,
        directoryPath: dir.path,
        installedAt: stat.modified.toUtc(),
        status: LanguagePackStatus.installed,
      );
    } catch (_) {
      return null;
    }
  }

  /// Downloads, SHA-256 verifies, and extracts the language pack described by
  /// [manifest], streaming [PackDownloadProgress] events.
  Stream<PackDownloadProgress> downloadPack(
    LanguagePackManifest manifest, {
    CancellationToken? cancellationToken,
  }) {
    late final StreamController<PackDownloadProgress> controller;
    StreamSubscription<List<int>>? responseSub;
    IOSink? fileSink;
    var closed = false;

    void safeAdd(PackDownloadProgress event) {
      if (!closed && !controller.isClosed) {
        controller.add(event);
      }
    }

    Future<void> safeClose() async {
      if (closed) return;
      closed = true;
      await responseSub?.cancel();
      try {
        await fileSink?.close();
      } catch (_) {}
      if (!controller.isClosed) {
        await controller.close();
      }
    }

    Future<void> run() async {
      final packId = manifest.packId;
      if (!_validPackIdRe.hasMatch(packId) || packId.contains('..')) {
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.error,
            errorMessage: 'Invalid language pack ID: $packId',
          ),
        );
        await safeClose();
        return;
      }

      final url = manifest.downloadUrl?.trim();
      if (url == null || url.isEmpty) {
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.error,
            errorMessage: 'No download URL configured for $packId.',
          ),
        );
        await safeClose();
        return;
      }

      final tmpRoot = Directory(_joinPath(_packsDirectory.path, '.tmp'));
      await tmpRoot.create(recursive: true);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final partFile = File(_joinPath(tmpRoot.path, '${packId}_$stamp.zip.part'));
      final stageDir = Directory(_joinPath(tmpRoot.path, '${packId}_$stamp'));

      void Function()? cancelListener;

      try {
        if (cancellationToken?.isCancelled ?? false) {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.cancelled,
              message: 'Download cancelled.',
            ),
          );
          return;
        }

        final request = http.Request('GET', Uri.parse(url));
        final response = await _httpClient.send(request);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.error,
              errorMessage:
                  'Download failed with HTTP ${response.statusCode} for $url.',
            ),
          );
          return;
        }

        final totalBytes =
            response.contentLength ?? manifest.archiveSizeBytes;
        var bytesReceived = 0;

        final digestSink = _SingleDigestSink();
        final hashSink = sha256.startChunkedConversion(digestSink);
        fileSink = partFile.openWrite();

        final downloadCompleter = Completer<void>();

        cancelListener = () {
          unawaited(responseSub?.cancel());
          if (!downloadCompleter.isCompleted) {
            downloadCompleter.completeError(const TranslationCancelledException());
          }
        };
        cancellationToken?.addListener(cancelListener);

        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.downloading,
            bytesReceived: 0,
            totalBytes: totalBytes,
            progress: 0.0,
            message: 'Downloading $packId...',
          ),
        );

        responseSub = response.stream.listen(
          (chunk) {
            if (cancellationToken?.isCancelled ?? false) {
              cancelListener?.call();
              return;
            }
            fileSink!.add(chunk);
            hashSink.add(chunk);
            bytesReceived += chunk.length;
            final downloadFraction = totalBytes > 0
                ? (bytesReceived / totalBytes).clamp(0.0, 1.0)
                : 0.5;
            safeAdd(
              PackDownloadProgress(
                packId: packId,
                status: LanguagePackStatus.downloading,
                bytesReceived: bytesReceived,
                totalBytes: totalBytes,
                progress: downloadFraction * 0.85,
                message: 'Downloading $packId...',
              ),
            );
          },
          onDone: () {
            if (!downloadCompleter.isCompleted) {
              downloadCompleter.complete();
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!downloadCompleter.isCompleted) {
              downloadCompleter.completeError(error, stackTrace);
            }
          },
          cancelOnError: true,
        );

        await downloadCompleter.future;
        await fileSink!.flush();
        await fileSink!.close();
        fileSink = null;
        hashSink.close();

        if (cancellationToken?.isCancelled ?? false) {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.cancelled,
              bytesReceived: bytesReceived,
              totalBytes: totalBytes,
              message: 'Download cancelled.',
            ),
          );
          return;
        }

        // Verify archive SHA-256.
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.verifying,
            bytesReceived: bytesReceived,
            totalBytes: totalBytes > 0 ? totalBytes : bytesReceived,
            progress: 0.88,
            message: 'Verifying SHA-256 checksum...',
          ),
        );

        final actualSha256 = digestSink.value.toString().toLowerCase();
        final expectedSha256 = manifest.archiveSha256?.trim().toLowerCase();
        if (expectedSha256 != null &&
            expectedSha256.isNotEmpty &&
            actualSha256 != expectedSha256) {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.error,
              bytesReceived: bytesReceived,
              totalBytes: totalBytes > 0 ? totalBytes : bytesReceived,
              progress: 0.88,
              errorMessage:
                  'SHA-256 checksum mismatch for $packId: expected $expectedSha256, got $actualSha256.',
            ),
          );
          return;
        }

        if (cancellationToken?.isCancelled ?? false) {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.cancelled,
              message: 'Extraction cancelled.',
            ),
          );
          return;
        }

        // Extract archive safely into staging directory.
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.extracting,
            bytesReceived: bytesReceived,
            totalBytes: totalBytes > 0 ? totalBytes : bytesReceived,
            progress: 0.92,
            message: 'Extracting language pack...',
          ),
        );

        await _extractZipSafely(partFile, stageDir, cancellationToken);

        // Verify extracted manifest & files if manifest.json is present, or
        // generate manifest.json for valid .argosmodel archives.
        final extractedManifestFile =
            File(_joinPath(stageDir.path, 'manifest.json'));
        final LanguagePackManifest extractedManifest;
        if (await extractedManifestFile.exists()) {
          extractedManifest = LanguagePackManifest.fromJson(
            jsonDecode(await extractedManifestFile.readAsString())
                as Map<String, dynamic>,
          );
          final verified =
              await _verifyDirectoryIntegrity(stageDir, extractedManifest);
          if (!verified) {
            safeAdd(
              PackDownloadProgress(
                packId: packId,
                status: LanguagePackStatus.error,
                errorMessage:
                    'Extracted language pack $packId failed file integrity verification.',
              ),
            );
            return;
          }
        } else if (await _looksLikeArgosModelDir(stageDir)) {
          extractedManifest = await _buildAndWriteLocalManifest(
            stageDir,
            baseManifest: manifest,
            archiveSizeBytes: bytesReceived,
            archiveSha256: actualSha256,
          );
          final verified =
              await _verifyDirectoryIntegrity(stageDir, extractedManifest);
          if (!verified) {
            safeAdd(
              PackDownloadProgress(
                packId: packId,
                status: LanguagePackStatus.error,
                errorMessage:
                    'Extracted language pack $packId failed file integrity verification.',
              ),
            );
            return;
          }
        } else {
          safeAdd(
            PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.error,
              errorMessage:
                  'Extracted language pack $packId is missing manifest.json.',
            ),
          );
          return;
        }

        final targetDir = _packDir(packId);
        if (await targetDir.exists()) {
          await targetDir.delete(recursive: true);
        }
        await stageDir.rename(targetDir.path);

        final installed = InstalledLanguagePack(
          manifest: extractedManifest.copyWith(
            downloadUrl: manifest.downloadUrl,
            archiveSizeBytes: bytesReceived,
            archiveSha256: actualSha256,
            displayName: manifest.displayName,
            description: manifest.description,
          ),
          directoryPath: targetDir.path,
          installedAt: DateTime.now().toUtc(),
          status: LanguagePackStatus.installed,
        );

        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.installed,
            bytesReceived: bytesReceived,
            totalBytes: totalBytes > 0 ? totalBytes : bytesReceived,
            progress: 1.0,
            message: 'Language pack installed.',
            installedPack: installed,
          ),
        );
      } on TranslationCancelledException {
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.cancelled,
            message: 'Download cancelled.',
          ),
        );
      } catch (error) {
        safeAdd(
          PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.error,
            errorMessage: error.toString(),
          ),
        );
      } finally {
        if (cancelListener != null) {
          cancellationToken?.removeListener(cancelListener);
        }
        try {
          await fileSink?.close();
        } catch (_) {}
        fileSink = null;
        if (await partFile.exists()) {
          try {
            await partFile.delete();
          } catch (_) {}
        }
        if (await stageDir.exists()) {
          try {
            await stageDir.delete(recursive: true);
          } catch (_) {}
        }
        await safeClose();
      }
    }

    controller = StreamController<PackDownloadProgress>(
      onListen: () {
        unawaited(run());
      },
      onCancel: () {
        cancellationToken?.cancel();
      },
    );

    return controller.stream;
  }

  Future<void> _extractZipSafely(
    File zipFile,
    Directory destinationDir,
    CancellationToken? cancellationToken,
  ) async {
    await destinationDir.create(recursive: true);
    final input = InputFileStream(zipFile.path);
    try {
      final archive = ZipDecoder().decodeStream(input, verify: true);
      final fileEntries = archive.where((e) => e.isFile).toList(growable: false);
      if (fileEntries.isEmpty) {
        throw const FormatException('Language pack archive is empty.');
      }

      // Detect if all entries live under a single root folder (e.g.
      // `patent-translator-en-ru-0.1.0/manifest.json`) so we unwrap it cleanly.
      String? commonPrefix;
      var hasTopLevelManifest = false;
      final firstSegments = <String>{};

      for (final entry in fileEntries) {
        if (entry.isSymbolicLink) {
          throw FormatException('Symlinks are not allowed in pack archive: ${entry.name}');
        }
        final norm = entry.name.replaceAll('\\', '/');
        if (norm == 'manifest.json') {
          hasTopLevelManifest = true;
        }
        final slashIdx = norm.indexOf('/');
        if (slashIdx > 0) {
          firstSegments.add(norm.substring(0, slashIdx));
        } else {
          firstSegments.add('');
        }
      }

      if (!hasTopLevelManifest &&
          firstSegments.length == 1 &&
          firstSegments.first.isNotEmpty) {
        final candidatePrefix = '${firstSegments.first}/';
        final hasNestedManifest = fileEntries.any(
          (e) =>
              e.name.replaceAll('\\', '/') == '${candidatePrefix}manifest.json',
        );
        final hasNestedArgosRoot = fileEntries.any((e) {
          final norm = e.name.replaceAll('\\', '/');
          return norm == '${candidatePrefix}metadata.json' ||
              norm == '${candidatePrefix}sentencepiece.model' ||
              norm.startsWith('${candidatePrefix}model/');
        });
        if (hasNestedManifest || hasNestedArgosRoot) {
          commonPrefix = candidatePrefix;
        }
      }

      final destRoot = destinationDir.absolute.path;

      for (final entry in fileEntries) {
        cancellationToken?.throwIfCancelled();
        var relPath = entry.name.replaceAll('\\', '/');
        if (commonPrefix != null && relPath.startsWith(commonPrefix)) {
          relPath = relPath.substring(commonPrefix.length);
        }
        if (relPath.isEmpty ||
            relPath.startsWith('/') ||
            relPath.contains(':') ||
            relPath.split('/').any((seg) => seg == '..' || seg == '.')) {
          throw FormatException('Unsafe archive entry path: ${entry.name}');
        }

        final outPath = _joinPath(
          destRoot,
          relPath.replaceAll('/', Platform.pathSeparator),
        );
        final outFile = File(outPath);
        await outFile.parent.create(recursive: true);
        final bytes = entry.readBytes();
        if (bytes != null) {
          await outFile.writeAsBytes(bytes, flush: true);
        }
      }
    } finally {
      await input.close();
    }
  }

  /// Verifies that the installed pack for [packId] has a valid `manifest.json`
  /// (`schemaVersion == 1`) and every listed file matches its expected
  /// `sizeBytes` and `sha256` digest.
  Future<bool> verifyPackIntegrity(String packId) async {
    final dir = _packDir(packId);
    if (!await dir.exists()) return false;
    final manifestFile = File(_joinPath(dir.path, 'manifest.json'));
    if (!await manifestFile.exists()) return false;
    try {
      final manifest = LanguagePackManifest.fromJson(
        jsonDecode(await manifestFile.readAsString()) as Map<String, dynamic>,
      );
      return await _verifyDirectoryIntegrity(dir, manifest);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _verifyDirectoryIntegrity(
    Directory dir,
    LanguagePackManifest manifest,
  ) async {
    if (manifest.schemaVersion != 1) {
      return false;
    }
    for (final entry in manifest.files) {
      final rel = entry.path.replaceAll('\\', '/');
      if (rel.isEmpty ||
          rel.startsWith('/') ||
          rel.contains(':') ||
          rel.split('/').any((seg) => seg == '..')) {
        return false;
      }
      final file = File(
        _joinPath(dir.path, rel.replaceAll('/', Platform.pathSeparator)),
      );
      if (!await file.exists()) {
        return false;
      }
      final length = await file.length();
      if (length != entry.sizeBytes) {
        return false;
      }
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString().toLowerCase() != entry.sha256.toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  /// Deletes the installed pack directory for [packId] from local storage.
  Future<bool> deletePack(String packId) async {
    final dir = _packDir(packId);
    if (!await dir.exists()) {
      return false;
    }
    await dir.delete(recursive: true);
    return true;
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }

  Future<bool> _isAbsentOrPlaceholderDir(Directory dir) async {
    if (!await dir.exists()) return true;
    final entities = await dir.list(followLinks: false).toList();
    if (entities.isEmpty) return true;
    return entities.every(
      (e) => e is File && _basename(e.path) == 'pack_info.json',
    );
  }

  Future<bool> _looksLikeArgosModelDir(Directory dir) async {
    if (await File(_joinPath(dir.path, 'metadata.json')).exists()) {
      return true;
    }
    if (await File(_joinPath(dir.path, 'sentencepiece.model')).exists()) {
      return true;
    }
    if (await Directory(_joinPath(dir.path, 'model')).exists()) {
      return true;
    }
    if (await File(_joinPath(dir.path, 'model.bin')).exists()) {
      return true;
    }
    return false;
  }

  Future<LanguagePackManifest> _buildAndWriteLocalManifest(
    Directory stageDir, {
    required LanguagePackManifest baseManifest,
    required int archiveSizeBytes,
    required String archiveSha256,
  }) async {
    final entries = <LanguagePackFileEntry>[];
    var totalUncompressed = 0;
    final rootPrefix = stageDir.path.endsWith(Platform.pathSeparator)
        ? stageDir.path
        : '${stageDir.path}${Platform.pathSeparator}';

    await for (final entity
        in stageDir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relNative = entity.path.startsWith(rootPrefix)
          ? entity.path.substring(rootPrefix.length)
          : _basename(entity.path);
      final rel = relNative.replaceAll('\\', '/');
      if (rel == 'manifest.json') continue;

      final size = await entity.length();
      final digest = await sha256.bind(entity.openRead()).first;
      totalUncompressed += size;
      entries.add(
        LanguagePackFileEntry(
          path: rel,
          sizeBytes: size,
          sha256: digest.toString().toLowerCase(),
        ),
      );
    }

    entries.sort((a, b) => a.path.compareTo(b.path));

    final generated = baseManifest.copyWith(
      schemaVersion: 1,
      totalUncompressedBytes: totalUncompressed,
      files: List<LanguagePackFileEntry>.unmodifiable(entries),
      downloadUrl: baseManifest.downloadUrl,
      archiveSizeBytes: archiveSizeBytes,
      archiveSha256: archiveSha256,
    );

    final manifestFile = File(_joinPath(stageDir.path, 'manifest.json'));
    await manifestFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(generated.toJson()),
      flush: true,
    );
    return generated;
  }

  static String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final trimmed = normalized.endsWith('/')
        ? normalized.substring(0, normalized.length - 1)
        : normalized;
    final idx = trimmed.lastIndexOf('/');
    return idx >= 0 ? trimmed.substring(idx + 1) : trimmed;
  }
}
