import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Current desktop application semantic version.
const String kAppVersion = '1.0.0';

/// Optional build-time override passed via `--dart-define=UPDATE_MANIFEST_URL=...`.
const String kDefaultUpdateManifestUrlOverride =
    String.fromEnvironment('UPDATE_MANIFEST_URL');

/// Default remote update manifest URL for Windows releases.
const String kDefaultUpdateManifestUrl =
    'https://github.com/Dibor2000/planet-search/releases/latest/download/update_manifest.json';

/// Default remote update manifest URL for macOS 12+ releases.
const String kDefaultMacOsUpdateManifestUrl =
    'https://github.com/Dibor2000/planet-search/releases/latest/download/update_manifest_macos.json';

/// Default remote update manifest URL for macOS 11 (Big Sur) releases.
const String kDefaultMacOsBigSurUpdateManifestUrl =
    'https://github.com/Dibor2000/planet-search/releases/latest/download/update_manifest_macos_bigsur.json';

/// Selects the default update manifest [Uri] for the host OS and version.
Uri resolveDefaultUpdateManifestUri({
  required bool isMacOS,
  String osVersion = '',
  String envOverride = kDefaultUpdateManifestUrlOverride,
}) {
  final override = envOverride.trim();
  if (override.isNotEmpty) {
    return Uri.parse(override);
  }
  if (isMacOS) {
    if (RegExp(r'\b11(\.\d+)*\b').hasMatch(osVersion)) {
      return Uri.parse(kDefaultMacOsBigSurUpdateManifestUrl);
    }
    return Uri.parse(kDefaultMacOsUpdateManifestUrl);
  }
  return Uri.parse(kDefaultUpdateManifestUrl);
}

/// Launches a downloaded and SHA-256-verified desktop installer.
abstract interface class UpdateInstallerLauncher {
  Future<bool> launch(File installerFile);
}

/// Windows implementation of [UpdateInstallerLauncher] launching the installer directly.
class WindowsUpdateInstallerLauncher implements UpdateInstallerLauncher {
  const WindowsUpdateInstallerLauncher();

