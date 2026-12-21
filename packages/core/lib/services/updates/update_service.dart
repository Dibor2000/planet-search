import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/patent_provider.dart';

class _SingleDigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}

class _UpdateCancelledException implements Exception {
  const _UpdateCancelledException();
}

/// Parsed release manifest describing an application update.
@immutable
class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.releaseDate,
    required this.changelogRu,
    required this.changelogEn,
    required this.downloadUrl,
    required this.sha256,
    required this.sizeBytes,
    this.mandatory = false,
    this.minSupportedVersion,
  });

  factory UpdateManifest.fromJson(Map<String, dynamic> json) {
    final version = (json['version'] as String?)?.trim();
    if (version == null || version.isEmpty) {
      throw const FormatException('UpdateManifest is missing "version".');
    }

    final rawReleaseDate = json['releaseDate'] as String?;
    if (rawReleaseDate == null || rawReleaseDate.trim().isEmpty) {
      throw const FormatException('UpdateManifest is missing "releaseDate".');
    }

    final downloadUrl = (json['downloadUrl'] as String?)?.trim();
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw const FormatException('UpdateManifest is missing "downloadUrl".');
    }

    final sha256 = (json['sha256'] as String?)?.trim();
    if (sha256 == null || sha256.isEmpty) {
      throw const FormatException('UpdateManifest is missing "sha256".');
    }

    final sizeRaw = json['sizeBytes'];
    if (sizeRaw is! num || sizeRaw < 0) {
      throw const FormatException('UpdateManifest has invalid "sizeBytes".');
    }

    final minSupportedRaw = json['minSupportedVersion'] as String?;
    final minSupported =
        minSupportedRaw != null && minSupportedRaw.trim().isNotEmpty
            ? minSupportedRaw.trim()
            : null;

    return UpdateManifest(
      version: version,
      releaseDate: DateTime.parse(rawReleaseDate).toUtc(),
      changelogRu: json['changelogRu'] as String? ?? '',
      changelogEn: json['changelogEn'] as String? ?? '',
      downloadUrl: downloadUrl,
      sha256: sha256,
      sizeBytes: sizeRaw.toInt(),
      mandatory: json['mandatory'] as bool? ?? false,
      minSupportedVersion: minSupported,
    );
  }

  final String version;
  final DateTime releaseDate;
  final String changelogRu;
  final String changelogEn;
  final String downloadUrl;
  final String sha256;
  final int sizeBytes;
  final bool mandatory;
  final String? minSupportedVersion;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'version': version,
      'releaseDate': releaseDate.toUtc().toIso8601String(),
      'changelogRu': changelogRu,
      'changelogEn': changelogEn,
      'downloadUrl': downloadUrl,
      'sha256': sha256,
      'sizeBytes': sizeBytes,
      'mandatory': mandatory,
      if (minSupportedVersion != null)
        'minSupportedVersion': minSupportedVersion,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UpdateManifest &&
        other.version == version &&
        other.releaseDate.toUtc() == releaseDate.toUtc() &&
        other.changelogRu == changelogRu &&
        other.changelogEn == changelogEn &&
        other.downloadUrl == downloadUrl &&
        other.sha256.toLowerCase() == sha256.toLowerCase() &&
        other.sizeBytes == sizeBytes &&
        other.mandatory == mandatory &&
        other.minSupportedVersion == minSupportedVersion;
  }

  @override
  int get hashCode => Object.hash(
        version,
        releaseDate.toUtc(),
        changelogRu,
        changelogEn,
        downloadUrl,
        sha256.toLowerCase(),
        sizeBytes,
        mandatory,
        minSupportedVersion,
      );

  @override
  String toString() =>
      'UpdateManifest(version: $version, releaseDate: ${releaseDate.toUtc().toIso8601String()}, '
      'mandatory: $mandatory, sizeBytes: $sizeBytes)';
}

/// Outcome status for an update manifest check.
enum UpdateCheckStatus {
  upToDate,
  updateAvailable,
  error,
}

