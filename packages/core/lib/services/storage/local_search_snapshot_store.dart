import 'dart:convert';

import 'package:meta/meta.dart';

import '../../domain/interfaces/settings_repository.dart';
import '../../domain/interfaces/storage_repositories.dart';
import '../../domain/models/patent.dart';
import '../search/language_detector.dart';
import '../search/provider_query_builder.dart';
import '../search/search_progress.dart';
import '../search/stemmer.dart';
import '../search/text_normalizer.dart';

/// Lightweight metadata entry for a locally persisted recent search snapshot.
@immutable
class SavedSearchSnapshotSummary {
  const SavedSearchSnapshotSummary({
    required this.id,
    required this.query,
    required this.mode,
    required this.savedAt,
    required this.itemCount,
    this.filtersJson,
  });

  factory SavedSearchSnapshotSummary.fromJson(Map<String, dynamic> json) {
    return SavedSearchSnapshotSummary(
      id: (json['id'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      mode: (json['mode'] ?? 'standard').toString(),
      filtersJson: json['filtersJson'] as String?,
      savedAt: DateTime.tryParse((json['savedAt'] ?? '').toString())?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      itemCount: (json['itemCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String query;
  final String mode;
  final String? filtersJson;
  final DateTime savedAt;
  final int itemCount;

  String get snapshotKey => '${LocalSearchSnapshotStore.snapshotKeyPrefix}$id';

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'query': query,
        'mode': mode,
        if (filtersJson != null) 'filtersJson': filtersJson,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'itemCount': itemCount,
      };
}

/// Full locally stored search result snapshot that can be restored offline.
@immutable
class SavedSearchSnapshot {
  const SavedSearchSnapshot({
    required this.id,
    required this.query,
    required this.mode,
    required this.savedAt,
    required this.items,
    required this.totalRawHits,
    required this.deduplicatedCount,
    this.filtersJson,
    this.succeededProviders = const <String>[],
  });

  factory SavedSearchSnapshot.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = <Patent>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is Map<String, dynamic>) {
          items.add(Patent.fromJson(entry));
        } else if (entry is Map) {
          items.add(
            Patent.fromJson(
              entry.map((key, value) => MapEntry(key.toString(), value)),
            ),
          );
        }
      }
    }

    final rawSucceeded = json['succeededProviders'];
    final succeeded = rawSucceeded is List
        ? rawSucceeded.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    return SavedSearchSnapshot(
      id: (json['id'] ?? '').toString(),
      query: (json['query'] ?? '').toString(),
      mode: (json['mode'] ?? 'standard').toString(),
      filtersJson: json['filtersJson'] as String?,
      savedAt: DateTime.tryParse((json['savedAt'] ?? '').toString())?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      totalRawHits: (json['totalRawHits'] as num?)?.toInt() ?? items.length,
      deduplicatedCount:
          (json['deduplicatedCount'] as num?)?.toInt() ?? items.length,
      succeededProviders: List<String>.unmodifiable(succeeded),
      items: List<Patent>.unmodifiable(items),
    );
  }

  final String id;
  final String query;
  final String mode;
  final String? filtersJson;
  final DateTime savedAt;
  final int totalRawHits;
  final int deduplicatedCount;
  final List<String> succeededProviders;
  final List<Patent> items;

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'query': query,
        'mode': mode,
        if (filtersJson != null) 'filtersJson': filtersJson,
        'savedAt': savedAt.toUtc().toIso8601String(),
        'totalRawHits': totalRawHits,
        'deduplicatedCount': deduplicatedCount,
        'succeededProviders': succeededProviders,
        'items': items.map((p) => p.toJson()).toList(growable: false),
      };

  /// Reconstructs an [ExecutedSearchResult] with a normalized [PreparedQuery]
  /// so highlighting, facets, sorting, and filtering work immediately offline.
  ExecutedSearchResult toExecutedSearchResult() {
    const normalizer = TextNormalizer();
    const detector = LanguageDetector();
    const lemmatizer = RuEnLemmatizer(languageDetector: detector);
    final normalized = normalizer.normalize(query);
    final detectedLang = detector.detectPrimary(query, fallback: 'unknown');
    final lemmatized = lemmatizer.lemmatizeTokens(normalized.tokens);

    final prepared = PreparedQuery(
      originalQuery: query,
      detectedLanguage: detectedLang,
      normalized: normalized,
      lemmatizedTokens: lemmatized,
      englishQuery: detectedLang == 'en' ? normalized.cleaned : query,
      russianQuery: detectedLang == 'ru' ? normalized.cleaned : '',
      extractedPatentNumber: normalized.extractedPatentNumber,
    );

    return ExecutedSearchResult(
      preparedQuery: prepared,
      items: items,
      totalRawHits: totalRawHits,
      deduplicatedCount: deduplicatedCount,
      tiersExecuted: const <SearchTier>[SearchTier.exact],
      queryPlans: const <ProviderQueryPlan>[],
      elapsed: Duration.zero,
      succeededProviders: succeededProviders,
    );
  }
}

