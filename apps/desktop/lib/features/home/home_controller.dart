import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/database_provider.dart';
import '../../app/search_providers.dart';
import '../modes/advanced_search_panel.dart';
import '../modes/patentability_report_view.dart';
import '../search_results/results_filter_sort.dart';
import '../settings/settings_controller.dart';
import 'search_mode.dart';

/// A group of non-pinned search history entries belonging to one session or legacy day.
@immutable
class HistorySessionGroup {
  const HistorySessionGroup({
    required this.sessionId,
    required this.startedAt,
    required this.isCurrentSession,
    required this.items,
    this.isLegacyDateGroup = false,
  });

  final String sessionId;
  final DateTime startedAt;
  final bool isCurrentSession;
  final List<SearchHistoryItem> items;
  final bool isLegacyDateGroup;
}

/// Search history items grouped into Pinned and collapsible session groups.
@immutable
class GroupedSearchHistory {
  const GroupedSearchHistory({
    this.pinned = const <SearchHistoryItem>[],
    this.sessions = const <HistorySessionGroup>[],
  });

  final List<SearchHistoryItem> pinned;
  final List<HistorySessionGroup> sessions;

  bool get isEmpty => pinned.isEmpty && sessions.isEmpty;

  int get totalCount =>
      pinned.length +
      sessions.fold<int>(0, (sum, group) => sum + group.items.length);
}

class _SessionMeta {
  const _SessionMeta({
    required this.sessionId,
    this.startedAt,
  });

  final String sessionId;
  final DateTime? startedAt;
}

class _SessionBucket {
  _SessionBucket({
    required this.sessionId,
    required this.startedAt,
    required this.isCurrentSession,
    required this.isLegacyDateGroup,
    required this.items,
  });

  final String sessionId;
  DateTime startedAt;
  final bool isCurrentSession;
  final bool isLegacyDateGroup;
  final List<SearchHistoryItem> items;
}

_SessionMeta? _parseSessionMeta(String? filtersJson) {
  if (filtersJson == null || filtersJson.trim().isEmpty) {
    return null;
  }
  try {
    final decoded = jsonDecode(filtersJson);
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    final rawSessionId = decoded['sessionId'];
    if (rawSessionId is! String || rawSessionId.trim().isEmpty) {
      return null;
    }
    final rawStartedAt = decoded['sessionStartedAt'];
    final parsedStartedAt = rawStartedAt is String
        ? DateTime.tryParse(rawStartedAt)?.toUtc()
        : null;
    return _SessionMeta(
      sessionId: rawSessionId.trim(),
      startedAt: parsedStartedAt,
    );
  } on FormatException {
    return null;
  }
}

/// Filters [items] by [filter] and groups them into Pinned and session groups.
GroupedSearchHistory groupSearchHistory(
  List<SearchHistoryItem> items, {
  String currentSessionId = '',
  String filter = '',
}) {
  final normalizedFilter = filter.trim().toLowerCase();
  final pinned = <SearchHistoryItem>[];
  final buckets = <String, _SessionBucket>{};

  for (final item in items) {
    if (normalizedFilter.isNotEmpty &&
        !item.query.toLowerCase().contains(normalizedFilter)) {
      continue;
    }

    if (item.pinned) {
      pinned.add(item);
      continue;
    }

    final parsed = _parseSessionMeta(item.filtersJson);
    final localCreated = item.createdAt.toLocal();
    final String sessionId;
    final DateTime startedAt;
    final bool isLegacyDateGroup;

    if (parsed != null) {
      sessionId = parsed.sessionId;
      startedAt = parsed.startedAt ?? item.createdAt.toUtc();
      isLegacyDateGroup = false;
    } else {
      final dateKey = '${localCreated.year.toString().padLeft(4, '0')}-'
          '${localCreated.month.toString().padLeft(2, '0')}-'
          '${localCreated.day.toString().padLeft(2, '0')}';
      sessionId = 'legacy_$dateKey';
      startedAt = item.createdAt.toUtc();
      isLegacyDateGroup = true;
    }

    final existing = buckets[sessionId];
    if (existing == null) {
      buckets[sessionId] = _SessionBucket(
        sessionId: sessionId,
        startedAt: startedAt,
        isCurrentSession:
            currentSessionId.isNotEmpty && sessionId == currentSessionId,
        isLegacyDateGroup: isLegacyDateGroup,
        items: <SearchHistoryItem>[item],
      );
    } else {
      existing.items.add(item);
      if (isLegacyDateGroup && startedAt.isAfter(existing.startedAt)) {
        existing.startedAt = startedAt;
      }
    }
  }

  final sessions = buckets.values
      .map(
        (b) => HistorySessionGroup(
          sessionId: b.sessionId,
          startedAt: b.startedAt,
          isCurrentSession: b.isCurrentSession,
          isLegacyDateGroup: b.isLegacyDateGroup,
          items: List<SearchHistoryItem>.unmodifiable(b.items),
        ),
      )
      .toList(growable: false)
    ..sort((a, b) {
      if (a.isCurrentSession != b.isCurrentSession) {
        return a.isCurrentSession ? -1 : 1;
      }
      return b.startedAt.compareTo(a.startedAt);
    });

  return GroupedSearchHistory(
    pinned: List<SearchHistoryItem>.unmodifiable(pinned),
    sessions: List<HistorySessionGroup>.unmodifiable(sessions),
  );
}

/// Streams recent search history entries from the local SQLite database.
final searchHistoryStreamProvider = StreamProvider<List<SearchHistoryItem>>((
  ref,
) {
  return ref.watch(searchHistoryRepositoryProvider).watchRecent(limit: 200);
});

