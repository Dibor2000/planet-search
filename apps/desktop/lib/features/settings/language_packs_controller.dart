import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/translation_providers.dart';

/// Immutable UI state for managing offline translation language packs.
@immutable
class LanguagePacksState {
  const LanguagePacksState({
    this.packs = const <LanguagePackInfo>[],
    this.activeDownloads = const <String, PackDownloadProgress>{},
    this.packErrors = const <String, String>{},
    this.deletingPackIds = const <String>{},
  });

  final List<LanguagePackInfo> packs;
  final Map<String, PackDownloadProgress> activeDownloads;
  final Map<String, String> packErrors;
  final Set<String> deletingPackIds;

  PackDownloadProgress? downloadFor(String packId) => activeDownloads[packId];
  String? errorFor(String packId) => packErrors[packId];
  bool isDeleting(String packId) => deletingPackIds.contains(packId);

  LanguagePacksState copyWith({
    List<LanguagePackInfo>? packs,
    Map<String, PackDownloadProgress>? activeDownloads,
    Map<String, String>? packErrors,
    Set<String>? deletingPackIds,
  }) {
    return LanguagePacksState(
      packs: packs != null
          ? List<LanguagePackInfo>.unmodifiable(packs)
          : this.packs,
      activeDownloads: activeDownloads != null
          ? Map<String, PackDownloadProgress>.unmodifiable(activeDownloads)
          : this.activeDownloads,
      packErrors: packErrors != null
          ? Map<String, String>.unmodifiable(packErrors)
          : this.packErrors,
      deletingPackIds: deletingPackIds != null
          ? Set<String>.unmodifiable(deletingPackIds)
          : this.deletingPackIds,
    );
  }
}

/// Manages listing, downloading (with progress and cancellation), error
/// reporting, and deleting offline translation language packs.
class LanguagePacksController extends AsyncNotifier<LanguagePacksState> {
  final Map<String, CancellationToken> _activeTokens =
      <String, CancellationToken>{};
  final Map<String, StreamSubscription<PackDownloadProgress>> _activeSubs =
      <String, StreamSubscription<PackDownloadProgress>>{};
  bool _disposed = false;

  @override
  Future<LanguagePacksState> build() async {
    _disposed = false;
    ref.onDispose(_disposeDownloads);

    final manager = await ref.watch(languagePackManagerProvider.future);
    final packs = await manager.listPacks();
    return LanguagePacksState(packs: packs);
  }

  /// Reloads the catalog and local installation status from disk.
  Future<void> refresh() async {
    final manager = await ref.read(languagePackManagerProvider.future);
    final packs = await manager.listPacks();
    if (_disposed) {
      return;
    }
    final current = state.valueOrNull;
    if (current == null) {
      state = AsyncData(LanguagePacksState(packs: packs));
    } else {
      state = AsyncData(current.copyWith(packs: packs));
    }
  }