/// Persists full patent documents for **favorites** (non-expiring offline copies)
/// and result snapshots for the most recent searches (default: last 10 queries)
/// inside the encrypted local SQLite database.
class LocalSearchSnapshotStore {
  LocalSearchSnapshotStore({
    required PatentCacheRepository cacheRepository,
    required SettingsRepository settingsRepository,
    this.maxRecentSnapshots = 10,
    this.maxPatentsPerSnapshot = 100,
    DateTime Function()? clock,
  })  : _cacheRepository = cacheRepository,
        _settingsRepository = settingsRepository,
        _clock = clock ?? DateTime.now;

  static const String favoriteKeyPrefix = 'favorite_patent:';
  static const String favoriteNumKeyPrefix = 'favorite_patent_num:';
  static const String snapshotKeyPrefix = 'search_snapshot:';
  static const String snapshotIndexSettingKey = 'recent_search_snapshots_v1';

  final PatentCacheRepository _cacheRepository;
  final SettingsRepository _settingsRepository;
  final int maxRecentSnapshots;
  final int maxPatentsPerSnapshot;
  final DateTime Function() _clock;

  /// Saves a full, non-expiring offline copy of a bookmarked [patent].
  Future<void> saveFavoritePatent(Patent patent) async {
    final payload = jsonEncode(patent.toJson());
    final idKey = '$favoriteKeyPrefix${patent.id.trim()}';
    await _cacheRepository.put(
      patentKey: idKey,
      patentJson: payload,
      expiresAt: null,
    );

    final normNum = _normalizeNumber(patent.number);
    if (normNum.isNotEmpty) {
      await _cacheRepository.put(
        patentKey: '$favoriteNumKeyPrefix$normNum',
        patentJson: payload,
        expiresAt: null,
      );
    }
  }

  /// Loads a saved offline copy of a favorite patent by [patentId] or [patentNumber].
  Future<Patent?> loadFavoritePatent({
    required String patentId,
    String? patentNumber,
  }) async {
    final trimmedId = patentId.trim();
    if (trimmedId.isNotEmpty) {
      final byId = await _cacheRepository.getByKey(
        '$favoriteKeyPrefix$trimmedId',
        ignoreExpired: true,
      );
      if (byId != null) {
        final decoded = _tryDecodePatent(byId.patentJson);
        if (decoded != null) return decoded;
      }
    }

    if (patentNumber != null) {
      final normNum = _normalizeNumber(patentNumber);
      if (normNum.isNotEmpty) {
        final byNum = await _cacheRepository.getByKey(
          '$favoriteNumKeyPrefix$normNum',
          ignoreExpired: true,
        );
        if (byNum != null) {
          return _tryDecodePatent(byNum.patentJson);
        }
      }
    }

    return null;
  }

  /// Deletes offline copies for a removed favorite patent.
  Future<void> removeFavoritePatent({
    required String patentId,
    String? patentNumber,
  }) async {
    final trimmedId = patentId.trim();
    if (trimmedId.isNotEmpty) {
      await _cacheRepository.deleteByKey('$favoriteKeyPrefix$trimmedId');
    }
    if (patentNumber != null) {
      final normNum = _normalizeNumber(patentNumber);
      if (normNum.isNotEmpty) {
        await _cacheRepository.deleteByKey('$favoriteNumKeyPrefix$normNum');
      }
    }
  }

  /// Saves a result snapshot for a recent search, deduplicating identical
  /// `(mode, query)` entries and evicting snapshots older than [maxRecentSnapshots].
  Future<void> saveSearchSnapshot({
    required String query,
    required String mode,
    required ExecutedSearchResult result,
    String? filtersJson,
  }) async {
    final trimmedQuery = query.trim();
    final trimmedMode = mode.trim().toLowerCase();
    if (trimmedQuery.isEmpty || result.items.isEmpty) {
      return;
    }

    final existing = await listRecentSnapshots();
    final queryLower = trimmedQuery.toLowerCase();
    final matching = existing
        .where(
          (s) =>
              s.mode.toLowerCase() == trimmedMode &&
              s.query.trim().toLowerCase() == queryLower,
        )
        .toList(growable: false);
    final remaining = existing
        .where(
          (s) => !(s.mode.toLowerCase() == trimmedMode &&
              s.query.trim().toLowerCase() == queryLower),
        )
        .toList(growable: true);

    for (final old in matching) {
      await _cacheRepository.deleteByKey(old.snapshotKey);
    }

    final now = _clock().toUtc();
    final cappedItems = result.items.length > maxPatentsPerSnapshot
        ? result.items.take(maxPatentsPerSnapshot).toList(growable: false)
        : result.items;
    final id = '${now.microsecondsSinceEpoch}_${trimmedMode.hashCode.abs()}';

    final snapshot = SavedSearchSnapshot(
      id: id,
      query: trimmedQuery,
      mode: trimmedMode,
      filtersJson: filtersJson,
      savedAt: now,
      totalRawHits: result.totalRawHits,
      deduplicatedCount: result.deduplicatedCount,
      succeededProviders: result.succeededProviders,
      items: cappedItems,
    );

    await _cacheRepository.put(
      patentKey: '$snapshotKeyPrefix$id',
      patentJson: jsonEncode(snapshot.toJson()),
      expiresAt: null,
    );

    final summary = SavedSearchSnapshotSummary(
      id: id,
      query: trimmedQuery,
      mode: trimmedMode,
      filtersJson: filtersJson,
      savedAt: now,
      itemCount: cappedItems.length,
    );
    remaining.insert(0, summary);

    while (remaining.length > maxRecentSnapshots) {
      final evicted = remaining.removeLast();
      await _cacheRepository.deleteByKey(evicted.snapshotKey);
    }

    await _writeIndex(remaining);
  }