/// UI state for the main patent search workspace.
@immutable
class HomeState {
  const HomeState({
    this.isSearching = false,
    this.currentProgress,
    this.searchResult,
    this.copyrightResult,
    this.searchError,
    this.wasCancelled = false,
    this.activeQuery,
    this.selectedMode = SearchMode.standard,
    this.activeMode = SearchMode.standard,
    this.historyFilter = '',
    this.sidebarCollapsed = false,
    this.resultsFilter = const ResultsFilterState(),
    this.advancedParams = const AdvancedSearchParams(),
    this.showAdvancedForm = true,
    this.currentSessionId = '',
    this.currentSessionStartedAt,
    this.isRestoredFromCache = false,
    this.cachedResultSavedAt,
  });

  final bool isSearching;
  final SearchProgress? currentProgress;
  final ExecutedSearchResult? searchResult;
  final CopyrightSearchResult? copyrightResult;
  final Object? searchError;
  final bool wasCancelled;
  final String? activeQuery;
  final SearchMode selectedMode;
  final SearchMode activeMode;
  final String historyFilter;
  final bool sidebarCollapsed;
  final ResultsFilterState resultsFilter;
  final AdvancedSearchParams advancedParams;
  final bool showAdvancedForm;
  final String currentSessionId;
  final DateTime? currentSessionStartedAt;
  final bool isRestoredFromCache;
  final DateTime? cachedResultSavedAt;

  bool get isSidebarCollapsed => sidebarCollapsed;

  bool get hasActiveSearch => activeQuery != null && activeQuery!.isNotEmpty;

  bool get hasPatentResults =>
      searchError == null &&
      !wasCancelled &&
      activeMode != SearchMode.copyright &&
      searchResult != null &&
      searchResult!.items.isNotEmpty;

  bool get hasCopyrightResults =>
      !isSearching &&
      searchError == null &&
      !wasCancelled &&
      activeMode == SearchMode.copyright &&
      copyrightResult != null;

  bool get showResultsWorkspace =>
      hasActiveSearch ||
      isSearching ||
      searchResult != null ||
      copyrightResult != null ||
      searchError != null ||
      wasCancelled;

  HomeState copyWith({
    bool? isSearching,
    SearchProgress? currentProgress,
    bool clearCurrentProgress = false,
    ExecutedSearchResult? searchResult,
    bool clearSearchResult = false,
    CopyrightSearchResult? copyrightResult,
    bool clearCopyrightResult = false,
    Object? searchError,
    bool clearSearchError = false,
    bool? wasCancelled,
    String? activeQuery,
    bool clearActiveQuery = false,
    SearchMode? selectedMode,
    SearchMode? activeMode,
    String? historyFilter,
    bool? sidebarCollapsed,
    ResultsFilterState? resultsFilter,
    AdvancedSearchParams? advancedParams,
    bool? showAdvancedForm,
    String? currentSessionId,
    DateTime? currentSessionStartedAt,
    bool? isRestoredFromCache,
    DateTime? cachedResultSavedAt,
    bool clearCachedResultSavedAt = false,
  }) {
    return HomeState(
      isSearching: isSearching ?? this.isSearching,
      currentProgress: clearCurrentProgress
          ? null
          : (currentProgress ?? this.currentProgress),
      searchResult:
          clearSearchResult ? null : (searchResult ?? this.searchResult),
      copyrightResult: clearCopyrightResult
          ? null
          : (copyrightResult ?? this.copyrightResult),
      searchError: clearSearchError ? null : (searchError ?? this.searchError),
      wasCancelled: wasCancelled ?? this.wasCancelled,
      activeQuery: clearActiveQuery ? null : (activeQuery ?? this.activeQuery),
      selectedMode: selectedMode ?? this.selectedMode,
      activeMode: activeMode ?? this.activeMode,
      historyFilter: historyFilter ?? this.historyFilter,
      sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
      resultsFilter: resultsFilter ?? this.resultsFilter,
      advancedParams: advancedParams ?? this.advancedParams,
      showAdvancedForm: showAdvancedForm ?? this.showAdvancedForm,
      currentSessionId: currentSessionId ?? this.currentSessionId,
      currentSessionStartedAt:
          currentSessionStartedAt ?? this.currentSessionStartedAt,
      isRestoredFromCache: isRestoredFromCache ?? this.isRestoredFromCache,
      cachedResultSavedAt: clearCachedResultSavedAt
          ? null
          : (cachedResultSavedAt ?? this.cachedResultSavedAt),
    );
  }
}

/// Manages real search pipeline execution, cancellation, and history persistence.
class HomeController extends Notifier<HomeState> {
  static int _sessionSequence = 0;

  late final String currentSessionId =
      'session_${DateTime.now().toUtc().microsecondsSinceEpoch}_${++_sessionSequence}';
  late final DateTime currentSessionStartedAt = DateTime.now().toUtc();

  StreamSubscription<SearchProgress>? _searchSubscription;
  CancellationToken? _activeCancelToken;
  Completer<void>? _activeSearchCompleter;
  int _searchGeneration = 0;
  bool _isDisposed = false;

  @override
  HomeState build() {
    _isDisposed = false;
    ref.onDispose(() {
      _isDisposed = true;
      _cancelInFlightSearch();
    });
    return HomeState(
      currentSessionId: currentSessionId,
      currentSessionStartedAt: currentSessionStartedAt,
    );
  }

  /// Updates the live history sidebar filter text.
  void setHistoryFilter(String value) {
    state = state.copyWith(historyFilter: value);
  }

  /// Sets whether the desktop docked history sidebar is collapsed.
  void setSidebarCollapsed(bool collapsed) {
    state = state.copyWith(sidebarCollapsed: collapsed);
  }

