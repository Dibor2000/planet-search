import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/database_provider.dart';
import '../../app/search_providers.dart';
import '../../app/translation_providers.dart';
import 'patent_detail_services.dart';

/// Arguments passed to `/patent/:number` via `GoRouter` `extra`.
@immutable
class PatentDetailRouteArgs {
  const PatentDetailRouteArgs({
    required this.patent,
    this.highlightTerms = const <String>[],
  });

  final Patent patent;
  final List<String> highlightTerms;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PatentDetailRouteArgs &&
        other.patent == patent &&
        listEquals(other.highlightTerms, highlightTerms);
  }

  @override
  int get hashCode => Object.hash(patent, Object.hashAll(highlightTerms));
}

/// Ordered text blocks translated progressively in the patent detail view.
enum PatentTranslationBlock {
  title,
  abstract,
  claims,
  description,
}

/// Translation engine mode displayed in the patent detail view.
enum PatentTranslationMode {
  machine,
  ai,
}

/// Immutable view state for [PatentDetailController].
@immutable
class PatentDetailState {
  const PatentDetailState({
    required this.patent,
    this.highlightTerms = const <String>[],
    this.isLoadingDetails = false,
    this.isFavorite = false,
    this.isTogglingFavorite = false,
    this.isTranslationEnabled = false,
    this.translationMode = PatentTranslationMode.machine,
    this.machineTranslatedBlocks = const <PatentTranslationBlock, String>{},
    this.aiTranslatedBlocks = const <PatentTranslationBlock, String>{},
    this.activeTranslatingBlock,
    this.translationError,
    this.isDownloadingPdf = false,
    this.pdfProgress = 0.0,
    this.savedPdfPath,
    this.pdfError,
  });

  final Patent patent;
  final List<String> highlightTerms;
  final bool isLoadingDetails;
  final bool isFavorite;
  final bool isTogglingFavorite;
  final bool isTranslationEnabled;
  final PatentTranslationMode translationMode;
  final Map<PatentTranslationBlock, String> machineTranslatedBlocks;
  final Map<PatentTranslationBlock, String> aiTranslatedBlocks;
  final PatentTranslationBlock? activeTranslatingBlock;
  final String? translationError;
  final bool isDownloadingPdf;
  final double pdfProgress;
  final String? savedPdfPath;
  final String? pdfError;

  Map<PatentTranslationBlock, String> get translatedBlocks =>
      translationMode == PatentTranslationMode.ai
          ? aiTranslatedBlocks
          : machineTranslatedBlocks;

  bool get showMachineTranslationBadge => isTranslationEnabled;
  bool get isAiTranslationActive =>
      isTranslationEnabled && translationMode == PatentTranslationMode.ai;
  bool get isMachineTranslationActive =>
      isTranslationEnabled && translationMode == PatentTranslationMode.machine;
  bool get isTranslating => activeTranslatingBlock != null;

  bool isBlockTranslating(PatentTranslationBlock block) =>
      isTranslationEnabled && activeTranslatingBlock == block;

  String get displayTitle => isTranslationEnabled
      ? (translatedBlocks[PatentTranslationBlock.title] ?? patent.title)
      : patent.title;

  String? get displayAbstract => isTranslationEnabled
      ? (translatedBlocks[PatentTranslationBlock.abstract] ?? patent.abstract)
      : patent.abstract;

  String? get displayClaims => isTranslationEnabled
      ? (translatedBlocks[PatentTranslationBlock.claims] ?? patent.claims)
      : patent.claims;

  String? get displayDescription => isTranslationEnabled
      ? (translatedBlocks[PatentTranslationBlock.description] ??
          patent.description)
      : patent.description;

  String get effectiveSourceUrl {
    final direct = patent.sourceUrl?.trim();
    if (direct != null && direct.isNotEmpty) {
      return direct;
    }
    final pdf = patent.pdfUrl?.trim();
    if (pdf != null && pdf.isNotEmpty) {
      return pdf;
    }
    final compactNumber = patent.number.replaceAll(RegExp(r'\s+'), '');
    return 'https://patents.google.com/patent/${Uri.encodeComponent(compactNumber)}';
  }

