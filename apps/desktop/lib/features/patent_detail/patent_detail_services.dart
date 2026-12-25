import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:patent_search_core/patent_search_core.dart';

/// Parses and validates an external HTTP/HTTPS URL, tolerating unescaped
/// lone `%` signs and non-ASCII/space characters while rejecting unsafe schemes.
Uri? parseSafeHttpUrl(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  Uri? uri = Uri.tryParse(trimmed);
  if (uri == null) {
    final sanitized = trimmed.replaceAllMapped(
      RegExp(r'%(?![0-9A-Fa-f]{2})'),
      (_) => '%25',
    );
    uri = Uri.tryParse(sanitized) ?? Uri.tryParse(Uri.encodeFull(sanitized));
  }
  if (uri == null ||
      !(uri.scheme == 'http' || uri.scheme == 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

/// Launches external HTTP/HTTPS URLs in the host OS browser.
abstract interface class ExternalUrlLauncher {
  Future<bool> launch(String url);
}

/// Windows implementation of [ExternalUrlLauncher] using `rundll32.exe`
/// `url.dll,FileProtocolHandler` so URLs containing `&` are not split or
/// interpreted by `cmd.exe`.
class WindowsExternalUrlLauncher implements ExternalUrlLauncher {
  const WindowsExternalUrlLauncher();

  @override
  Future<bool> launch(String url) async {
    final uri = parseSafeHttpUrl(url);
    if (uri == null) {
      return false;
    }
    try {
      final process = await Process.start(
        'rundll32.exe',
        <String>['url.dll,FileProtocolHandler', uri.toString()],
        runInShell: false,
      );
      final exitCode = await process.exitCode;
      return exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}

/// Streams a patent PDF file to disk with progress reporting and cancellation.
abstract interface class PdfDownloadService {
  Future<File> downloadPdf({
    required String url,
    required String destinationPath,
    void Function(double progress)? onProgress,
    CancellationToken? cancelToken,
  });
}

/// HTTP streaming [PdfDownloadService] backed by `package:http`.
class HttpPdfDownloadService implements PdfDownloadService {
  HttpPdfDownloadService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsClient;

  @override
  Future<File> downloadPdf({
    required String url,
    required String destinationPath,
    void Function(double progress)? onProgress,
    CancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException('PDF download cancelled before start.');
    }

    final uri = parseSafeHttpUrl(url);
    if (uri == null) {
      throw ArgumentError.value(url, 'url', 'Invalid HTTP/HTTPS PDF URL.');
    }

    final trimmedPath = destinationPath.trim();
    if (trimmedPath.isEmpty) {
      throw ArgumentError.value(
        destinationPath,
        'destinationPath',
        'Destination path must not be empty.',
      );
    }

    final request = http.Request('GET', uri);
    final response = await _httpClient.send(request);

    if (cancelToken?.isCancelled == true) {
      await response.stream.drain<void>();
      throw const ProviderCancelledException('PDF download cancelled.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.drain<void>();
      throw HttpException(
        'HTTP ${response.statusCode} while downloading PDF.',
        uri: uri,
      );
    }

    final targetFile = File(trimmedPath);
    await targetFile.parent.create(recursive: true);
    final partFile = File('${targetFile.path}.part');
    final sink = partFile.openWrite();

    final totalBytes = response.contentLength;
    var receivedBytes = 0;
    onProgress?.call(0.0);

    final completer = Completer<File>();
    StreamSubscription<List<int>>? subscription;
    var finalized = false;

    Future<void> cleanupPartFile() async {
      try {
        await sink.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
    }

    void onCancel() {
      if (finalized) return;
      finalized = true;
      unawaited(() async {
        await subscription?.cancel();
        await cleanupPartFile();
        if (!completer.isCompleted) {
          completer.completeError(
            const ProviderCancelledException('PDF download cancelled.'),
          );
        }
      }());
    }

    cancelToken?.addListener(onCancel);

    subscription = response.stream.listen(
      (chunk) {
        if (finalized) return;
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes != null && totalBytes > 0) {
          onProgress?.call((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (finalized) return;
        finalized = true;
        unawaited(() async {
          await cleanupPartFile();
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        }());
      },
      onDone: () {
        if (finalized) return;
        finalized = true;
        unawaited(() async {
          try {
            await sink.flush();
            await sink.close();
            if (await targetFile.exists()) {
              await targetFile.delete();
            }
            await partFile.rename(targetFile.path);
            onProgress?.call(1.0);
            if (!completer.isCompleted) {
              completer.complete(targetFile);
            }
          } catch (error, stackTrace) {
            await cleanupPartFile();
            if (!completer.isCompleted) {
              completer.completeError(error, stackTrace);
            }
          }
        }());
      },
      cancelOnError: true,
    );

    try {
      return await completer.future;
    } finally {
      cancelToken?.removeListener(onCancel);
    }
  }

  /// Closes the internal [http.Client] if owned by this service.
  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }
}

/// macOS implementation of [ExternalUrlLauncher] using `open <url>`.
class MacOsExternalUrlLauncher implements ExternalUrlLauncher {
  const MacOsExternalUrlLauncher();

  @override
  Future<bool> launch(String url) async {
    final uri = parseSafeHttpUrl(url);
    if (uri == null) {
      return false;
    }
    try {
      final executable =
          File('/usr/bin/open').existsSync() ? '/usr/bin/open' : 'open';
      final process = await Process.start(
        executable,
        <String>[uri.toString()],
        runInShell: false,
      );
      final exitCode = await process.exitCode;
      return exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}

/// Provides the platform [ExternalUrlLauncher] (overrideable in tests).
final externalUrlLauncherProvider = Provider<ExternalUrlLauncher>((ref) {
  if (Platform.isMacOS) {
    return const MacOsExternalUrlLauncher();
  }
  return const WindowsExternalUrlLauncher();
});

/// Provides the [PdfDownloadService] (overrideable in tests).
final pdfDownloadServiceProvider = Provider<PdfDownloadService>((ref) {
  final service = HttpPdfDownloadService();
  ref.onDispose(service.dispose);
  return service;
});