/// Result returned by [UpdateService.checkForUpdates].
@immutable
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    required this.currentVersion,
    this.manifest,
    this.errorMessage,
    this.requiresForcedUpdate = false,
  });

  final UpdateCheckStatus status;
  final String currentVersion;
  final UpdateManifest? manifest;
  final String? errorMessage;
  final bool requiresForcedUpdate;

  bool get isUpdateAvailable => status == UpdateCheckStatus.updateAvailable;
  bool get isUpToDate => status == UpdateCheckStatus.upToDate;
  bool get hasError => status == UpdateCheckStatus.error;
}

/// Stages emitted during [UpdateService.downloadAndVerifyInstaller].
enum UpdateDownloadStage {
  downloading,
  verifying,
  ready,
  error,
  cancelled,
}

/// Progress event emitted while streaming and verifying an update installer.
@immutable
class UpdateDownloadProgress {
  const UpdateDownloadProgress({
    required this.stage,
    this.bytesReceived = 0,
    this.totalBytes = 0,
    this.progress = 0.0,
    this.installerFile,
    this.errorMessage,
    this.message,
  });

  final UpdateDownloadStage stage;
  final int bytesReceived;
  final int totalBytes;
  final double progress;
  final File? installerFile;
  final String? errorMessage;
  final String? message;
}

/// Compares two SemVer strings (`a` vs `b`), returning `-1`, `0`, or `1`.
///
/// Accepts optional leading `v`/`V`, ignores `+build` metadata per SemVer 2.0.0,
/// and supports `-prerelease` identifiers.
int compareSemver(String a, String b) {
  final parsedA = _ParsedSemver.parse(a);
  final parsedB = _ParsedSemver.parse(b);
  return parsedA.compareTo(parsedB);
}

class _ParsedSemver implements Comparable<_ParsedSemver> {
  const _ParsedSemver({
    required this.major,
    required this.minor,
    required this.patch,
    required this.prerelease,
  });

  factory _ParsedSemver.parse(String input) {
    var raw = input.trim();
    if (raw.isEmpty) {
      throw FormatException('Invalid semantic version: "$input".');
    }
    if (raw.startsWith('v') || raw.startsWith('V')) {
      raw = raw.substring(1);
    }

    // Build metadata (+...) does not participate in precedence.
    final plusIndex = raw.indexOf('+');
    if (plusIndex >= 0) {
      raw = raw.substring(0, plusIndex);
    }

    String corePart = raw;
    List<String> prerelease = const <String>[];
    final dashIndex = raw.indexOf('-');
    if (dashIndex >= 0) {
      corePart = raw.substring(0, dashIndex);
      final prePart = raw.substring(dashIndex + 1);
      if (prePart.isEmpty) {
        throw FormatException('Invalid prerelease in version: "$input".');
      }
      prerelease = prePart.split('.');
      if (prerelease.any((segment) => segment.isEmpty)) {
        throw FormatException('Invalid prerelease in version: "$input".');
      }
    }

    final coreSegments = corePart.split('.');
    if (coreSegments.isEmpty || coreSegments.length > 3) {
      throw FormatException('Invalid semantic version: "$input".');
    }

    int parsePart(int index) {
      if (index >= coreSegments.length) return 0;
      final segment = coreSegments[index];
      final value = int.tryParse(segment);
      if (value == null || value < 0) {
        throw FormatException('Invalid version component "$segment" in "$input".');
      }
      return value;
    }

    return _ParsedSemver(
      major: parsePart(0),
      minor: parsePart(1),
      patch: parsePart(2),
      prerelease: prerelease,
    );
  }

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;