  PatentDetailState copyWith({
    Patent? patent,
    List<String>? highlightTerms,
    bool? isLoadingDetails,
    bool? isFavorite,
    bool? isTogglingFavorite,
    bool? isTranslationEnabled,
    PatentTranslationMode? translationMode,
    Map<PatentTranslationBlock, String>? machineTranslatedBlocks,
    Map<PatentTranslationBlock, String>? aiTranslatedBlocks,
    PatentTranslationBlock? activeTranslatingBlock,
    bool clearActiveTranslatingBlock = false,
    String? translationError,
    bool clearTranslationError = false,
    bool? isDownloadingPdf,
    double? pdfProgress,
    String? savedPdfPath,
    bool clearSavedPdfPath = false,
    String? pdfError,
    bool clearPdfError = false,
  }) {
    return PatentDetailState(
      patent: patent ?? this.patent,
      highlightTerms: highlightTerms ?? this.highlightTerms,
      isLoadingDetails: isLoadingDetails ?? this.isLoadingDetails,
      isFavorite: isFavorite ?? this.isFavorite,
      isTogglingFavorite: isTogglingFavorite ?? this.isTogglingFavorite,
      isTranslationEnabled: isTranslationEnabled ?? this.isTranslationEnabled,
      translationMode: translationMode ?? this.translationMode,
      machineTranslatedBlocks:
          machineTranslatedBlocks ?? this.machineTranslatedBlocks,
      aiTranslatedBlocks: aiTranslatedBlocks ?? this.aiTranslatedBlocks,
      activeTranslatingBlock: clearActiveTranslatingBlock
          ? null
          : (activeTranslatingBlock ?? this.activeTranslatingBlock),
      translationError: clearTranslationError
          ? null
          : (translationError ?? this.translationError),
      isDownloadingPdf: isDownloadingPdf ?? this.isDownloadingPdf,
      pdfProgress: pdfProgress ?? this.pdfProgress,
      savedPdfPath:
          clearSavedPdfPath ? null : (savedPdfPath ?? this.savedPdfPath),
      pdfError: clearPdfError ? null : (pdfError ?? this.pdfError),
    );
  }
}