  /// Toggles the desktop docked history sidebar visibility.
  void toggleSidebarCollapsed() {
    state = state.copyWith(sidebarCollapsed: !state.sidebarCollapsed);
  }

  /// Selects a [SearchMode], updating workspace visibility cleanly.
  void selectMode(SearchMode mode) {
    if (!mode.isEnabled) return;
    final previousMode = state.selectedMode;
    final switchedCategory = _modeCategory(previousMode) != _modeCategory(mode);

    if (switchedCategory) {
      _cancelInFlightSearch();
      state = state.copyWith(
        selectedMode: mode,
        isSearching: false,
        clearActiveQuery: true,
        clearCurrentProgress: true,
        clearSearchResult: true,
        clearCopyrightResult: true,
        clearSearchError: true,
        wasCancelled: false,
        resultsFilter: const ResultsFilterState(),
        showAdvancedForm: mode == SearchMode.advanced,
      );
      return;
    }

    state = state.copyWith(
      selectedMode: mode,
      showAdvancedForm: mode == SearchMode.advanced ? !state.hasPatentResults : false,
    );
  }

  /// Updates structured parameters for [SearchMode.advanced].
  void setAdvancedParams(AdvancedSearchParams params) {
    state = state.copyWith(advancedParams: params);
  }

  /// Resets all structured parameters in [SearchMode.advanced].
  void resetAdvancedParams() {
    state = state.copyWith(advancedParams: const AdvancedSearchParams());
  }

  /// Toggles the visibility of [AdvancedSearchPanel] while viewing results.
  void toggleAdvancedForm() {
    state = state.copyWith(showAdvancedForm: !state.showAdvancedForm);
  }