  @override
  int compareTo(_ParsedSemver other) {
    if (major != other.major) return major < other.major ? -1 : 1;
    if (minor != other.minor) return minor < other.minor ? -1 : 1;
    if (patch != other.patch) return patch < other.patch ? -1 : 1;

    final aEmpty = prerelease.isEmpty;
    final bEmpty = other.prerelease.isEmpty;
    if (aEmpty && bEmpty) return 0;
    if (aEmpty) return 1;
    if (bEmpty) return -1;

    final minLen =
        prerelease.length < other.prerelease.length ? prerelease.length : other.prerelease.length;
    for (var i = 0; i < minLen; i++) {
      final segA = prerelease[i];
      final segB = other.prerelease[i];
      if (segA == segB) continue;

      final numA = int.tryParse(segA);
      final numB = int.tryParse(segB);
      if (numA != null && numB != null) {
        return numA < numB ? -1 : 1;
      }
      if (numA != null) return -1;
      if (numB != null) return 1;
      return segA.compareTo(segB) < 0 ? -1 : 1;
    }

    if (prerelease.length == other.prerelease.length) return 0;
    return prerelease.length < other.prerelease.length ? -1 : 1;
  }
}

/// Checks remote update manifests and streams/verifies desktop installers.
class UpdateService {
  UpdateService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client(),
        _ownsHttpClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// Closes the underlying [http.Client] if owned by this service.
  void close() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }

  /// Fetches and parses [manifestUri], comparing the remote version against [currentVersion].
  Future<UpdateCheckResult> checkForUpdates({
    required Uri manifestUri,
    required String currentVersion,
    CancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: 'Update check cancelled.',
      );
    }

    StreamSubscription<List<int>>? bodySub;
    void Function()? cancelListener;

    try {
      final request = http.Request('GET', manifestUri);
      final response = await _httpClient.send(request);

      if (cancelToken?.isCancelled ?? false) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: 'Update check cancelled.',
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage:
              'Failed to fetch update manifest: HTTP ${response.statusCode}.',
        );
      }

      final completer = Completer<List<int>>();
      final bytesBuilder = BytesBuilder(copy: false);

      cancelListener = () {
        unawaited(bodySub?.cancel());
        if (!completer.isCompleted) {
          completer.completeError(const _UpdateCancelledException());
        }
      };
      cancelToken?.addListener(cancelListener);

      bodySub = response.stream.listen(
        bytesBuilder.add,
        onDone: () {
          if (!completer.isCompleted) {
            completer.complete(bytesBuilder.takeBytes());
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        },
        cancelOnError: true,
      );

      final rawBytes = await completer.future;
      final decoded = jsonDecode(utf8.decode(rawBytes));
      if (decoded is! Map<String, dynamic>) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: currentVersion,
          errorMessage: 'Update manifest JSON must be an object.',
        );
      }

      final manifest = UpdateManifest.fromJson(decoded);
      final comparison = compareSemver(manifest.version, currentVersion);
      if (comparison > 0) {
        final belowMinSupported = manifest.minSupportedVersion != null &&
            compareSemver(currentVersion, manifest.minSupportedVersion!) < 0;
        return UpdateCheckResult(
          status: UpdateCheckStatus.updateAvailable,
          currentVersion: currentVersion,
          manifest: manifest,
          requiresForcedUpdate: manifest.mandatory || belowMinSupported,
        );
      }

      return UpdateCheckResult(
        status: UpdateCheckStatus.upToDate,
        currentVersion: currentVersion,
        manifest: manifest,
      );
    } on _UpdateCancelledException {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: 'Update check cancelled.',
      );
    } catch (error) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        currentVersion: currentVersion,
        errorMessage: error.toString(),
      );
    } finally {
      if (cancelListener != null) {
        cancelToken?.removeListener(cancelListener);
      }
      await bodySub?.cancel();
    }
  }

  /// Streams installer bytes into [targetDir], verifies SHA-256 against [manifest],
  /// and deletes any partial or corrupted file on mismatch or cancellation.
  Stream<UpdateDownloadProgress> downloadAndVerifyInstaller({
    required UpdateManifest manifest,
    required Directory targetDir,
    CancellationToken? cancelToken,
  }) {
    late final StreamController<UpdateDownloadProgress> controller;
    var streamDisposed = false;
    var completedNormally = false;
    var subscriberCancelled = false;

    void safeAdd(UpdateDownloadProgress event) {
      if (!streamDisposed && !controller.isClosed) {
        controller.add(event);
      }
    }

    Future<void> safeClose() async {
      if (!streamDisposed && !controller.isClosed) {
        streamDisposed = true;
        await controller.close();
      }
    }

    void Function()? onSubscriberCancel;

    Future<void> run() async {
      StreamSubscription<List<int>>? responseSub;
      IOSink? fileSink;
      void Function()? cancelListener;
      File? partFile;
      File? targetFile;

      try {
        if (cancelToken?.isCancelled ?? false) {
          safeAdd(
            const UpdateDownloadProgress(
              stage: UpdateDownloadStage.cancelled,
              message: 'Update download cancelled.',
            ),
          );
          return;
        }

        final downloadUri = Uri.tryParse(manifest.downloadUrl.trim());
        if (downloadUri == null || !downloadUri.hasScheme) {
          safeAdd(
            UpdateDownloadProgress(
              stage: UpdateDownloadStage.error,
              errorMessage: 'Invalid download URL: ${manifest.downloadUrl}',
            ),
          );
          return;
        }

        final expectedSha256 = manifest.sha256.trim().toLowerCase();
        if (expectedSha256.isEmpty) {
          safeAdd(
            const UpdateDownloadProgress(
              stage: UpdateDownloadStage.error,
              errorMessage: 'Update manifest is missing expected SHA-256 hash.',
            ),
          );
          return;
        }

        await targetDir.create(recursive: true);

        final fileName = _resolveInstallerFileName(downloadUri, manifest.version);
        targetFile = File(_joinPath(targetDir.path, fileName));
        partFile = File('${targetFile.path}.part');
        if (await partFile.exists()) {
          await partFile.delete();
        }

        final request = http.Request('GET', downloadUri);
        final response = await _httpClient.send(request);

        if ((cancelToken?.isCancelled ?? false) || subscriberCancelled) {
          safeAdd(
            const UpdateDownloadProgress(
              stage: UpdateDownloadStage.cancelled,
              message: 'Update download cancelled.',
            ),
          );
          return;
        }

        if (response.statusCode < 200 || response.statusCode >= 300) {
          safeAdd(
            UpdateDownloadProgress(
              stage: UpdateDownloadStage.error,
              errorMessage:
                  'Installer download failed with HTTP ${response.statusCode}.',
            ),
          );
          return;
        }

        final totalBytes = response.contentLength ?? manifest.sizeBytes;
        var bytesReceived = 0;

        final digestSink = _SingleDigestSink();
        final hashSink = sha256.startChunkedConversion(digestSink);
        fileSink = partFile.openWrite();

        final downloadCompleter = Completer<void>();

        void abortDownload() {
          unawaited(responseSub?.cancel());
          if (!downloadCompleter.isCompleted) {
            downloadCompleter.completeError(const _UpdateCancelledException());
          }
        }

        cancelListener = abortDownload;
        onSubscriberCancel = abortDownload;
        cancelToken?.addListener(cancelListener);

        safeAdd(
          UpdateDownloadProgress(
            stage: UpdateDownloadStage.downloading,
            bytesReceived: 0,
            totalBytes: totalBytes,
            progress: 0.0,
            message: 'Downloading update ${manifest.version}...',
          ),
        );

        responseSub = response.stream.listen(
          (chunk) {
            if ((cancelToken?.isCancelled ?? false) || subscriberCancelled) {
              abortDownload();
              return;
            }
            fileSink!.add(chunk);
            hashSink.add(chunk);
            bytesReceived += chunk.length;
            final fraction = totalBytes > 0
                ? (bytesReceived / totalBytes).clamp(0.0, 1.0)
                : 0.5;
            safeAdd(
              UpdateDownloadProgress(
                stage: UpdateDownloadStage.downloading,
                bytesReceived: bytesReceived,
                totalBytes: totalBytes,
                progress: fraction * 0.9,
                message: 'Downloading update ${manifest.version}...',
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
        await fileSink.flush();
        await fileSink.close();
        fileSink = null;
        hashSink.close();

        if ((cancelToken?.isCancelled ?? false) || subscriberCancelled) {
          safeAdd(
            UpdateDownloadProgress(
              stage: UpdateDownloadStage.cancelled,
              bytesReceived: bytesReceived,
              totalBytes: totalBytes,
              message: 'Update download cancelled.',
            ),
          );
          return;
        }

        final effectiveTotal = totalBytes > 0 ? totalBytes : bytesReceived;
        safeAdd(
          UpdateDownloadProgress(
            stage: UpdateDownloadStage.verifying,
            bytesReceived: bytesReceived,
            totalBytes: effectiveTotal,
            progress: 0.95,
            message: 'Verifying SHA-256 checksum...',
          ),
        );

        final actualSha256 = digestSink.value.toString().toLowerCase();
        if (actualSha256 != expectedSha256) {
          await _deleteIfExists(partFile);
          await _deleteIfExists(targetFile);
          safeAdd(
            UpdateDownloadProgress(
              stage: UpdateDownloadStage.error,
              bytesReceived: bytesReceived,
              totalBytes: effectiveTotal,
              progress: 0.95,
              errorMessage:
                  'SHA-256 checksum mismatch: expected $expectedSha256, got $actualSha256.',
            ),
          );
          return;
        }

        if ((cancelToken?.isCancelled ?? false) || subscriberCancelled) {
          await _deleteIfExists(partFile);
          safeAdd(
            UpdateDownloadProgress(
              stage: UpdateDownloadStage.cancelled,
              bytesReceived: bytesReceived,
              totalBytes: effectiveTotal,
              message: 'Update download cancelled.',
            ),
          );
          return;
        }

        await _deleteIfExists(targetFile);
        final readyFile = await partFile.rename(targetFile.path);
        partFile = null;
        completedNormally = true;

        safeAdd(
          UpdateDownloadProgress(
            stage: UpdateDownloadStage.ready,
            bytesReceived: bytesReceived,
            totalBytes: effectiveTotal,
            progress: 1.0,
            installerFile: readyFile,
            message: 'Update ${manifest.version} verified and ready.',
          ),
        );
      } on _UpdateCancelledException {
        safeAdd(
          const UpdateDownloadProgress(
            stage: UpdateDownloadStage.cancelled,
            message: 'Update download cancelled.',
          ),
        );
      } catch (error) {
        safeAdd(
          UpdateDownloadProgress(
            stage: UpdateDownloadStage.error,
            errorMessage: error.toString(),
          ),
        );
      } finally {
        if (cancelListener != null) {
          cancelToken?.removeListener(cancelListener);
        }
        try {
          await responseSub?.cancel();
        } catch (_) {}
        try {
          await fileSink?.close();
        } catch (_) {}
        fileSink = null;
        if (!completedNormally) {
          await _deleteIfExists(partFile);
        }
        await safeClose();
      }
    }

    controller = StreamController<UpdateDownloadProgress>(
      onListen: () {
        unawaited(run());
      },
      onCancel: () {
        if (!completedNormally) {
          subscriberCancelled = true;
          onSubscriberCancel?.call();
        }
      },
    );

    return controller.stream;
  }

  static Future<void> _deleteIfExists(File? file) async {
    if (file == null) return;
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  static String _resolveInstallerFileName(Uri uri, String version) {
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.isNotEmpty) {
      final candidate = segments.last
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          .trim();
      if (candidate.isNotEmpty && candidate != '.' && candidate != '..') {
        return candidate;
      }
    }
    final safeVersion = version.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return 'patent_search_${safeVersion}_installer.bin';
  }

  static String _joinPath(String dirPath, String fileName) {
    final sep = Platform.pathSeparator;
    if (dirPath.endsWith(sep) || dirPath.endsWith('/')) {
      return '$dirPath$fileName';
    }
    return '$dirPath$sep$fileName';
  }
}