  /// Downloads, verifies (SHA-256), and installs [manifest] while streaming
  /// live progress updates into [LanguagePacksState.activeDownloads].
  Future<void> downloadPack(LanguagePackManifest manifest) async {
    final packId = manifest.packId;
    if (_activeTokens.containsKey(packId)) {
      return;
    }

    final token = CancellationToken();
    _activeTokens[packId] = token;

    final initial = state.valueOrNull;
    if (initial != null && !_disposed) {
      final nextErrors = Map<String, String>.from(initial.packErrors)
        ..remove(packId);
      final nextDownloads =
          Map<String, PackDownloadProgress>.from(initial.activeDownloads)
            ..[packId] = PackDownloadProgress(
              packId: packId,
              status: LanguagePackStatus.downloading,
              totalBytes: manifest.effectiveSizeBytes,
              progress: 0.0,
            );
      state = AsyncData(
        initial.copyWith(
          activeDownloads: nextDownloads,
          packErrors: nextErrors,
        ),
      );
    }

    try {
      final manager = await ref.read(languagePackManagerProvider.future);
      if (_disposed || token.isCancelled) {
        _cleanupActiveHandle(packId);
        return;
      }

      final completer = Completer<void>();
      PackDownloadProgress? terminalEvent;

      final sub = manager
          .downloadPack(manifest, cancellationToken: token)
          .listen(
        (event) {
          if (_disposed) {
            return;
          }
          if (event.status == LanguagePackStatus.installed ||
              event.status == LanguagePackStatus.error ||
              event.status == LanguagePackStatus.cancelled) {
            terminalEvent = event;
            return;
          }
          final current = state.valueOrNull;
          if (current != null) {
            final nextDownloads = Map<String, PackDownloadProgress>.from(
              current.activeDownloads,
            )..[packId] = event;
            state = AsyncData(current.copyWith(activeDownloads: nextDownloads));
          }
        },
        onError: (Object error) {
          terminalEvent = PackDownloadProgress(
            packId: packId,
            status: LanguagePackStatus.error,
            errorMessage: error.toString(),
          );
          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        onDone: () {
          if (!completer.isCompleted) {
            completer.complete();
          }
        },
        cancelOnError: true,
      );

      _activeSubs[packId] = sub;
      await completer.future;
      await sub.cancel();
      _activeSubs.remove(packId);
      _activeTokens.remove(packId);

      if (_disposed) {
        return;
      }

      final updatedPacks = await manager.listPacks();
      if (_disposed) {
        return;
      }

      final current =
          state.valueOrNull ?? LanguagePacksState(packs: updatedPacks);
      final nextDownloads =
          Map<String, PackDownloadProgress>.from(current.activeDownloads)
            ..remove(packId);
      final nextErrors = Map<String, String>.from(current.packErrors);

      if (terminalEvent?.status == LanguagePackStatus.error) {
        nextErrors[packId] =
            terminalEvent?.errorMessage ?? 'Language pack download failed.';
      } else {
        nextErrors.remove(packId);
      }

      state = AsyncData(
        current.copyWith(
          packs: updatedPacks,
          activeDownloads: nextDownloads,
          packErrors: nextErrors,
        ),
      );
    } catch (error) {
      _cleanupActiveHandle(packId);
      if (_disposed) {
        return;
      }
      final current = state.valueOrNull;
      if (current != null) {
        final nextDownloads =
            Map<String, PackDownloadProgress>.from(current.activeDownloads)
              ..remove(packId);
        final nextErrors = Map<String, String>.from(current.packErrors)
          ..[packId] = error.toString();
        state = AsyncData(
          current.copyWith(
            activeDownloads: nextDownloads,
            packErrors: nextErrors,
          ),
        );
      }
    }
  }

  /// Cancels an active download for [packId].
  void cancelDownload(String packId) {
    _activeTokens[packId]?.cancel();
  }

  /// Deletes the installed pack for [packId] from local disk and refreshes.
  Future<void> deletePack(String packId) async {
    final before = state.valueOrNull;
    if (before != null && !_disposed) {
      final nextDeleting = Set<String>.from(before.deletingPackIds)
        ..add(packId);
      state = AsyncData(before.copyWith(deletingPackIds: nextDeleting));
    }

    try {
      final manager = await ref.read(languagePackManagerProvider.future);
      await manager.deletePack(packId);
      final packs = await manager.listPacks();
      if (_disposed) {
        return;
      }

      final current = state.valueOrNull ?? LanguagePacksState(packs: packs);
      final nextDeleting = Set<String>.from(current.deletingPackIds)
        ..remove(packId);
      final nextErrors = Map<String, String>.from(current.packErrors)
        ..remove(packId);

      state = AsyncData(
        current.copyWith(
          packs: packs,
          deletingPackIds: nextDeleting,
          packErrors: nextErrors,
        ),
      );
    } catch (error) {
      if (_disposed) {
        return;
      }
      final current = state.valueOrNull;
      if (current != null) {
        final nextDeleting = Set<String>.from(current.deletingPackIds)
          ..remove(packId);
        final nextErrors = Map<String, String>.from(current.packErrors)
          ..[packId] = error.toString();
        state = AsyncData(
          current.copyWith(
            deletingPackIds: nextDeleting,
            packErrors: nextErrors,
          ),
        );
      }
    }
  }

  void _cleanupActiveHandle(String packId) {
    _activeTokens.remove(packId);
    final sub = _activeSubs.remove(packId);
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  void _disposeDownloads() {
    _disposed = true;
    for (final token in _activeTokens.values) {
      token.cancel();
    }
    _activeTokens.clear();
    for (final sub in _activeSubs.values) {
      unawaited(sub.cancel());
    }
    _activeSubs.clear();
  }
}

/// Riverpod provider exposing [LanguagePacksController] for Settings UI.
final languagePacksControllerProvider =
    AsyncNotifierProvider<LanguagePacksController, LanguagePacksState>(
  LanguagePacksController.new,
);