  @override
  Future<bool> launch(File installerFile) async {
    if (!await installerFile.exists()) {
      return false;
    }
    try {
      await Process.start(
        installerFile.path,
        const <String>[],
        mode: ProcessStartMode.detached,
        runInShell: false,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// macOS implementation of [UpdateInstallerLauncher] using `open <file>`.
class MacOsUpdateInstallerLauncher implements UpdateInstallerLauncher {
  const MacOsUpdateInstallerLauncher();

  @override
  Future<bool> launch(File installerFile) async {
    if (!await installerFile.exists()) {
      return false;
    }
    try {
      final executable =
          File('/usr/bin/open').existsSync() ? '/usr/bin/open' : 'open';
      await Process.start(
        executable,
        <String>[installerFile.path],
        mode: ProcessStartMode.detached,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Provides the [UpdateService] from `packages/core` (overridable in tests).
final updateServiceProvider = Provider<UpdateService>((ref) {
  final service = UpdateService();
  ref.onDispose(service.close);
  return service;
});

/// Provides the remote update manifest [Uri].
final updateManifestUriProvider = Provider<Uri>((ref) {
  return resolveDefaultUpdateManifestUri(
    isMacOS: Platform.isMacOS,
    osVersion: Platform.operatingSystemVersion,
  );
});

/// Provides the current application version string compared against remote manifests.
final updateCurrentVersionProvider = Provider<String>((ref) => kAppVersion);

/// Resolves `<appSupportDir>/updates` for downloaded installers.
final updateTargetDirectoryProvider = FutureProvider<Directory>((ref) async {
  try {
    final supportDir = await getApplicationSupportDirectory();
    final updatesDir = Directory(p.join(supportDir.path, 'updates'));
    await updatesDir.create(recursive: true);
    return updatesDir;
  } on MissingPluginException {
    final fallback = Directory(
      p.join(Directory.systemTemp.path, 'patent_search_updates'),
    );
    await fallback.create(recursive: true);
    return fallback;
  }
});

/// Provides the injectable [UpdateInstallerLauncher] (overridable in tests).
final updateInstallerLauncherProvider =
    Provider<UpdateInstallerLauncher>((ref) {
  if (Platform.isMacOS) {
    return const MacOsUpdateInstallerLauncher();
  }
  return const WindowsUpdateInstallerLauncher();
});

/// Immutable UI state for desktop application update checks and installer downloads.
@immutable
class UpdateState {
  const UpdateState({
    this.isChecking = false,
    this.checkResult,
    this.downloadProgress,
    this.downloadedInstaller,
    this.downloadError,
    this.wasDownloadCancelled = false,
    this.isLaunchingInstaller = false,
    this.installerLaunched = false,
    this.launchError,
  });

  final bool isChecking;
  final UpdateCheckResult? checkResult;
  final UpdateDownloadProgress? downloadProgress;
  final File? downloadedInstaller;
  final String? downloadError;
  final bool wasDownloadCancelled;
  final bool isLaunchingInstaller;
  final bool installerLaunched;
  final String? launchError;

  bool get isUpToDate => checkResult?.isUpToDate == true;
  bool get isUpdateAvailable => checkResult?.isUpdateAvailable == true;
  UpdateManifest? get availableManifest =>
      isUpdateAvailable ? checkResult?.manifest : null;
  String? get checkError =>
      checkResult?.hasError == true ? checkResult?.errorMessage : null;
  bool get requiresForcedUpdate => checkResult?.requiresForcedUpdate == true;

  bool get isDownloading =>
      downloadProgress?.stage == UpdateDownloadStage.downloading ||
      downloadProgress?.stage == UpdateDownloadStage.verifying;

  bool get isVerifying =>
      downloadProgress?.stage == UpdateDownloadStage.verifying;

  UpdateState copyWith({
    bool? isChecking,
    UpdateCheckResult? checkResult,
    bool clearCheckResult = false,
    UpdateDownloadProgress? downloadProgress,
    bool clearDownloadProgress = false,
    File? downloadedInstaller,
    bool clearDownloadedInstaller = false,
    String? downloadError,
    bool clearDownloadError = false,
    bool? wasDownloadCancelled,
    bool? isLaunchingInstaller,
    bool? installerLaunched,
    String? launchError,
    bool clearLaunchError = false,
  }) {
    return UpdateState(
      isChecking: isChecking ?? this.isChecking,
      checkResult: clearCheckResult ? null : (checkResult ?? this.checkResult),
      downloadProgress: clearDownloadProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      downloadedInstaller: clearDownloadedInstaller
          ? null
          : (downloadedInstaller ?? this.downloadedInstaller),
      downloadError:
          clearDownloadError ? null : (downloadError ?? this.downloadError),
      wasDownloadCancelled: wasDownloadCancelled ?? this.wasDownloadCancelled,
      isLaunchingInstaller: isLaunchingInstaller ?? this.isLaunchingInstaller,
      installerLaunched: installerLaunched ?? this.installerLaunched,
      launchError: clearLaunchError ? null : (launchError ?? this.launchError),
    );
  }
}

/// Manages checking for application updates, streaming + SHA-256 verification,
/// cancellation, and launching the verified installer.
class UpdateController extends Notifier<UpdateState> {
  CancellationToken? _checkToken;
  CancellationToken? _downloadToken;
  StreamSubscription<UpdateDownloadProgress>? _downloadSub;
  bool _disposed = false;

  @override
  UpdateState build() {
    _disposed = false;
    ref.onDispose(_disposeTokens);
    return const UpdateState();
  }

  /// Queries [updateManifestUriProvider] via [UpdateService.checkForUpdates].
  Future<void> checkForUpdates() async {
    if (_disposed || state.isChecking) return;

    _checkToken?.cancel();
    final token = CancellationToken();
    _checkToken = token;

    state = state.copyWith(
      isChecking: true,
      clearCheckResult: true,
      clearDownloadError: true,
      clearLaunchError: true,
      installerLaunched: false,
      wasDownloadCancelled: false,
    );

    try {
      final service = ref.read(updateServiceProvider);
      final manifestUri = ref.read(updateManifestUriProvider);
      final currentVersion = ref.read(updateCurrentVersionProvider);

      final result = await service.checkForUpdates(
        manifestUri: manifestUri,
        currentVersion: currentVersion,
        cancelToken: token,
      );

      if (_disposed || !identical(_checkToken, token)) return;

      final previousVersion = state.availableManifest?.version;
      final nextVersion = result.manifest?.version;
      final versionChanged = previousVersion != nextVersion;

      state = state.copyWith(
        isChecking: false,
        checkResult: result,
        clearDownloadedInstaller: versionChanged,
        clearDownloadProgress: versionChanged,
      );
    } catch (error) {
      if (_disposed || !identical(_checkToken, token)) return;
      state = state.copyWith(
        isChecking: false,
        checkResult: UpdateCheckResult(
          status: UpdateCheckStatus.error,
          currentVersion: ref.read(updateCurrentVersionProvider),
          errorMessage: error.toString(),
        ),
      );
    }
  }

  /// Downloads and SHA-256-verifies the available update installer.
  Future<void> downloadAndVerifyUpdate() async {
    final manifest = state.availableManifest;
    if (_disposed || manifest == null || state.isDownloading) {
      return;
    }

    _downloadToken?.cancel();
    await _downloadSub?.cancel();
    final token = CancellationToken();
    _downloadToken = token;

    state = state.copyWith(
      downloadProgress: UpdateDownloadProgress(
        stage: UpdateDownloadStage.downloading,
        totalBytes: manifest.sizeBytes,
        progress: 0.0,
      ),
      clearDownloadedInstaller: true,
      clearDownloadError: true,
      clearLaunchError: true,
      installerLaunched: false,
      wasDownloadCancelled: false,
    );

    final completer = Completer<void>();

    try {
      final service = ref.read(updateServiceProvider);
      final targetDir = await ref.read(updateTargetDirectoryProvider.future);
      if (_disposed || token.isCancelled) {
        if (!completer.isCompleted) completer.complete();
        return;
      }

      _downloadSub = service
          .downloadAndVerifyInstaller(
            manifest: manifest,
            targetDir: targetDir,
            cancelToken: token,
          )
          .listen(
            (event) {
              if (_disposed || !identical(_downloadToken, token)) return;
              switch (event.stage) {
                case UpdateDownloadStage.downloading:
                case UpdateDownloadStage.verifying:
                  state = state.copyWith(downloadProgress: event);
                case UpdateDownloadStage.ready:
                  state = state.copyWith(
                    downloadProgress: event,
                    downloadedInstaller: event.installerFile,
                    clearDownloadError: true,
                    wasDownloadCancelled: false,
                  );
                case UpdateDownloadStage.error:
                  state = state.copyWith(
                    clearDownloadProgress: true,
                    clearDownloadedInstaller: true,
                    downloadError:
                        event.errorMessage ?? 'Update download failed.',
                    wasDownloadCancelled: false,
                  );
                case UpdateDownloadStage.cancelled:
                  state = state.copyWith(
                    clearDownloadProgress: true,
                    clearDownloadedInstaller: true,
                    clearDownloadError: true,
                    wasDownloadCancelled: true,
                  );
              }
            },
            onError: (Object error) {
              if (!_disposed && identical(_downloadToken, token)) {
                state = state.copyWith(
                  clearDownloadProgress: true,
                  clearDownloadedInstaller: true,
                  downloadError: error.toString(),
                );
              }
              if (!completer.isCompleted) completer.complete();
            },
            onDone: () {
              if (!completer.isCompleted) completer.complete();
            },
            cancelOnError: true,
          );

      await completer.future;
    } catch (error) {
      if (!_disposed && identical(_downloadToken, token)) {
        state = state.copyWith(
          clearDownloadProgress: true,
          clearDownloadedInstaller: true,
          downloadError: error.toString(),
        );
      }
    } finally {
      if (identical(_downloadToken, token)) {
        _downloadToken = null;
        _downloadSub = null;
      }
    }
  }

  /// Cancels an active update download.
  void cancelDownload() {
    _downloadToken?.cancel();
  }

  /// Launches the verified installer file via [updateInstallerLauncherProvider].
  Future<bool> launchInstaller() async {
    final installer = state.downloadedInstaller;
    if (_disposed || installer == null || state.isLaunchingInstaller) {
      return false;
    }

    state = state.copyWith(
      isLaunchingInstaller: true,
      clearLaunchError: true,
      installerLaunched: false,
    );

    try {
      final launcher = ref.read(updateInstallerLauncherProvider);
      final launched = await launcher.launch(installer);
      if (_disposed) return launched;
      state = state.copyWith(
        isLaunchingInstaller: false,
        installerLaunched: launched,
        launchError: launched ? null : 'launch_failed',
      );
      return launched;
    } catch (error) {
      if (_disposed) return false;
      state = state.copyWith(
        isLaunchingInstaller: false,
        installerLaunched: false,
        launchError: error.toString(),
      );
      return false;
    }
  }

  void _disposeTokens() {
    _disposed = true;
    _checkToken?.cancel();
    _downloadToken?.cancel();
    unawaited(_downloadSub?.cancel());
  }
}

/// Riverpod provider exposing [UpdateController] for the Settings About section.
final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);