  /// Loads the most recent locally saved snapshot matching `(mode, query)`.
  /// Prefers an exact [filtersJson] match when multiple exist.
  Future<SavedSearchSnapshot?> loadSearchSnapshot({
    required String query,
    required String mode,
    String? filtersJson,
  }) async {
    final trimmedQuery = query.trim().toLowerCase();
    final trimmedMode = mode.trim().toLowerCase();
    if (trimmedQuery.isEmpty) return null;

    final index = await listRecentSnapshots();
    SavedSearchSnapshotSummary? match;
    if (filtersJson != null) {
      for (final s in index) {
        if (s.mode.toLowerCase() == trimmedMode &&
            s.query.trim().toLowerCase() == trimmedQuery &&
            s.filtersJson == filtersJson) {
          match = s;
          break;
        }
      }
    }
    match ??= _findFirstMatch(index, trimmedMode, trimmedQuery);
    if (match == null) return null;

    final entry = await _cacheRepository.getByKey(
      match.snapshotKey,
      ignoreExpired: true,
    );
    if (entry == null) return null;

    try {
      final decoded = jsonDecode(entry.patentJson);
      if (decoded is Map<String, dynamic>) {
        return SavedSearchSnapshot.fromJson(decoded);
      }
      if (decoded is Map) {
        return SavedSearchSnapshot.fromJson(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {}
    return null;
  }

  /// Returns summaries of all saved recent search snapshots (newest first).
  Future<List<SavedSearchSnapshotSummary>> listRecentSnapshots() async {
    final raw = await _settingsRepository.getSetting(snapshotIndexSettingKey);
    if (raw == null || raw.trim().isEmpty) {
      return const <SavedSearchSnapshotSummary>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <SavedSearchSnapshotSummary>[];
      final list = <SavedSearchSnapshotSummary>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          list.add(SavedSearchSnapshotSummary.fromJson(item));
        } else if (item is Map) {
          list.add(
            SavedSearchSnapshotSummary.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
      return list;
    } catch (_) {
      return const <SavedSearchSnapshotSummary>[];
    }
  }

  /// Removes a saved search snapshot matching `(mode, query)`.
  Future<void> deleteSearchSnapshot({
    required String query,
    required String mode,
  }) async {
    final trimmedQuery = query.trim().toLowerCase();
    final trimmedMode = mode.trim().toLowerCase();
    if (trimmedQuery.isEmpty) return;

    final existing = await listRecentSnapshots();
    final toDelete = existing.where(
      (s) =>
          s.mode.toLowerCase() == trimmedMode &&
          s.query.trim().toLowerCase() == trimmedQuery,
    );
    for (final s in toDelete) {
      await _cacheRepository.deleteByKey(s.snapshotKey);
    }

    final kept = existing
        .where(
          (s) => !(s.mode.toLowerCase() == trimmedMode &&
              s.query.trim().toLowerCase() == trimmedQuery),
        )
        .toList(growable: false);
    if (kept.length != existing.length) {
      await _writeIndex(kept);
    }
  }

  /// Deletes all saved recent search snapshots WITHOUT touching saved favorites.
  Future<void> clearSearchSnapshots() async {
    final existing = await listRecentSnapshots();
    for (final s in existing) {
      await _cacheRepository.deleteByKey(s.snapshotKey);
    }
    await _settingsRepository.setSetting(snapshotIndexSettingKey, '[]');
  }

  Future<void> _writeIndex(List<SavedSearchSnapshotSummary> items) async {
    await _settingsRepository.setSetting(
      snapshotIndexSettingKey,
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  static SavedSearchSnapshotSummary? _findFirstMatch(
    List<SavedSearchSnapshotSummary> index,
    String modeLower,
    String queryLower,
  ) {
    for (final s in index) {
      if (s.mode.toLowerCase() == modeLower &&
          s.query.trim().toLowerCase() == queryLower) {
        return s;
      }
    }
    return null;
  }

  static Patent? _tryDecodePatent(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<String, dynamic>) {
        return Patent.fromJson(decoded);
      }
      if (decoded is Map) {
        return Patent.fromJson(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {}
    return null;
  }

  static String _normalizeNumber(String number) =>
      number.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
}