  /// Executes [rawQuery] in the currently selected [SearchMode].
  Future<void> submitSearch(String rawQuery) async {
    final trimmed = rawQuery.trim();
    final mode = state.selectedMode;

    if (mode == SearchMode.patentability) {
      if (trimmed.isEmpty) return;
      await ref.read(patentabilityControllerProvider.notifier).analyze(trimmed);
      return;
    }

    final adv = state.advancedParams;
    if (mode == SearchMode.advanced) {
      if (trimmed.isEmpty && !adv.hasAnyFilter) return;
    } else if (trimmed.isEmpty) {
      return;
    }

    _cancelInFlightSearch();
    final generation = ++_searchGeneration;
    final cancelToken = CancellationToken();
    final completer = Completer<void>();

    _activeCancelToken = cancelToken;
    _activeSearchCompleter = completer;

    if (mode == SearchMode.copyright) {
      await _runCopyrightSearch(
        query: trimmed,
        generation: generation,
        cancelToken: cancelToken,
        completer: completer,
      );
      return;
    }

    final displayQuery = mode == SearchMode.advanced && trimmed.isEmpty
        ? adv.buildSummaryLabel('Advanced filter')
        : trimmed;
    final effectiveQuery = mode == SearchMode.advanced
        ? adv.buildEffectiveQuery(trimmed)
        : trimmed;

    state = state.copyWith(
      isSearching: true,
      activeQuery: displayQuery,
      activeMode: mode,
      currentProgress: const SearchProgress(
        stage: SearchStage.preparing,
        progress: 0.05,
        message: 'Preparing search',
      ),
      clearSearchResult: true,
      clearCopyrightResult: true,
      clearSearchError: true,
      wasCancelled: false,
      isRestoredFromCache: false,
      clearCachedResultSavedAt: true,
      resultsFilter: const ResultsFilterState(),
    );

    try {
      final qpsState = ref.read(queryPreparationServiceProvider);
      final service = qpsState.hasValue
          ? qpsState.requireValue
          : await ref.read(queryPreparationServiceProvider.future);
      if (_isStale(generation, cancelToken)) {
        _completeIfPending(completer);
        return;
      }

      final ppState = ref.read(patentProvidersProvider);
      final providers = ppState.hasValue
          ? ppState.requireValue
          : await ref.read(patentProvidersProvider.future);
      if (_isStale(generation, cancelToken)) {
        _completeIfPending(completer);
        return;
      }

      final settings = ref.read(settingsControllerProvider).valueOrNull;
      final defaultCountries = settings?.searchCountries.toList(growable: false) ??
          const <String>[];
      final targetLanguages = settings != null &&
              settings.searchLanguages.isNotEmpty
          ? settings.searchLanguages.toList(growable: false)
          : null;

      final List<String> countries;
      final List<String> ipcCodes;
      final DateTime? dateFrom;
      final DateTime? dateTo;

      if (mode == SearchMode.byNumber) {
        countries = const <String>[];
        ipcCodes = const <String>[];
        dateFrom = null;
        dateTo = null;
      } else if (mode == SearchMode.advanced) {
        countries = adv.countries.isNotEmpty
            ? adv.countries.toList(growable: false)
            : defaultCountries;
        ipcCodes = adv.parsedIpcCodes;
        dateFrom =
            adv.yearFrom != null ? DateTime.utc(adv.yearFrom!, 1, 1) : null;
        dateTo = adv.yearTo != null
            ? DateTime.utc(adv.yearTo!, 12, 31, 23, 59, 59)
            : null;
      } else {
        countries = defaultCountries;
        ipcCodes = const <String>[];
        dateFrom = null;
        dateTo = null;
      }

      final stream = service.executeSearch(
        query: effectiveQuery,
        providers: providers,
        countries: countries,
        ipcCodes: ipcCodes,
        dateFrom: dateFrom,
        dateTo: dateTo,
        targetLanguages: targetLanguages,
        enableExpandedFallback: mode != SearchMode.byNumber,
        cancelToken: cancelToken,
      );

      Future<void>? pendingSave;

      _searchSubscription = stream.listen(
        (progress) async {
          if (_isStale(generation, cancelToken)) return;

          switch (progress.stage) {
            case SearchStage.preparing:
            case SearchStage.translating:
            case SearchStage.classifying:
            case SearchStage.buildingQueries:
            case SearchStage.searchingExact:
            case SearchStage.searchingExpanded:
            case SearchStage.deduplicating:
            case SearchStage.ranking:
              ExecutedSearchResult? partial = progress.partialResult;
              if (partial != null && partial.items.isNotEmpty) {
                if (mode == SearchMode.advanced) {
                  final filtered = _filterAdvancedResults(
                    partial.items,
                    adv,
                    partial.preparedQuery,
                    hasTextQuery: trimmed.isNotEmpty,
                  );
                  if (filtered.isEmpty) {
                    partial = null;
                  } else {
                    partial = ExecutedSearchResult(
                      preparedQuery: partial.preparedQuery,
                      items: filtered,
                      totalRawHits: partial.totalRawHits,
                      deduplicatedCount: filtered.length,
                      tiersExecuted: partial.tiersExecuted,
                      queryPlans: partial.queryPlans,
                      elapsed: partial.elapsed,
                      succeededProviders: partial.succeededProviders,
                      providerErrors: partial.providerErrors,
                    );
                  }
                }
              }
              state = state.copyWith(
                isSearching: true,
                currentProgress: progress,
                searchResult: (partial != null && partial.items.isNotEmpty)
                    ? partial
                    : null,
                isRestoredFromCache: false,
                clearCachedResultSavedAt: true,
                clearSearchError: true,
                wasCancelled: false,
              );
            case SearchStage.completed:
              var result = progress.result;

              // Direct number fallback via getDetails when search returns no hits.
              if (mode == SearchMode.byNumber &&
                  result != null &&
                  result.items.isEmpty) {
                final directHits = await _lookupByNumberDetails(
                  rawQuery: trimmed,
                  providers: providers,
                  cancelToken: cancelToken,
                );
                if (_isStale(generation, cancelToken)) return;
                if (directHits.isNotEmpty) {
                  result = ExecutedSearchResult(
                    preparedQuery: result.preparedQuery,
                    items: directHits,
                    totalRawHits: directHits.length,
                    deduplicatedCount: directHits.length,
                    tiersExecuted: result.tiersExecuted,
                    queryPlans: result.queryPlans,
                    elapsed: result.elapsed,
                    succeededProviders: result.succeededProviders,
                    providerErrors: result.providerErrors,
                  );
                }
              }

              // Apply structured client-side filters for Advanced mode.
              if (mode == SearchMode.advanced && result != null) {
                final filtered = _filterAdvancedResults(
                  result.items,
                  adv,
                  result.preparedQuery,
                  hasTextQuery: trimmed.isNotEmpty,
                );
                result = ExecutedSearchResult(
                  preparedQuery: result.preparedQuery,
                  items: filtered,
                  totalRawHits: result.totalRawHits,
                  deduplicatedCount: filtered.length,
                  tiersExecuted: result.tiersExecuted,
                  queryPlans: result.queryPlans,
                  elapsed: result.elapsed,
                  succeededProviders: result.succeededProviders,
                  providerErrors: result.providerErrors,
                );
              }

              final allProvidersFailed = result != null &&
                  result.items.isEmpty &&
                  result.hasErrors &&
                  result.succeededProviders.isEmpty;

              if (allProvidersFailed) {
                state = state.copyWith(
                  isSearching: false,
                  currentProgress: progress,
                  clearSearchResult: true,
                  searchError: result.providerErrors.first.error,
                  wasCancelled: false,
                );
              } else {
                state = state.copyWith(
                  isSearching: false,
                  currentProgress: progress,
                  searchResult: result,
                  isRestoredFromCache: false,
                  clearCachedResultSavedAt: true,
                  clearSearchError: true,
                  wasCancelled: false,
                  showAdvancedForm: mode == SearchMode.advanced
                      ? (result?.items.isEmpty ?? true)
                      : false,
                );
                final historyFiltersJson = _buildHistoryFiltersJson(
                  mode: mode,
                  adv: adv,
                  rawQuery: trimmed,
                );
                final historyFuture =
                    ref.read(searchHistoryRepositoryProvider).addEntry(
                          query: displayQuery,
                          mode: mode.storageKey,
                          filtersJson: historyFiltersJson,
                          resultCount: result?.items.length ?? 0,
                        );
                final snapshotFuture =
                    (result != null && result.items.isNotEmpty)
                        ? ref
                            .read(localSearchSnapshotStoreProvider)
                            .saveSearchSnapshot(
                              query: displayQuery,
                              mode: mode.storageKey,
                              filtersJson: historyFiltersJson,
                              result: result,
                            )
                        : Future<void>.value();
                pendingSave = Future.wait<void>(<Future<void>>[
                  historyFuture.then((_) {}),
                  snapshotFuture,
                ]);
              }
            case SearchStage.cancelled:
              state = state.copyWith(
                isSearching: false,
                currentProgress: progress,
                wasCancelled: true,
                clearSearchError: true,
              );
            case SearchStage.failed:
              state = state.copyWith(
                isSearching: false,
                currentProgress: progress,
                searchError:
                    progress.error ?? StateError(progress.message),
                wasCancelled: false,
              );
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (_isDisposed || generation != _searchGeneration) {
            _completeIfPending(completer);
            return;
          }
          state = state.copyWith(
            isSearching: false,
            searchError: error,
            wasCancelled: false,
            clearCurrentProgress: true,
          );
          _completeIfPending(completer);
        },
        onDone: () async {
          try {
            if (pendingSave != null) {
              await pendingSave;
            }
          } finally {
            if (!_isDisposed && generation == _searchGeneration) {
              _searchSubscription = null;
              if (identical(_activeCancelToken, cancelToken)) {
                _activeCancelToken = null;
              }
              if (identical(_activeSearchCompleter, completer)) {
                _activeSearchCompleter = null;
              }
            }
            _completeIfPending(completer);
          }
        },
        cancelOnError: true,
      );

      await completer.future;
    } catch (error) {
      if (_isDisposed || generation != _searchGeneration) {
        _completeIfPending(completer);
        return;
      }
      if (cancelToken.isCancelled) {
        state = state.copyWith(
          isSearching: false,
          wasCancelled: true,
          clearSearchError: true,
          clearCurrentProgress: true,
        );
      } else {
        state = state.copyWith(
          isSearching: false,
          searchError: error,
          wasCancelled: false,
          clearCurrentProgress: true,
        );
      }
      _completeIfPending(completer);
    }
  }

  Future<void> _runCopyrightSearch({
    required String query,
    required int generation,
    required CancellationToken cancelToken,
    required Completer<void> completer,
  }) async {
    state = state.copyWith(
      isSearching: true,
      activeQuery: query,
      activeMode: SearchMode.copyright,
      currentProgress: const SearchProgress(
        stage: SearchStage.searchingExact,
        progress: 0.45,
        message: 'Searching copyright & publication registries',
      ),
      clearSearchResult: true,
      clearCopyrightResult: true,
      clearSearchError: true,
      wasCancelled: false,
    );

    try {
      final csState = ref.read(copyrightSearchServiceProvider);
      final service = csState.hasValue
          ? csState.requireValue
          : await ref.read(copyrightSearchServiceProvider.future);
      if (_isStale(generation, cancelToken)) {
        _completeIfPending(completer);
        return;
      }

      final result = await service.search(query, cancelToken: cancelToken);
      if (_isStale(generation, cancelToken)) {
        _completeIfPending(completer);
        return;
      }

      final allProvidersFailed = result.items.isEmpty &&
          result.hasErrors &&
          result.succeededProviders.isEmpty;

      if (allProvidersFailed) {
        state = state.copyWith(
          isSearching: false,
          clearCurrentProgress: true,
          clearCopyrightResult: true,
          searchError: result.providerErrors.first.error,
          wasCancelled: false,
        );
      } else {
        state = state.copyWith(
          isSearching: false,
          clearCurrentProgress: true,
          copyrightResult: result,
          clearSearchError: true,
          wasCancelled: false,
        );
        await ref.read(searchHistoryRepositoryProvider).addEntry(
              query: query,
              mode: SearchMode.copyright.storageKey,
              filtersJson: _buildHistoryFiltersJson(
                mode: SearchMode.copyright,
              ),
              resultCount: result.items.length,
            );
      }
    } on ProviderCancelledException {
      if (!_isDisposed && generation == _searchGeneration) {
        state = state.copyWith(
          isSearching: false,
          wasCancelled: true,
          clearSearchError: true,
          clearCurrentProgress: true,
        );
      }
    } catch (error) {
      if (!_isDisposed && generation == _searchGeneration) {
        state = state.copyWith(
          isSearching: false,
          searchError: error,
          wasCancelled: false,
          clearCurrentProgress: true,
        );
      }
    } finally {
      if (!_isDisposed && generation == _searchGeneration) {
        if (identical(_activeCancelToken, cancelToken)) {
          _activeCancelToken = null;
        }
        if (identical(_activeSearchCompleter, completer)) {
          _activeSearchCompleter = null;
        }
      }
      _completeIfPending(completer);
    }
  }

  /// Cancels any active search via [CancellationToken] and marks the state cancelled.
  void cancelSearch() {
    if (!state.isSearching && _activeCancelToken == null) return;
    _cancelInFlightSearch();
    if (_isDisposed) return;
    state = state.copyWith(
      isSearching: false,
      wasCancelled: true,
      clearSearchError: true,
      clearCurrentProgress: true,
    );
  }

  /// Re-runs the current [HomeState.activeQuery] if present.
  Future<void> retrySearch() async {
    final query = state.activeQuery?.trim() ?? '';
    if (query.isEmpty &&
        !(state.selectedMode == SearchMode.advanced &&
            state.advancedParams.hasAnyFilter)) {
      return;
    }
    await submitSearch(query);
  }

  /// Selects a saved history entry, restoring its locally saved result snapshot
  /// immediately if available (otherwise running a fresh search).
  Future<void> selectHistoryItem(SearchHistoryItem item) async {
    final parsedMode = SearchMode.fromStorageKey(item.mode);
    final effectiveMode =
        parsedMode.isEnabled ? parsedMode : state.selectedMode;
    final restoredAdv = effectiveMode == SearchMode.advanced
        ? _parseAdvancedFromFiltersJson(item.filtersJson)
        : null;
    if (effectiveMode != SearchMode.copyright &&
        effectiveMode != SearchMode.patentability) {
      final snapshot = await ref
          .read(localSearchSnapshotStoreProvider)
          .loadSearchSnapshot(
            query: item.query,
            mode: effectiveMode.storageKey,
            filtersJson: item.filtersJson,
          );
      if (snapshot != null && snapshot.items.isNotEmpty && !_isDisposed) {
        _cancelInFlightSearch();
        state = state.copyWith(
          isSearching: false,
          selectedMode: effectiveMode,
          activeMode: effectiveMode,
          activeQuery: item.query,
          searchResult: snapshot.toExecutedSearchResult(),
          isRestoredFromCache: true,
          cachedResultSavedAt: snapshot.savedAt,
          clearCopyrightResult: true,
          clearSearchError: true,
          clearCurrentProgress: true,
          wasCancelled: false,
          resultsFilter: const ResultsFilterState(),
          advancedParams: restoredAdv?.params ?? state.advancedParams,
          showAdvancedForm: false,
        );
        return;
      }
    }
    state = state.copyWith(
      selectedMode: effectiveMode,
      advancedParams: restoredAdv?.params ?? state.advancedParams,
    );
    await submitSearch(restoredAdv?.rawQuery ?? item.query);
  }

  /// Executes a [SavedSearch], restoring its locally saved snapshot if present
  /// (otherwise running a fresh search).
  Future<void> runSavedSearch(SavedSearch savedSearch) async {
    final parsedMode = SearchMode.fromStorageKey(savedSearch.mode);
    final effectiveMode =
        parsedMode.isEnabled ? parsedMode : state.selectedMode;
    final restoredAdv = effectiveMode == SearchMode.advanced
        ? _parseAdvancedFromFiltersJson(savedSearch.filtersJson)
        : null;
    if (effectiveMode != SearchMode.copyright &&
        effectiveMode != SearchMode.patentability) {
      final snapshot = await ref
          .read(localSearchSnapshotStoreProvider)
          .loadSearchSnapshot(
            query: savedSearch.query,
            mode: effectiveMode.storageKey,
            filtersJson: savedSearch.filtersJson,
          );
      if (snapshot != null && snapshot.items.isNotEmpty && !_isDisposed) {
        _cancelInFlightSearch();
        state = state.copyWith(
          isSearching: false,
          selectedMode: effectiveMode,
          activeMode: effectiveMode,
          activeQuery: savedSearch.query,
          searchResult: snapshot.toExecutedSearchResult(),
          isRestoredFromCache: true,
          cachedResultSavedAt: snapshot.savedAt,
          clearCopyrightResult: true,
          clearSearchError: true,
          clearCurrentProgress: true,
          wasCancelled: false,
          resultsFilter: const ResultsFilterState(),
          advancedParams: restoredAdv?.params ?? state.advancedParams,
          showAdvancedForm: false,
        );
        return;
      }
    }
    state = state.copyWith(
      selectedMode: effectiveMode,
      advancedParams: restoredAdv?.params ?? state.advancedParams,
    );
    await submitSearch(restoredAdv?.rawQuery ?? savedSearch.query);
  }

  /// Resets active search results back to the centered hero search state.
  void clearActiveSearch() {
    _cancelInFlightSearch();
    state = state.copyWith(
      isSearching: false,
      clearActiveQuery: true,
      clearCurrentProgress: true,
      clearSearchResult: true,
      clearCopyrightResult: true,
      clearSearchError: true,
      wasCancelled: false,
      isRestoredFromCache: false,
      clearCachedResultSavedAt: true,
      resultsFilter: const ResultsFilterState(),
      showAdvancedForm: state.selectedMode == SearchMode.advanced,
    );
  }

  /// Sets the active result sort field and resets visible pagination to one page.
  void setSortField(PatentSortField field) {
    final current = state.resultsFilter;
    if (current.sortField == field) return;
    final defaultAscending = switch (field) {
      PatentSortField.status || PatentSortField.country => true,
      PatentSortField.relevance ||
      PatentSortField.filingDate ||
      PatentSortField.pubDate =>
        false,
    };
    state = state.copyWith(
      resultsFilter: current.copyWith(
        sortField: field,
        sortAscending: defaultAscending,
        visibleCount: current.pageSize,
      ),
    );
  }

  /// Toggles ascending vs descending result sort order.
  void toggleSortDirection() {
    final current = state.resultsFilter;
    state = state.copyWith(
      resultsFilter: current.copyWith(
        sortAscending: !current.sortAscending,
        visibleCount: current.pageSize,
      ),
    );
  }

  /// Toggles a country code in the active results filter.
  void toggleCountryFilter(String country) {
    final normalized = country.trim().toUpperCase();
    if (normalized.isEmpty) return;
    final current = state.resultsFilter;
    final next = Set<String>.from(
      current.countries.map((c) => c.trim().toUpperCase()),
    );
    if (!next.add(normalized)) {
      next.remove(normalized);
    }
    state = state.copyWith(
      resultsFilter: current.copyWith(
        countries: Set<String>.unmodifiable(next),
        visibleCount: current.pageSize,
      ),
    );
  }

  /// Toggles a legal status in the active results filter.
  void toggleStatusFilter(PatentStatus status) {
    final current = state.resultsFilter;
    final next = Set<PatentStatus>.from(current.statuses);
    if (!next.add(status)) {
      next.remove(status);
    }
    state = state.copyWith(
      resultsFilter: current.copyWith(
        statuses: Set<PatentStatus>.unmodifiable(next),
        visibleCount: current.pageSize,
      ),
    );
  }

  /// Updates the inclusive lower year bound for results filtering.
  void setYearFrom(int? year) {
    final current = state.resultsFilter;
    if (current.yearFrom == year) return;
    state = state.copyWith(
      resultsFilter: year == null
          ? current.copyWith(
              clearYearFrom: true,
              visibleCount: current.pageSize,
            )
          : current.copyWith(
              yearFrom: year,
              visibleCount: current.pageSize,
            ),
    );
  }

  /// Updates the inclusive upper year bound for results filtering.
  void setYearTo(int? year) {
    final current = state.resultsFilter;
    if (current.yearTo == year) return;
    state = state.copyWith(
      resultsFilter: year == null
          ? current.copyWith(
              clearYearTo: true,
              visibleCount: current.pageSize,
            )
          : current.copyWith(
              yearTo: year,
              visibleCount: current.pageSize,
            ),
    );
  }

  /// Updates the IPC/CPC prefix filter string.
  void setIpcPrefix(String prefix) {
    final current = state.resultsFilter;
    if (current.ipcPrefix == prefix) return;
    state = state.copyWith(
      resultsFilter: current.copyWith(
        ipcPrefix: prefix,
        visibleCount: current.pageSize,
      ),
    );
  }

  /// Clears all active result filters while keeping the current sort options.
  void resetResultsFilters() {
    final current = state.resultsFilter;
    state = state.copyWith(resultsFilter: current.resetFilters());
  }

  /// Advances [ResultsFilterState.visibleCount] by one page for lazy pagination.
  void loadMoreResults() {
    final items = state.searchResult?.items;
    if (items == null || items.isEmpty) return;
    final filtered = applyFilterAndSort(items, state.resultsFilter);
    final nextFilter = state.resultsFilter.loadMore(filtered.length);
    if (nextFilter == state.resultsFilter) return;
    state = state.copyWith(resultsFilter: nextFilter);
  }

  /// Toggles the pinned status of a search history entry in SQLite.
  Future<void> togglePin(SearchHistoryItem item) async {
    await ref
        .read(searchHistoryRepositoryProvider)
        .setPinned(item.id, !item.pinned);
  }

  /// Soft-deletes a search history entry from SQLite and removes its local snapshot.
  Future<void> deleteHistoryItem(String id) async {
    final repo = ref.read(searchHistoryRepositoryProvider);
    final existing = await repo.getById(id);
    await repo.delete(id);
    if (existing != null) {
      await ref.read(localSearchSnapshotStoreProvider).deleteSearchSnapshot(
            query: existing.query,
            mode: existing.mode,
          );
    }
  }

  /// Soft-deletes all non-pinned history entries belonging to a session and
  /// removes their local snapshots.
  Future<void> deleteSession(List<String> itemIds) async {
    if (itemIds.isEmpty) return;
    final repo = ref.read(searchHistoryRepositoryProvider);
    final snapshotStore = ref.read(localSearchSnapshotStoreProvider);
    for (final id in itemIds) {
      final existing = await repo.getById(id);
      await repo.delete(id);
      if (existing != null) {
        await snapshotStore.deleteSearchSnapshot(
          query: existing.query,
          mode: existing.mode,
        );
      }
    }
  }

  Future<List<Patent>> _lookupByNumberDetails({
    required String rawQuery,
    required List<PatentProvider> providers,
    required CancellationToken cancelToken,
  }) async {
    final normalizedNumber = TextNormalizer.normalizePatentNumber(rawQuery);
    if (normalizedNumber.isEmpty) return const <Patent>[];

    final found = <Patent>[];
    for (final provider in providers) {
      if (cancelToken.isCancelled) break;
      if (!provider.capabilities.supportsDetails) continue;
      try {
        final match = await provider.getDetails(
          normalizedNumber,
          cancelToken: cancelToken,
        );
        if (match != null) {
          found.add(match);
        }
      } catch (_) {}
    }
    return const FamilyDeduplicator().deduplicate(found);
  }

  static List<Patent> _filterAdvancedResults(
    List<Patent> source,
    AdvancedSearchParams params,
    PreparedQuery prepared, {
    required bool hasTextQuery,
  }) {
    final applicantLower = params.applicant.trim().toLowerCase();
    final inventorLower = params.inventor.trim().toLowerCase();
    final ipcPrefixes = params.parsedIpcCodes
        .map((c) => c.replaceAll(RegExp(r'\s+'), ''))
        .toList(growable: false);
    final countrySet = params.countries
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet();

    final restrictFields = hasTextQuery &&
        params.searchFields.isNotEmpty &&
        params.searchFields.length < PatentSearchField.values.length;

    const normalizer = TextNormalizer();
    const lemmatizer = RuEnLemmatizer();
    final queryStems = <String>{};
    final queryTokensLower = <String>{};
    if (restrictFields) {
      for (final token in <String>[
        ...prepared.normalized.tokens,
        ...prepared.translatedTerms,
      ]) {
        final lower = token.trim().toLowerCase();
        if (lower.isEmpty) continue;
        queryTokensLower.add(lower);
        queryStems.add(lemmatizer.lemmatizeToken(lower));
      }
      queryStems.addAll(prepared.lemmatizedTokens.map((t) => t.toLowerCase()));
    }

    return source.where((patent) {
      if (applicantLower.isNotEmpty) {
        final hasApplicant = patent.applicants.any(
          (a) => a.toLowerCase().contains(applicantLower),
        );
        if (!hasApplicant) return false;
      }

      if (inventorLower.isNotEmpty) {
        final hasInventor = patent.inventors.any(
          (i) => i.toLowerCase().contains(inventorLower),
        );
        if (!hasInventor) return false;
      }

      if (ipcPrefixes.isNotEmpty) {
        final allCodes = <String>[...patent.ipc, ...patent.cpc];
        final matchesIpc = ipcPrefixes.any(
          (prefix) => allCodes.any(
            (code) => code
                .trim()
                .toUpperCase()
                .replaceAll(RegExp(r'\s+'), '')
                .startsWith(prefix),
          ),
        );
        if (!matchesIpc) return false;
      }

      if (countrySet.isNotEmpty) {
        if (!countrySet.contains(patent.country.trim().toUpperCase())) {
          return false;
        }
      }

      if (params.yearFrom != null || params.yearTo != null) {
        final date = patent.pubDate ?? patent.filingDate ?? patent.priorityDate;
        if (date == null) return false;
        final year = date.toUtc().year;
        if (params.yearFrom != null && year < params.yearFrom!) return false;
        if (params.yearTo != null && year > params.yearTo!) return false;
      }

      if (params.status != null && patent.status != params.status) {
        return false;
      }

      if (restrictFields && queryTokensLower.isNotEmpty) {
        final fieldBuffers = <String>[
          if (params.searchFields.contains(PatentSearchField.title))
            patent.title,
          if (params.searchFields.contains(PatentSearchField.abstract) &&
              patent.abstract != null)
            patent.abstract!,
          if (params.searchFields.contains(PatentSearchField.claims) &&
              patent.claims != null)
            patent.claims!,
        ];
        final haystack = fieldBuffers.join(' ');
        if (haystack.trim().isEmpty) return false;

        final haystackLower = haystack.toLowerCase();
        final haystackStems = lemmatizer
            .uniqueLemmas(normalizer.normalize(haystack).tokens)
            .toSet();
        final matched = queryTokensLower.any(haystackLower.contains) ||
            queryStems.any(haystackStems.contains);
        if (!matched) return false;
      }

      return true;
    }).toList(growable: false);
  }

  String _buildHistoryFiltersJson({
    required SearchMode mode,
    AdvancedSearchParams? adv,
    String? rawQuery,
  }) {
    final payload = <String, dynamic>{
      'sessionId': currentSessionId,
      'sessionStartedAt': currentSessionStartedAt.toIso8601String(),
    };
    if (mode == SearchMode.advanced && adv != null && adv.hasAnyFilter) {
      payload['advanced'] = <String, dynamic>{
        if (rawQuery != null && rawQuery.trim().isNotEmpty)
          'rawQuery': rawQuery.trim(),
        if (adv.applicant.trim().isNotEmpty) 'applicant': adv.applicant.trim(),
        if (adv.inventor.trim().isNotEmpty) 'inventor': adv.inventor.trim(),
        if (adv.ipcCpc.trim().isNotEmpty) 'ipcCpc': adv.ipcCpc.trim(),
        if (adv.countries.isNotEmpty) 'countries': adv.countries.toList()..sort(),
        if (adv.yearFrom != null) 'yearFrom': adv.yearFrom,
        if (adv.yearTo != null) 'yearTo': adv.yearTo,
        if (adv.status != null) 'status': adv.status!.name,
      };
    }
    return jsonEncode(payload);
  }

  static ({AdvancedSearchParams params, String? rawQuery})?
      _parseAdvancedFromFiltersJson(String? filtersJson) {
    if (filtersJson == null || filtersJson.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(filtersJson);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final rawAdv = decoded['advanced'];
      if (rawAdv is! Map<String, dynamic>) {
        return null;
      }
      final rawCountries = rawAdv['countries'];
      final countries = rawCountries is List
          ? rawCountries
              .map((c) => c.toString().trim().toUpperCase())
              .where((c) => c.isNotEmpty)
              .toSet()
          : const <String>{};
      final rawStatus = rawAdv['status'] as String?;
      final status = rawStatus == null
          ? null
          : PatentStatus.values.where((s) => s.name == rawStatus).firstOrNull;
      final rawQuery = rawAdv['rawQuery'] as String?;
      final trimmedRawQuery =
          rawQuery != null && rawQuery.trim().isNotEmpty ? rawQuery.trim() : null;
      return (
        params: AdvancedSearchParams(
          applicant: (rawAdv['applicant'] as String?) ?? '',
          inventor: (rawAdv['inventor'] as String?) ?? '',
          ipcCpc: (rawAdv['ipcCpc'] as String?) ?? '',
          countries: Set<String>.unmodifiable(countries),
          yearFrom: (rawAdv['yearFrom'] as num?)?.toInt(),
          yearTo: (rawAdv['yearTo'] as num?)?.toInt(),
          status: status,
        ),
        rawQuery: trimmedRawQuery,
      );
    } on FormatException {
      return null;
    }
  }

  static int _modeCategory(SearchMode mode) {
    return switch (mode) {
      SearchMode.patentability => 1,
      SearchMode.copyright => 2,
      SearchMode.standard || SearchMode.advanced || SearchMode.byNumber => 0,
    };
  }

  bool _isStale(int generation, CancellationToken cancelToken) =>
      _isDisposed || generation != _searchGeneration || cancelToken.isCancelled;

  void _cancelInFlightSearch() {
    _searchGeneration++;
    _activeCancelToken?.cancel();
    _activeCancelToken = null;
    final sub = _searchSubscription;
    _searchSubscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    _completeIfPending(_activeSearchCompleter);
    _activeSearchCompleter = null;
  }

  static void _completeIfPending(Completer<void>? completer) {
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }
}

/// Global provider for the main patent search workspace controller.
final homeControllerProvider = NotifierProvider<HomeController, HomeState>(
  HomeController.new,
);

/// Facet counts extracted from the current unfiltered search results.
final resultsFacetsProvider = Provider<ResultFacets>((ref) {
  final items = ref.watch(
    homeControllerProvider.select((s) => s.searchResult?.items),
  );
  return extractResultFacets(items ?? const <Patent>[]);
});

/// Filtered and sorted patent results derived from [homeControllerProvider].
final filteredResultsProvider = Provider<List<Patent>>((ref) {
  final items = ref.watch(
    homeControllerProvider.select((s) => s.searchResult?.items),
  );
  final filter = ref.watch(
    homeControllerProvider.select((s) => s.resultsFilter),
  );
  return applyFilterAndSort(items ?? const <Patent>[], filter);
});