/// Manages patent detail enrichment, favorites, progressive Russian translation,
/// external source launch, and streaming PDF downloads.
class PatentDetailController
    extends AutoDisposeFamilyNotifier<PatentDetailState, PatentDetailRouteArgs> {
  static const List<PatentTranslationBlock> _blockOrder =
      <PatentTranslationBlock>[
    PatentTranslationBlock.title,
    PatentTranslationBlock.abstract,
    PatentTranslationBlock.claims,
    PatentTranslationBlock.description,
  ];

  CancellationToken? _detailsCancelToken;
  CancellationToken? _translationCancelToken;
  CancellationToken? _pdfCancelToken;
  int _translationGeneration = 0;
  bool _isDisposed = false;

  @override
  PatentDetailState build(PatentDetailRouteArgs arg) {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _detailsCancelToken?.cancel();
      _translationCancelToken?.cancel();
      _pdfCancelToken?.cancel();
    });

    Future<void>.microtask(_loadInitialData);

    return PatentDetailState(
      patent: arg.patent,
      highlightTerms: List<String>.unmodifiable(arg.highlightTerms),
      isLoadingDetails: true,
    );
  }

  Future<void> _loadInitialData() async {
    if (_isDisposed) return;

    final favoritesRepo = ref.read(favoritesRepositoryProvider);
    final cacheRepo = ref.read(patentCacheRepositoryProvider);
    final snapshotStore = ref.read(localSearchSnapshotStoreProvider);

    try {
      final fav = await favoritesRepo.isFavorite(state.patent.id);
      if (!_isDisposed) {
        state = state.copyWith(isFavorite: fav);
      }
    } catch (_) {
      // Keep default false if favorites query fails.
    }

    if (_isDisposed) return;
    var enriched = state.patent;

    // 0. Check non-expiring offline favorite copy first (works even without source/network).
    try {
      final savedFavorite = await snapshotStore.loadFavoritePatent(
        patentId: enriched.id,
        patentNumber: enriched.number,
      );
      if (savedFavorite != null) {
        enriched = _mergePatent(enriched, savedFavorite);
        if (!_isDisposed) {
          state = state.copyWith(patent: enriched);
        }
      }
    } catch (_) {}

    if (_isDisposed) return;

    // 1. Check local cache first when source is known.
    if (enriched.source.isNotEmpty) {
      try {
        final cacheKey =
            'patent:${enriched.source}:${_normalizeNumber(enriched.number)}';
        final cached = await cacheRepo.getByKey(cacheKey);
        if (cached != null) {
          final decoded = jsonDecode(cached.patentJson) as Map<String, dynamic>;
          enriched = _mergePatent(enriched, Patent.fromJson(decoded));
          if (!_isDisposed) {
            state = state.copyWith(patent: enriched);
          }
        }
      } catch (_) {
        // Ignore malformed cache entries and continue with providers.
      }
    }

    if (_isDisposed) return;

    // 2. Enrich from configured providers when fields are missing.
    final cancelToken = CancellationToken();
    _detailsCancelToken = cancelToken;

    try {
      final providers = await ref.read(patentProvidersProvider.future);
      if (_isDisposed || cancelToken.isCancelled) return;

      final orderedProviders = _prioritizeProviders(providers, enriched.source);
      for (final provider in orderedProviders) {
        if (_isDisposed || cancelToken.isCancelled) return;
        if (_hasCompleteDetails(enriched)) break;

        if (provider.capabilities.supportsDetails) {
          final String? lookupKey;
          if (provider.id == enriched.source &&
              provider.id.startsWith('custom_') &&
              enriched.sourceUrl != null &&
              enriched.sourceUrl!.trim().isNotEmpty) {
            lookupKey = enriched.sourceUrl!.trim();
          } else if (provider.id == ZenodoPatentProvider.providerId) {
            lookupKey = enriched.source == ZenodoPatentProvider.providerId
                ? enriched.id
                : null;
          } else {
            lookupKey = enriched.number;
          }

          if (lookupKey != null && lookupKey.isNotEmpty) {
            try {
              final fetched = await provider.getDetails(
                lookupKey,
                cancelToken: cancelToken,
              );
              if (fetched != null) {
                enriched = _mergePatent(enriched, fetched);
              }
            } catch (_) {
              // Provider enrichment is best-effort.
            }
          }
        }

        if (_isDisposed || cancelToken.isCancelled) return;

        if (enriched.images.isEmpty && provider.capabilities.supportsImages) {
          try {
            final images = await provider.getImages(
              enriched.number,
              cancelToken: cancelToken,
            );
            if (images.isNotEmpty) {
              enriched = enriched.copyWith(images: images);
            }
          } catch (_) {}
        }

        if (_isDisposed || cancelToken.isCancelled) return;

        if ((enriched.pdfUrl == null || enriched.pdfUrl!.trim().isEmpty) &&
            provider.capabilities.supportsPdf) {
          try {
            final pdfUrl = await provider.getPdfUrl(
              enriched.number,
              cancelToken: cancelToken,
            );
            if (pdfUrl != null && pdfUrl.trim().isNotEmpty) {
              enriched = enriched.copyWith(pdfUrl: pdfUrl);
            }
          } catch (_) {}
        }
      }

      if (enriched.source.isNotEmpty && enriched != state.patent) {
        try {
          final cacheKey =
              'patent:${enriched.source}:${_normalizeNumber(enriched.number)}';
          await cacheRepo.put(
            patentKey: cacheKey,
            patentJson: jsonEncode(enriched.toJson()),
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 24)),
          );
        } catch (_) {}
      }
      if (state.isFavorite) {
        try {
          await snapshotStore.saveFavoritePatent(enriched);
        } catch (_) {}
      }
    } catch (_) {
      // Keep initial patent if provider initialization fails.
    }

    if (_isDisposed) return;
    final previousPatent = state.patent;
    state = state.copyWith(
      patent: enriched,
      isLoadingDetails: false,
    );

    // If new fields arrived while translation is enabled, translate newly available blocks.
    if (state.isTranslationEnabled && previousPatent != enriched) {
      unawaited(_translateRemainingBlocks(_translationGeneration));
    }
  }

  /// Toggles whether the current patent is bookmarked in [FavoritesRepository].
  Future<void> toggleFavorite() async {
    if (_isDisposed || state.isTogglingFavorite) return;
    state = state.copyWith(isTogglingFavorite: true);

    final repo = ref.read(favoritesRepositoryProvider);
    final snapshotStore = ref.read(localSearchSnapshotStoreProvider);
    final current = state.isFavorite;
    final patent = state.patent;

    try {
      if (current) {
        await repo.removeByPatentId(patent.id);
        await snapshotStore.removeFavoritePatent(
          patentId: patent.id,
          patentNumber: patent.number,
        );
      } else {
        await repo.addFavorite(
          patentId: patent.id,
          patentNumber: patent.number,
          title: patent.title,
        );
        await snapshotStore.saveFavoritePatent(patent);
      }
      if (!_isDisposed) {
        state = state.copyWith(
          isFavorite: !current,
          isTogglingFavorite: false,
        );
      }
    } catch (_) {
      if (!_isDisposed) {
        state = state.copyWith(isTogglingFavorite: false);
      }
    }
  }

  /// Returns `true` when an AI provider URL and key are configured for AI translation.
  bool get canUseAiTranslation => ref.read(aiPatentTranslatorProvider) != null;

  /// Instantly switches the UI between original text and Russian machine
  /// translation, translating uncached blocks progressively in the background.
  void setTranslationEnabled(bool enabled) {
    if (_isDisposed) return;
    if (enabled && state.isMachineTranslationActive) return;
    if (!enabled && !state.isTranslationEnabled) return;

    _translationGeneration++;
    _translationCancelToken?.cancel();
    _translationCancelToken = null;

    state = state.copyWith(
      isTranslationEnabled: enabled,
      translationMode:
          enabled ? PatentTranslationMode.machine : state.translationMode,
      clearActiveTranslatingBlock: true,
      clearTranslationError: true,
    );

    if (enabled) {
      unawaited(_translateRemainingBlocks(_translationGeneration));
    }
  }

  /// Toggles Russian translation powered by the user's configured AI provider.
  /// Returns `false` when no AI provider URL/API key is configured in Settings.
  Future<bool> toggleAiTranslation() async {
    if (_isDisposed) return false;
    if (state.isAiTranslationActive) {
      setTranslationEnabled(false);
      return true;
    }

    final aiTranslator = ref.read(aiPatentTranslatorProvider);
    if (aiTranslator == null) {
      return false;
    }

    _translationGeneration++;
    _translationCancelToken?.cancel();
    _translationCancelToken = null;

    state = state.copyWith(
      isTranslationEnabled: true,
      translationMode: PatentTranslationMode.ai,
      clearActiveTranslatingBlock: true,
      clearTranslationError: true,
    );

    unawaited(_translateRemainingBlocks(_translationGeneration));
    return true;
  }

  Future<void> _translateRemainingBlocks(int generation) async {
    if (_isDisposed ||
        generation != _translationGeneration ||
        !state.isTranslationEnabled) {
      return;
    }

    final mode = state.translationMode;
    final token = CancellationToken();
    _translationCancelToken = token;

    try {
      final patent = state.patent;
      final sourceLang = _resolveSourceLanguage(patent);
      if (sourceLang == 'ru') {
        final identityMap = Map<PatentTranslationBlock, String>.from(
          mode == PatentTranslationMode.ai
              ? state.aiTranslatedBlocks
              : state.machineTranslatedBlocks,
        );
        for (final block in _blockOrder) {
          final text = _blockSourceText(patent, block);
          if (text != null && text.trim().isNotEmpty) {
            identityMap[block] = text;
          }
        }
        if (!_isDisposed && generation == _translationGeneration) {
          final immutable =
              Map<PatentTranslationBlock, String>.unmodifiable(identityMap);
          state = mode == PatentTranslationMode.ai
              ? state.copyWith(
                  aiTranslatedBlocks: immutable,
                  clearActiveTranslatingBlock: true,
                )
              : state.copyWith(
                  machineTranslatedBlocks: immutable,
                  clearActiveTranslatingBlock: true,
                );
        }
        return;
      }

      if (mode == PatentTranslationMode.ai) {
        final aiTranslator = ref.read(aiPatentTranslatorProvider);
        if (aiTranslator == null) {
          if (!_isDisposed && generation == _translationGeneration) {
            state = state.copyWith(clearActiveTranslatingBlock: true);
          }
          return;
        }

        for (final block in _blockOrder) {
          if (_isDisposed ||
              generation != _translationGeneration ||
              !state.isTranslationEnabled ||
              token.isCancelled) {
            return;
          }

          final sourceText = _blockSourceText(state.patent, block);
          if (sourceText == null || sourceText.trim().isEmpty) {
            continue;
          }
          if (state.aiTranslatedBlocks.containsKey(block)) {
            continue;
          }

          state = state.copyWith(
            activeTranslatingBlock: block,
            clearTranslationError: true,
          );

          final translated = await aiTranslator(
            text: sourceText,
            sourceLang: sourceLang,
            targetLang: 'ru',
            sectionName: block.name,
            cancelToken: token,
          );

          if (_isDisposed ||
              generation != _translationGeneration ||
              !state.isTranslationEnabled ||
              token.isCancelled) {
            return;
          }

          final updated = Map<PatentTranslationBlock, String>.from(
            state.aiTranslatedBlocks,
          )..[block] = translated;
          state = state.copyWith(
            aiTranslatedBlocks:
                Map<PatentTranslationBlock, String>.unmodifiable(updated),
          );
        }

        if (!_isDisposed && generation == _translationGeneration) {
          state = state.copyWith(clearActiveTranslatingBlock: true);
        }
        return;
      }

      final translator = await ref.read(offlineTranslatorProvider.future);
      if (_isDisposed ||
          generation != _translationGeneration ||
          !state.isTranslationEnabled ||
          token.isCancelled) {
        return;
      }

      for (final block in _blockOrder) {
        if (_isDisposed ||
            generation != _translationGeneration ||
            !state.isTranslationEnabled ||
            token.isCancelled) {
          return;
        }

        final sourceText = _blockSourceText(state.patent, block);
        if (sourceText == null || sourceText.trim().isEmpty) {
          continue;
        }
        if (state.machineTranslatedBlocks.containsKey(block)) {
          continue;
        }

        state = state.copyWith(
          activeTranslatingBlock: block,
          clearTranslationError: true,
        );

        final translated = await _translateBlock(
          translator: translator,
          text: sourceText,
          sourceLang: sourceLang,
          cancelToken: token,
        );

        if (_isDisposed ||
            generation != _translationGeneration ||
            !state.isTranslationEnabled ||
            token.isCancelled) {
          return;
        }

        final updated = Map<PatentTranslationBlock, String>.from(
          state.machineTranslatedBlocks,
        )..[block] = translated;
        state = state.copyWith(
          machineTranslatedBlocks:
              Map<PatentTranslationBlock, String>.unmodifiable(updated),
        );
      }

      if (!_isDisposed && generation == _translationGeneration) {
        state = state.copyWith(clearActiveTranslatingBlock: true);
      }
    } on TranslationCancelledException {
      // Expected on instant switch back to original or dispose.
    } on ProviderCancelledException {
      // Expected on cancellation.
    } catch (error) {
      if (!_isDisposed && generation == _translationGeneration) {
        state = state.copyWith(
          clearActiveTranslatingBlock: true,
          translationError: error.toString(),
        );
      }
    }
  }

  Future<String> _translateBlock({
    required OfflineTranslatorService translator,
    required String text,
    required String sourceLang,
    required CancellationToken cancelToken,
  }) async {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalized.split('\n');
    final out = <String>[];

    for (final line in lines) {
      if (cancelToken.isCancelled) {
        throw const TranslationCancelledException();
      }
      if (line.trim().isEmpty) {
        out.add(line);
        continue;
      }
      final result = await translator.translate(
        TranslationRequest(
          text: line,
          sourceLang: sourceLang,
          targetLang: 'ru',
        ),
        cancellationToken: cancelToken,
      );
      out.add(result.translatedText);
    }

    return out.join('\n');
  }

  /// Opens the patent source page in the system browser.
  Future<bool> openOnSourceSite() {
    final launcher = ref.read(externalUrlLauncherProvider);
    return launcher.launch(state.effectiveSourceUrl);
  }

  /// Streams the patent PDF to [destinationPath], tracking live progress.
  Future<bool> downloadPdf(String destinationPath) async {
    if (_isDisposed) return false;
    final pdfUrl = state.patent.pdfUrl?.trim();
    if (pdfUrl == null || pdfUrl.isEmpty) {
      return false;
    }

    _pdfCancelToken?.cancel();
    final token = CancellationToken();
    _pdfCancelToken = token;

    state = state.copyWith(
      isDownloadingPdf: true,
      pdfProgress: 0.0,
      clearSavedPdfPath: true,
      clearPdfError: true,
    );

    try {
      final service = ref.read(pdfDownloadServiceProvider);
      final file = await service.downloadPdf(
        url: pdfUrl,
        destinationPath: destinationPath,
        cancelToken: token,
        onProgress: (progress) {
          if (!_isDisposed && identical(_pdfCancelToken, token)) {
            state = state.copyWith(pdfProgress: progress);
          }
        },
      );
      if (!_isDisposed && identical(_pdfCancelToken, token)) {
        state = state.copyWith(
          isDownloadingPdf: false,
          pdfProgress: 1.0,
          savedPdfPath: file.path,
        );
      }
      return true;
    } on ProviderCancelledException {
      if (!_isDisposed && identical(_pdfCancelToken, token)) {
        state = state.copyWith(
          isDownloadingPdf: false,
          pdfProgress: 0.0,
        );
      }
      return false;
    } catch (error) {
      if (!_isDisposed && identical(_pdfCancelToken, token)) {
        state = state.copyWith(
          isDownloadingPdf: false,
          pdfError: error.toString(),
        );
      }
      return false;
    }
  }

  /// Cancels any active PDF download.
  void cancelPdfDownload() {
    _pdfCancelToken?.cancel();
    if (!_isDisposed) {
      state = state.copyWith(
        isDownloadingPdf: false,
        pdfProgress: 0.0,
      );
    }
  }

  static String _resolveSourceLanguage(Patent patent) {
    final normalized = _normalizeLangCode(patent.language);
    final sample = '${patent.title} ${patent.abstract ?? ''}'.trim();
    final detected = sample.isNotEmpty
        ? const LanguageDetector().detectPrimary(sample, fallback: 'en')
        : 'en';

    if (normalized.isEmpty ||
        normalized == 'unknown' ||
        normalized == 'und' ||
        normalized == 'mixed') {
      return detected;
    }

    // Some sources tag foreign-language titles/abstracts as 'ru' (e.g. Russian
    // metadata wrapper around an English paper). Trust script detection there.
    if (normalized == 'ru' && detected != 'ru') {
      return detected;
    }

    return normalized;
  }

  static String _normalizeLangCode(String raw) {
    final lower = raw.trim().toLowerCase().replaceAll('_', '-');
    if (lower.isEmpty) return '';
    if (lower.startsWith('zh')) return 'zh';
    final dash = lower.indexOf('-');
    return dash > 0 ? lower.substring(0, dash) : lower;
  }

  static String? _blockSourceText(Patent patent, PatentTranslationBlock block) {
    return switch (block) {
      PatentTranslationBlock.title => patent.title,
      PatentTranslationBlock.abstract => patent.abstract,
      PatentTranslationBlock.claims => patent.claims,
      PatentTranslationBlock.description => patent.description,
    };
  }

  static String _normalizeNumber(String number) =>
      number.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');

  static List<PatentProvider> _prioritizeProviders(
    List<PatentProvider> providers,
    String source,
  ) {
    if (source.isEmpty || providers.length <= 1) {
      return providers;
    }
    final matching = <PatentProvider>[];
    final others = <PatentProvider>[];
    for (final provider in providers) {
      if (provider.id == source) {
        matching.add(provider);
      } else {
        others.add(provider);
      }
    }
    return <PatentProvider>[...matching, ...others];
  }

  static bool _hasCompleteDetails(Patent patent) {
    return _hasText(patent.abstract) &&
        _hasText(patent.claims) &&
        _hasText(patent.description);
  }

  static bool _hasText(String? value) =>
      value != null && value.trim().isNotEmpty;

  static Patent _mergePatent(Patent base, Patent incoming) {
    return base.copyWith(
      source: base.source.isNotEmpty ? base.source : incoming.source,
      country: base.country.isNotEmpty ? base.country : incoming.country,
      kind: _pickString(base.kind, incoming.kind),
      title: _pickString(base.title, incoming.title) ?? base.title,
      abstract: _pickString(base.abstract, incoming.abstract),
      claims: _pickString(base.claims, incoming.claims),
      description: _pickString(base.description, incoming.description),
      language: (base.language.isNotEmpty && base.language != 'unknown')
          ? base.language
          : incoming.language,
      status: base.status != PatentStatus.unknown
          ? base.status
          : incoming.status,
      statusRaw: _pickString(base.statusRaw, incoming.statusRaw),
      filingDate: base.filingDate ?? incoming.filingDate,
      pubDate: base.pubDate ?? incoming.pubDate,
      priorityDate: base.priorityDate ?? incoming.priorityDate,
      applicants:
          base.applicants.isNotEmpty ? base.applicants : incoming.applicants,
      inventors:
          base.inventors.isNotEmpty ? base.inventors : incoming.inventors,
      ipc: base.ipc.isNotEmpty ? base.ipc : incoming.ipc,
      cpc: base.cpc.isNotEmpty ? base.cpc : incoming.cpc,
      images: base.images.isNotEmpty ? base.images : incoming.images,
      pdfUrl: _pickString(base.pdfUrl, incoming.pdfUrl),
      sourceUrl: _pickString(base.sourceUrl, incoming.sourceUrl),
      familyId: _pickString(base.familyId, incoming.familyId),
      citations:
          base.citations.isNotEmpty ? base.citations : incoming.citations,
      score: base.score ?? incoming.score,
      scoreExplanation: base.scoreExplanation ?? incoming.scoreExplanation,
      syncMetadata: base.syncMetadata ?? incoming.syncMetadata,
    );
  }

  static String? _pickString(String? current, String? incoming) {
    if (incoming != null && incoming.trim().isNotEmpty) {
      if (current == null || current.trim().isEmpty) {
        return incoming;
      }
      if (incoming.trim().length > current.trim().length) {
        return incoming;
      }
    }
    return current;
  }
}

/// Family provider for [PatentDetailController] keyed by [PatentDetailRouteArgs].
final patentDetailControllerProvider = NotifierProvider.autoDispose
    .family<PatentDetailController, PatentDetailState, PatentDetailRouteArgs>(
  PatentDetailController.new,
);
