import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../../data/db/app_database.dart';
import '../../domain/models/favorite_item.dart';
import '../../domain/models/patent_cache_entry.dart';
import '../../domain/models/patent_collection.dart';
import '../../domain/models/patent_note.dart';
import '../../domain/models/saved_search.dart';
import '../../domain/models/search_history_item.dart';
import '../../domain/models/translation_cache_entry.dart';
import '../../domain/models/user_profile.dart';
import 'patdata_crypto.dart';
import 'patdata_exceptions.dart';

/// Strategy used when an incoming `.patdata` record collides with a local row.
enum ConflictResolutionStrategy {
  lastWriteWins,
  preferIncoming,
  preferLocal,
}

/// Outcome recorded for a single conflicting record during import.
enum PatdataConflictResolution {
  incoming,
  local,
}

/// Options controlling which user tables are included in a `.patdata` export.
///
/// Auth tokens and secret settings are ALWAYS excluded regardless of options.
@immutable
class PatdataExportOptions {
  const PatdataExportOptions({
    this.includeHistory = true,
    this.includeFavorites = true,
    this.includeCollections = true,
    this.includeNotes = true,
    this.includeSavedSearches = true,
    this.includeSettings = true,
    this.includeTranslationCache = true,
    this.includeUserProfiles = false,
    this.includePatentCache = false,
  });

  factory PatdataExportOptions.fromJson(Map<String, dynamic> json) {
    return PatdataExportOptions(
      includeHistory: json['includeHistory'] as bool? ?? true,
      includeFavorites: json['includeFavorites'] as bool? ?? true,
      includeCollections: json['includeCollections'] as bool? ?? true,
      includeNotes: json['includeNotes'] as bool? ?? true,
      includeSavedSearches: json['includeSavedSearches'] as bool? ?? true,
      includeSettings: json['includeSettings'] as bool? ?? true,
      includeTranslationCache: json['includeTranslationCache'] as bool? ?? true,
      includeUserProfiles: json['includeUserProfiles'] as bool? ?? false,
      includePatentCache: json['includePatentCache'] as bool? ?? false,
    );
  }

  final bool includeHistory;
  final bool includeFavorites;
  final bool includeCollections;
  final bool includeNotes;
  final bool includeSavedSearches;
  final bool includeSettings;
  final bool includeTranslationCache;
  final bool includeUserProfiles;
  final bool includePatentCache;

  PatdataExportOptions copyWith({
    bool? includeHistory,
    bool? includeFavorites,
    bool? includeCollections,
    bool? includeNotes,
    bool? includeSavedSearches,
    bool? includeSettings,
    bool? includeTranslationCache,
    bool? includeUserProfiles,
    bool? includePatentCache,
  }) {
    return PatdataExportOptions(
      includeHistory: includeHistory ?? this.includeHistory,
      includeFavorites: includeFavorites ?? this.includeFavorites,
      includeCollections: includeCollections ?? this.includeCollections,
      includeNotes: includeNotes ?? this.includeNotes,
      includeSavedSearches: includeSavedSearches ?? this.includeSavedSearches,
      includeSettings: includeSettings ?? this.includeSettings,
      includeTranslationCache:
          includeTranslationCache ?? this.includeTranslationCache,
      includeUserProfiles: includeUserProfiles ?? this.includeUserProfiles,
      includePatentCache: includePatentCache ?? this.includePatentCache,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'includeHistory': includeHistory,
      'includeFavorites': includeFavorites,
      'includeCollections': includeCollections,
      'includeNotes': includeNotes,
      'includeSavedSearches': includeSavedSearches,
      'includeSettings': includeSettings,
      'includeTranslationCache': includeTranslationCache,
      'includeUserProfiles': includeUserProfiles,
      'includePatentCache': includePatentCache,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PatdataExportOptions &&
        other.includeHistory == includeHistory &&
        other.includeFavorites == includeFavorites &&
        other.includeCollections == includeCollections &&
        other.includeNotes == includeNotes &&
        other.includeSavedSearches == includeSavedSearches &&
        other.includeSettings == includeSettings &&
        other.includeTranslationCache == includeTranslationCache &&
        other.includeUserProfiles == includeUserProfiles &&
        other.includePatentCache == includePatentCache;
  }

  @override
  int get hashCode => Object.hash(
        includeHistory,
        includeFavorites,
        includeCollections,
        includeNotes,
        includeSavedSearches,
        includeSettings,
        includeTranslationCache,
        includeUserProfiles,
        includePatentCache,
      );
}

/// Details of a per-record merge conflict detected during `.patdata` import.
@immutable
class PatdataConflict {
  const PatdataConflict({
    required this.entityType,
    required this.recordId,
    required this.localUpdatedAt,
    required this.incomingUpdatedAt,
    required this.resolution,
  });

  final String entityType;
  final String recordId;
  final DateTime localUpdatedAt;
  final DateTime incomingUpdatedAt;
  final PatdataConflictResolution resolution;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PatdataConflict &&
        other.entityType == entityType &&
        other.recordId == recordId &&
        other.localUpdatedAt.toUtc() == localUpdatedAt.toUtc() &&
        other.incomingUpdatedAt.toUtc() == incomingUpdatedAt.toUtc() &&
        other.resolution == resolution;
  }

  @override
  int get hashCode => Object.hash(
        entityType,
        recordId,
        localUpdatedAt.toUtc(),
        incomingUpdatedAt.toUtc(),
        resolution,
      );

  @override
  String toString() {
    return 'PatdataConflict(entityType: $entityType, recordId: $recordId, '
        'localUpdatedAt: ${localUpdatedAt.toUtc().toIso8601String()}, '
        'incomingUpdatedAt: ${incomingUpdatedAt.toUtc().toIso8601String()}, '
        'resolution: ${resolution.name})';
  }
}

/// Aggregated result of importing and sync-merging a `.patdata` archive.
@immutable
class PatdataImportSummary {
  PatdataImportSummary({
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
    required this.schemaVersion,
    required DateTime exportedAt,
    this.formatVersion = PatdataService.currentFormatVersion,
  })  : importedCounts = Map<String, int>.unmodifiable(importedCounts),
        updatedCounts = Map<String, int>.unmodifiable(updatedCounts),
        skippedCounts = Map<String, int>.unmodifiable(skippedCounts),
        conflicts = List<PatdataConflict>.unmodifiable(conflicts),
        exportedAt = exportedAt.toUtc();

  final Map<String, int> importedCounts;
  final Map<String, int> updatedCounts;
  final Map<String, int> skippedCounts;
  final List<PatdataConflict> conflicts;
  final int schemaVersion;
  final DateTime exportedAt;
  final int formatVersion;

  int get totalImported => importedCounts.values.fold(0, (a, b) => a + b);
  int get totalUpdated => updatedCounts.values.fold(0, (a, b) => a + b);
  int get totalSkipped => skippedCounts.values.fold(0, (a, b) => a + b);
  bool get hasConflicts => conflicts.isNotEmpty;
}

class _SettingRecord {
  const _SettingRecord({
    required this.id,
    required this.key,
    required this.value,
    required this.updatedAt,
    required this.deleted,
    required this.deviceId,
    required this.schemaVersion,
  });

  factory _SettingRecord.fromJson(Map<String, dynamic> json) {
    return _SettingRecord(
      id: json['id'] as String,
      key: json['key'] as String,
      value: json['value'] as String,
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
    );
  }

  factory _SettingRecord.fromRow(SettingsEntry row) {
    return _SettingRecord(
      id: row.id,
      key: row.key,
      value: row.value,
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  final String id;
  final String key;
  final String value;
  final DateTime updatedAt;
  final bool deleted;
  final String deviceId;
  final int schemaVersion;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'key': key,
      'value': value,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'deleted': deleted,
      'deviceId': deviceId,
      'schemaVersion': schemaVersion,
    };
  }

  bool matches(_SettingRecord other) {
    return id == other.id &&
        key == other.key &&
        value == other.value &&
        updatedAt.toUtc() == other.updatedAt.toUtc() &&
        deleted == other.deleted &&
        deviceId == other.deviceId &&
        schemaVersion == other.schemaVersion;
  }
}

/// Encrypted `.patdata` export/import and LWW sync-merge service backed by
/// [AppDatabase].
class PatdataService {
  PatdataService(
    this._db, {
    PatdataCrypto? crypto,
    DateTime Function()? clock,
  })  : _crypto = crypto ?? PatdataCrypto(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  static const int currentFormatVersion = 1;
  static const String manifestEntryName = 'manifest.json';
  static const String dataEntryName = 'data.json';

  static const String entityCollections = 'collections';
  static const String entityFavorites = 'favorites';
  static const String entityNotes = 'notes';
  static const String entitySearchHistory = 'searchHistory';
  static const String entitySavedSearches = 'savedSearches';
  static const String entitySettings = 'settings';
  static const String entityTranslationCache = 'translationCache';
  static const String entityUserProfiles = 'userProfiles';
  static const String entityPatentCache = 'patentCache';

  final AppDatabase _db;
  final PatdataCrypto _crypto;
  final DateTime Function() _clock;

  /// Returns `true` for settings keys that hold auth tokens, secrets, or other
  /// sensitive credentials that must never be exported in `.patdata` archives.
  static bool isSensitiveSettingKey(String key) {
    final normalized = key.trim().toLowerCase();
    return normalized.contains('token') ||
        normalized.contains('secret') ||
        normalized.contains('password') ||
        normalized.contains('passwd') ||
        normalized.contains('passphrase') ||
        normalized.contains('api_key') ||
        normalized.contains('apikey') ||
        normalized.contains('api-key') ||
        normalized.contains('private_key') ||
        normalized.contains('privatekey') ||
        normalized.contains('credential') ||
        normalized.contains('cookie');
  }

  /// Exports selected tables (including `deleted = true` tombstones for sync,
  /// excluding sensitive settings keys) into a ZIP archive encrypted with
  /// [PatdataCrypto].
  Future<Uint8List> exportArchive({
    required String password,
    PatdataExportOptions options = const PatdataExportOptions(),
  }) async {
    final exportedAt = _clock().toUtc();
    final tables = <String, List<Map<String, dynamic>>>{};
    final counts = <String, int>{};

    if (options.includeCollections) {
      final rows = await _db.select(_db.collectionEntries).get();
      final jsonRows =
          rows.map((r) => _mapCollection(r).toJson()).toList(growable: false);
      tables[entityCollections] = jsonRows;
      counts[entityCollections] = jsonRows.length;
    }

    if (options.includeFavorites) {
      final rows = await _db.select(_db.favoriteEntries).get();
      final jsonRows =
          rows.map((r) => _mapFavorite(r).toJson()).toList(growable: false);
      tables[entityFavorites] = jsonRows;
      counts[entityFavorites] = jsonRows.length;
    }

    if (options.includeNotes) {
      final rows = await _db.select(_db.noteEntries).get();
      final jsonRows =
          rows.map((r) => _mapNote(r).toJson()).toList(growable: false);
      tables[entityNotes] = jsonRows;
      counts[entityNotes] = jsonRows.length;
    }

    if (options.includeHistory) {
      final rows = await _db.select(_db.searchHistoryEntries).get();
      final jsonRows =
          rows.map((r) => _mapHistory(r).toJson()).toList(growable: false);
      tables[entitySearchHistory] = jsonRows;
      counts[entitySearchHistory] = jsonRows.length;
    }

    if (options.includeSavedSearches) {
      final rows = await _db.select(_db.savedSearchEntries).get();
      final jsonRows =
          rows.map((r) => _mapSavedSearch(r).toJson()).toList(growable: false);
      tables[entitySavedSearches] = jsonRows;
      counts[entitySavedSearches] = jsonRows.length;
    }

    if (options.includeSettings) {
      final rows = await _db.select(_db.settingsEntries).get();
      final jsonRows = rows
          .where((r) => !isSensitiveSettingKey(r.key))
          .map((r) => _SettingRecord.fromRow(r).toJson())
          .toList(growable: false);
      tables[entitySettings] = jsonRows;
      counts[entitySettings] = jsonRows.length;
    }

    if (options.includeTranslationCache) {
      final rows = await _db.select(_db.translationCacheEntries).get();
      final jsonRows = rows
          .map((r) => _mapTranslationCache(r).toJson())
          .toList(growable: false);
      tables[entityTranslationCache] = jsonRows;
      counts[entityTranslationCache] = jsonRows.length;
    }

    if (options.includeUserProfiles) {
      final rows = await _db.select(_db.userProfiles).get();
      final jsonRows =
          rows.map((r) => _mapUserProfile(r).toJson()).toList(growable: false);
      tables[entityUserProfiles] = jsonRows;
      counts[entityUserProfiles] = jsonRows.length;
    }

    if (options.includePatentCache) {
      final rows = await _db.select(_db.patentCacheEntries).get();
      final jsonRows =
          rows.map((r) => _mapPatentCache(r).toJson()).toList(growable: false);
      tables[entityPatentCache] = jsonRows;
      counts[entityPatentCache] = jsonRows.length;
    }

    final exportedAtIso = exportedAt.toIso8601String();
    final manifest = <String, dynamic>{
      'formatVersion': currentFormatVersion,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': exportedAtIso,
      'options': options.toJson(),
      'counts': counts,
    };

    final payload = <String, dynamic>{
      'formatVersion': currentFormatVersion,
      'schemaVersion': _db.schemaVersion,
      'exportedAt': exportedAtIso,
      'tables': tables,
    };

    final archive = Archive()
      ..addFile(ArchiveFile.string(manifestEntryName, jsonEncode(manifest)))
      ..addFile(ArchiveFile.string(dataEntryName, jsonEncode(payload)));

    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
    return _crypto.encrypt(zipBytes, password: password);
  }

  /// Decrypts [bytes], validates format and schema versions, and atomically
  /// sync-merges every table in the archive into [_db].
  Future<PatdataImportSummary> importArchive({
    required Uint8List bytes,
    required String password,
    ConflictResolutionStrategy strategy =
        ConflictResolutionStrategy.lastWriteWins,
  }) async {
    final zipBytes = await _crypto.decrypt(bytes, password: password);

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes, verify: true);
    } on Object catch (error) {
      throw PatdataCorruptedException.withCause(
        'Decrypted .patdata payload is not a valid ZIP archive.',
        cause: error,
      );
    }

    final dataEntry = archive.findFile(dataEntryName);
    if (dataEntry == null || !dataEntry.isFile) {
      throw const PatdataCorruptedException(
        'Missing $dataEntryName inside .patdata archive.',
      );
    }

    final Map<String, dynamic> root;
    try {
      final rawJson = utf8.decode(dataEntry.content);
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw const PatdataCorruptedException(
          'Root payload in $dataEntryName must be a JSON object.',
        );
      }
      root = decoded;
    } on PatdataException {
      rethrow;
    } on Object catch (error) {
      throw PatdataCorruptedException.withCause(
        'Malformed JSON in $dataEntryName.',
        cause: error,
      );
    }

    final formatVersionRaw = root['formatVersion'];
    if (formatVersionRaw is! num) {
      throw const PatdataCorruptedException(
        'Missing or invalid formatVersion in .patdata payload.',
      );
    }
    final formatVersion = formatVersionRaw.toInt();
    if (formatVersion < 1) {
      throw const PatdataCorruptedException(
        'Invalid formatVersion (< 1) in .patdata payload.',
      );
    }
    if (formatVersion > currentFormatVersion) {
      throw PatdataUnsupportedVersionException(
        'Unsupported .patdata formatVersion $formatVersion '
        '(max supported: $currentFormatVersion).',
        foundVersion: formatVersion,
        maxSupportedVersion: currentFormatVersion,
      );
    }

    final schemaVersionRaw = root['schemaVersion'];
    if (schemaVersionRaw is! num) {
      throw const PatdataCorruptedException(
        'Missing or invalid schemaVersion in .patdata payload.',
      );
    }
    final schemaVersion = schemaVersionRaw.toInt();
    if (schemaVersion < 1) {
      throw const PatdataCorruptedException(
        'Invalid schemaVersion (< 1) in .patdata payload.',
      );
    }
    if (schemaVersion > _db.schemaVersion) {
      throw PatdataUnsupportedVersionException(
        'Unsupported database schemaVersion $schemaVersion '
        '(max supported: ${_db.schemaVersion}).',
        foundVersion: schemaVersion,
        maxSupportedVersion: _db.schemaVersion,
      );
    }

    final exportedAtRaw = root['exportedAt'];
    if (exportedAtRaw is! String) {
      throw const PatdataCorruptedException(
        'Missing or invalid exportedAt timestamp in .patdata payload.',
      );
    }
    final DateTime exportedAt;
    try {
      exportedAt = DateTime.parse(exportedAtRaw).toUtc();
    } on FormatException catch (error) {
      throw PatdataCorruptedException.withCause(
        'Invalid exportedAt timestamp in .patdata payload.',
        cause: error,
      );
    }

    final rawTables = root['tables'];
    if (rawTables is! Map<String, dynamic>) {
      throw const PatdataCorruptedException(
        'Missing or invalid tables object in .patdata payload.',
      );
    }

    final importedCounts = <String, int>{};
    final updatedCounts = <String, int>{};
    final skippedCounts = <String, int>{};
    final conflicts = <PatdataConflict>[];

    await _db.transaction(() async {
      await _mergeCollections(
        rawRows: _asJsonList(rawTables, entityCollections),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeFavorites(
        rawRows: _asJsonList(rawTables, entityFavorites),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeNotes(
        rawRows: _asJsonList(rawTables, entityNotes),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeSearchHistory(
        rawRows: _asJsonList(rawTables, entitySearchHistory),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeSavedSearches(
        rawRows: _asJsonList(rawTables, entitySavedSearches),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeSettings(
        rawRows: _asJsonList(rawTables, entitySettings),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeTranslationCache(
        rawRows: _asJsonList(rawTables, entityTranslationCache),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergeUserProfiles(
        rawRows: _asJsonList(rawTables, entityUserProfiles),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
      await _mergePatentCache(
        rawRows: _asJsonList(rawTables, entityPatentCache),
        strategy: strategy,
        importedCounts: importedCounts,
        updatedCounts: updatedCounts,
        skippedCounts: skippedCounts,
        conflicts: conflicts,
      );
    });

    return PatdataImportSummary(
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      formatVersion: formatVersion,
    );
  }

  List<dynamic>? _asJsonList(Map<String, dynamic> tables, String key) {
    if (!tables.containsKey(key) || tables[key] == null) {
      return null;
    }
    final value = tables[key];
    if (value is! List<dynamic>) {
      throw PatdataCorruptedException('Table "$key" must be a JSON list.');
    }
    return value;
  }

  Future<void> _mergeTable<T, L>({
    required String entityType,
    required List<dynamic>? rawRows,
    required T Function(Map<String, dynamic> json) fromJson,
    required Future<L?> Function(T incoming) findLocal,
    required String Function(T incoming) incomingId,
    required DateTime Function(T incoming) incomingUpdatedAt,
    required DateTime Function(L local) localUpdatedAt,
    required bool Function(L local, T incoming) isEqual,
    required Future<void> Function(T incoming) insertRow,
    required Future<void> Function(L local, T incoming) updateRow,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
    bool Function(T incoming)? shouldIgnore,
  }) async {
    if (rawRows == null) return;

    importedCounts.putIfAbsent(entityType, () => 0);
    updatedCounts.putIfAbsent(entityType, () => 0);
    skippedCounts.putIfAbsent(entityType, () => 0);

    for (final raw in rawRows) {
      if (raw is! Map<String, dynamic>) {
        throw PatdataCorruptedException(
          'Malformed record entry in table "$entityType".',
        );
      }
      final T incoming;
      try {
        incoming = fromJson(raw);
      } on Object catch (error) {
        throw PatdataCorruptedException.withCause(
          'Invalid fields in table "$entityType".',
          cause: error,
        );
      }

      if (shouldIgnore != null && shouldIgnore(incoming)) {
        skippedCounts[entityType] = (skippedCounts[entityType] ?? 0) + 1;
        continue;
      }

      final local = await findLocal(incoming);
      if (local == null) {
        await insertRow(incoming);
        importedCounts[entityType] = (importedCounts[entityType] ?? 0) + 1;
        continue;
      }

      if (isEqual(local, incoming)) {
        skippedCounts[entityType] = (skippedCounts[entityType] ?? 0) + 1;
        continue;
      }

      final localTs = localUpdatedAt(local).toUtc();
      final incomingTs = incomingUpdatedAt(incoming).toUtc();
      final applyIncoming = _shouldApplyIncoming(
        localUpdatedAt: localTs,
        incomingUpdatedAt: incomingTs,
        strategy: strategy,
      );

      if (applyIncoming) {
        await updateRow(local, incoming);
        updatedCounts[entityType] = (updatedCounts[entityType] ?? 0) + 1;
        conflicts.add(
          PatdataConflict(
            entityType: entityType,
            recordId: incomingId(incoming),
            localUpdatedAt: localTs,
            incomingUpdatedAt: incomingTs,
            resolution: PatdataConflictResolution.incoming,
          ),
        );
      } else {
        skippedCounts[entityType] = (skippedCounts[entityType] ?? 0) + 1;
        conflicts.add(
          PatdataConflict(
            entityType: entityType,
            recordId: incomingId(incoming),
            localUpdatedAt: localTs,
            incomingUpdatedAt: incomingTs,
            resolution: PatdataConflictResolution.local,
          ),
        );
      }
    }
  }

  static bool _shouldApplyIncoming({
    required DateTime localUpdatedAt,
    required DateTime incomingUpdatedAt,
    required ConflictResolutionStrategy strategy,
  }) {
    switch (strategy) {
      case ConflictResolutionStrategy.preferIncoming:
        return true;
      case ConflictResolutionStrategy.preferLocal:
        return false;
      case ConflictResolutionStrategy.lastWriteWins:
        return incomingUpdatedAt.toUtc().isAfter(localUpdatedAt.toUtc());
    }
  }

  Future<void> _mergeCollections({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<PatentCollection, PatentCollection>(
      entityType: entityCollections,
      rawRows: rawRows,
      fromJson: PatentCollection.fromJson,
      findLocal: (incoming) async {
        final row = await (_db.select(_db.collectionEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        return row == null ? null : _mapCollection(row);
      },
      incomingId: (c) => c.id,
      incomingUpdatedAt: (c) => c.updatedAt,
      localUpdatedAt: (c) => c.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (c) => _db.into(_db.collectionEntries).insert(
            CollectionEntriesCompanion.insert(
              id: c.id,
              name: c.name,
              description: Value<String?>(c.description),
              colorHex: Value<String?>(c.colorHex),
              createdAt: c.createdAt.toUtc(),
              updatedAt: c.updatedAt.toUtc(),
              deleted: Value<bool>(c.deleted),
              deviceId: Value<String>(c.deviceId),
              schemaVersion: Value<int>(c.schemaVersion),
            ),
          ),
      updateRow: (_, c) => (_db.update(_db.collectionEntries)
            ..where((t) => t.id.equals(c.id)))
          .write(
        CollectionEntriesCompanion(
          name: Value<String>(c.name),
          description: Value<String?>(c.description),
          colorHex: Value<String?>(c.colorHex),
          createdAt: Value<DateTime>(c.createdAt.toUtc()),
          updatedAt: Value<DateTime>(c.updatedAt.toUtc()),
          deleted: Value<bool>(c.deleted),
          deviceId: Value<String>(c.deviceId),
          schemaVersion: Value<int>(c.schemaVersion),
        ),
      ),
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeFavorites({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<FavoriteItem, FavoriteItem>(
      entityType: entityFavorites,
      rawRows: rawRows,
      fromJson: FavoriteItem.fromJson,
      findLocal: (incoming) async {
        final byId = await (_db.select(_db.favoriteEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        if (byId != null) return _mapFavorite(byId);
        final byPatentId = await (_db.select(_db.favoriteEntries)
              ..where((t) => t.patentId.equals(incoming.patentId)))
            .getSingleOrNull();
        return byPatentId == null ? null : _mapFavorite(byPatentId);
      },
      incomingId: (f) => f.id,
      incomingUpdatedAt: (f) => f.updatedAt,
      localUpdatedAt: (f) => f.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (f) => _db.into(_db.favoriteEntries).insert(
            FavoriteEntriesCompanion.insert(
              id: f.id,
              patentId: f.patentId,
              patentNumber: f.patentNumber,
              title: f.title,
              collectionId: Value<String?>(f.collectionId),
              createdAt: f.createdAt.toUtc(),
              updatedAt: f.updatedAt.toUtc(),
              deleted: Value<bool>(f.deleted),
              deviceId: Value<String>(f.deviceId),
              schemaVersion: Value<int>(f.schemaVersion),
            ),
          ),
      updateRow: (local, f) async {
        if (local.id != f.id) {
          await (_db.delete(_db.favoriteEntries)
                ..where((t) => t.id.equals(local.id)))
              .go();
          await _db.into(_db.favoriteEntries).insert(
                FavoriteEntriesCompanion.insert(
                  id: f.id,
                  patentId: f.patentId,
                  patentNumber: f.patentNumber,
                  title: f.title,
                  collectionId: Value<String?>(f.collectionId),
                  createdAt: f.createdAt.toUtc(),
                  updatedAt: f.updatedAt.toUtc(),
                  deleted: Value<bool>(f.deleted),
                  deviceId: Value<String>(f.deviceId),
                  schemaVersion: Value<int>(f.schemaVersion),
                ),
              );
          return;
        }
        await (_db.delete(_db.favoriteEntries)
              ..where(
                (t) => t.patentId.equals(f.patentId) & t.id.equals(f.id).not(),
              ))
            .go();
        await (_db.update(_db.favoriteEntries)..where((t) => t.id.equals(f.id)))
            .write(
          FavoriteEntriesCompanion(
            patentId: Value<String>(f.patentId),
            patentNumber: Value<String>(f.patentNumber),
            title: Value<String>(f.title),
            collectionId: Value<String?>(f.collectionId),
            createdAt: Value<DateTime>(f.createdAt.toUtc()),
            updatedAt: Value<DateTime>(f.updatedAt.toUtc()),
            deleted: Value<bool>(f.deleted),
            deviceId: Value<String>(f.deviceId),
            schemaVersion: Value<int>(f.schemaVersion),
          ),
        );
      },
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeNotes({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<PatentNote, PatentNote>(
      entityType: entityNotes,
      rawRows: rawRows,
      fromJson: PatentNote.fromJson,
      findLocal: (incoming) async {
        final row = await (_db.select(_db.noteEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        return row == null ? null : _mapNote(row);
      },
      incomingId: (n) => n.id,
      incomingUpdatedAt: (n) => n.updatedAt,
      localUpdatedAt: (n) => n.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (n) => _db.into(_db.noteEntries).insert(
            NoteEntriesCompanion.insert(
              id: n.id,
              patentId: n.patentId,
              content: n.content,
              createdAt: n.createdAt.toUtc(),
              updatedAt: n.updatedAt.toUtc(),
              deleted: Value<bool>(n.deleted),
              deviceId: Value<String>(n.deviceId),
              schemaVersion: Value<int>(n.schemaVersion),
            ),
          ),
      updateRow: (_, n) =>
          (_db.update(_db.noteEntries)..where((t) => t.id.equals(n.id))).write(
        NoteEntriesCompanion(
          patentId: Value<String>(n.patentId),
          content: Value<String>(n.content),
          createdAt: Value<DateTime>(n.createdAt.toUtc()),
          updatedAt: Value<DateTime>(n.updatedAt.toUtc()),
          deleted: Value<bool>(n.deleted),
          deviceId: Value<String>(n.deviceId),
          schemaVersion: Value<int>(n.schemaVersion),
        ),
      ),
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeSearchHistory({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<SearchHistoryItem, SearchHistoryItem>(
      entityType: entitySearchHistory,
      rawRows: rawRows,
      fromJson: SearchHistoryItem.fromJson,
      findLocal: (incoming) async {
        final row = await (_db.select(_db.searchHistoryEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        return row == null ? null : _mapHistory(row);
      },
      incomingId: (h) => h.id,
      incomingUpdatedAt: (h) => h.updatedAt,
      localUpdatedAt: (h) => h.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (h) => _db.into(_db.searchHistoryEntries).insert(
            SearchHistoryEntriesCompanion.insert(
              id: h.id,
              query: h.query,
              mode: h.mode,
              filtersJson: Value<String?>(h.filtersJson),
              resultCount: Value<int>(h.resultCount),
              pinned: Value<bool>(h.pinned),
              createdAt: h.createdAt.toUtc(),
              updatedAt: h.updatedAt.toUtc(),
              deleted: Value<bool>(h.deleted),
              deviceId: Value<String>(h.deviceId),
              schemaVersion: Value<int>(h.schemaVersion),
            ),
          ),
      updateRow: (_, h) => (_db.update(_db.searchHistoryEntries)
            ..where((t) => t.id.equals(h.id)))
          .write(
        SearchHistoryEntriesCompanion(
          query: Value<String>(h.query),
          mode: Value<String>(h.mode),
          filtersJson: Value<String?>(h.filtersJson),
          resultCount: Value<int>(h.resultCount),
          pinned: Value<bool>(h.pinned),
          createdAt: Value<DateTime>(h.createdAt.toUtc()),
          updatedAt: Value<DateTime>(h.updatedAt.toUtc()),
          deleted: Value<bool>(h.deleted),
          deviceId: Value<String>(h.deviceId),
          schemaVersion: Value<int>(h.schemaVersion),
        ),
      ),
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeSavedSearches({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<SavedSearch, SavedSearch>(
      entityType: entitySavedSearches,
      rawRows: rawRows,
      fromJson: SavedSearch.fromJson,
      findLocal: (incoming) async {
        final row = await (_db.select(_db.savedSearchEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        return row == null ? null : _mapSavedSearch(row);
      },
      incomingId: (s) => s.id,
      incomingUpdatedAt: (s) => s.updatedAt,
      localUpdatedAt: (s) => s.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (s) => _db.into(_db.savedSearchEntries).insert(
            SavedSearchEntriesCompanion.insert(
              id: s.id,
              name: s.name,
              query: s.query,
              mode: s.mode,
              filtersJson: Value<String?>(s.filtersJson),
              lastRunAt: Value<DateTime?>(s.lastRunAt?.toUtc()),
              createdAt: s.createdAt.toUtc(),
              updatedAt: s.updatedAt.toUtc(),
              deleted: Value<bool>(s.deleted),
              deviceId: Value<String>(s.deviceId),
              schemaVersion: Value<int>(s.schemaVersion),
            ),
          ),
      updateRow: (_, s) => (_db.update(_db.savedSearchEntries)
            ..where((t) => t.id.equals(s.id)))
          .write(
        SavedSearchEntriesCompanion(
          name: Value<String>(s.name),
          query: Value<String>(s.query),
          mode: Value<String>(s.mode),
          filtersJson: Value<String?>(s.filtersJson),
          lastRunAt: Value<DateTime?>(s.lastRunAt?.toUtc()),
          createdAt: Value<DateTime>(s.createdAt.toUtc()),
          updatedAt: Value<DateTime>(s.updatedAt.toUtc()),
          deleted: Value<bool>(s.deleted),
          deviceId: Value<String>(s.deviceId),
          schemaVersion: Value<int>(s.schemaVersion),
        ),
      ),
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeSettings({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<_SettingRecord, _SettingRecord>(
      entityType: entitySettings,
      rawRows: rawRows,
      fromJson: _SettingRecord.fromJson,
      shouldIgnore: (s) => isSensitiveSettingKey(s.key),
      findLocal: (incoming) async {
        final byId = await (_db.select(_db.settingsEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        if (byId != null) return _SettingRecord.fromRow(byId);
        final byKey = await (_db.select(_db.settingsEntries)
              ..where((t) => t.key.equals(incoming.key)))
            .getSingleOrNull();
        return byKey == null ? null : _SettingRecord.fromRow(byKey);
      },
      incomingId: (s) => s.id,
      incomingUpdatedAt: (s) => s.updatedAt,
      localUpdatedAt: (s) => s.updatedAt,
      isEqual: (a, b) => a.matches(b),
      insertRow: (s) => _db.into(_db.settingsEntries).insert(
            SettingsEntriesCompanion.insert(
              id: s.id,
              key: s.key,
              value: s.value,
              updatedAt: s.updatedAt.toUtc(),
              deleted: Value<bool>(s.deleted),
              deviceId: Value<String>(s.deviceId),
              schemaVersion: Value<int>(s.schemaVersion),
            ),
          ),
      updateRow: (local, s) async {
        if (local.id != s.id) {
          await (_db.delete(_db.settingsEntries)
                ..where((t) => t.id.equals(local.id)))
              .go();
          await _db.into(_db.settingsEntries).insert(
                SettingsEntriesCompanion.insert(
                  id: s.id,
                  key: s.key,
                  value: s.value,
                  updatedAt: s.updatedAt.toUtc(),
                  deleted: Value<bool>(s.deleted),
                  deviceId: Value<String>(s.deviceId),
                  schemaVersion: Value<int>(s.schemaVersion),
                ),
              );
          return;
        }
        await (_db.delete(_db.settingsEntries)
              ..where((t) => t.key.equals(s.key) & t.id.equals(s.id).not()))
            .go();
        await (_db.update(_db.settingsEntries)..where((t) => t.id.equals(s.id)))
            .write(
          SettingsEntriesCompanion(
            key: Value<String>(s.key),
            value: Value<String>(s.value),
            updatedAt: Value<DateTime>(s.updatedAt.toUtc()),
            deleted: Value<bool>(s.deleted),
            deviceId: Value<String>(s.deviceId),
            schemaVersion: Value<int>(s.schemaVersion),
          ),
        );
      },
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeTranslationCache({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<TranslationCacheEntry, TranslationCacheEntry>(
      entityType: entityTranslationCache,
      rawRows: rawRows,
      fromJson: TranslationCacheEntry.fromJson,
      findLocal: (incoming) async {
        final byId = await (_db.select(_db.translationCacheEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        if (byId != null) return _mapTranslationCache(byId);
        final byKey = await (_db.select(_db.translationCacheEntries)
              ..where(
                (t) =>
                    t.sourceHash.equals(incoming.sourceHash) &
                    t.sourceLang.equals(incoming.sourceLang) &
                    t.targetLang.equals(incoming.targetLang) &
                    t.engine.equals(incoming.engine),
              ))
            .getSingleOrNull();
        return byKey == null ? null : _mapTranslationCache(byKey);
      },
      incomingId: (e) => e.id,
      incomingUpdatedAt: (e) => e.updatedAt,
      localUpdatedAt: (e) => e.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (e) => _db.into(_db.translationCacheEntries).insert(
            TranslationCacheEntriesCompanion.insert(
              id: e.id,
              sourceHash: e.sourceHash,
              sourceLang: e.sourceLang,
              targetLang: e.targetLang,
              sourceText: e.sourceText,
              translatedText: e.translatedText,
              engine: e.engine,
              createdAt: e.createdAt.toUtc(),
              updatedAt: e.updatedAt.toUtc(),
              deleted: Value<bool>(e.deleted),
              deviceId: Value<String>(e.deviceId),
              schemaVersion: Value<int>(e.schemaVersion),
            ),
          ),
      updateRow: (local, e) async {
        if (local.id != e.id) {
          await (_db.delete(_db.translationCacheEntries)
                ..where((t) => t.id.equals(local.id)))
              .go();
          await _db.into(_db.translationCacheEntries).insert(
                TranslationCacheEntriesCompanion.insert(
                  id: e.id,
                  sourceHash: e.sourceHash,
                  sourceLang: e.sourceLang,
                  targetLang: e.targetLang,
                  sourceText: e.sourceText,
                  translatedText: e.translatedText,
                  engine: e.engine,
                  createdAt: e.createdAt.toUtc(),
                  updatedAt: e.updatedAt.toUtc(),
                  deleted: Value<bool>(e.deleted),
                  deviceId: Value<String>(e.deviceId),
                  schemaVersion: Value<int>(e.schemaVersion),
                ),
              );
          return;
        }
        await (_db.delete(_db.translationCacheEntries)
              ..where(
                (t) =>
                    t.sourceHash.equals(e.sourceHash) &
                    t.sourceLang.equals(e.sourceLang) &
                    t.targetLang.equals(e.targetLang) &
                    t.engine.equals(e.engine) &
                    t.id.equals(e.id).not(),
              ))
            .go();
        await (_db.update(_db.translationCacheEntries)
              ..where((t) => t.id.equals(e.id)))
            .write(
          TranslationCacheEntriesCompanion(
            sourceHash: Value<String>(e.sourceHash),
            sourceLang: Value<String>(e.sourceLang),
            targetLang: Value<String>(e.targetLang),
            sourceText: Value<String>(e.sourceText),
            translatedText: Value<String>(e.translatedText),
            engine: Value<String>(e.engine),
            createdAt: Value<DateTime>(e.createdAt.toUtc()),
            updatedAt: Value<DateTime>(e.updatedAt.toUtc()),
            deleted: Value<bool>(e.deleted),
            deviceId: Value<String>(e.deviceId),
            schemaVersion: Value<int>(e.schemaVersion),
          ),
        );
      },
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergeUserProfiles({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<UserProfile, UserProfile>(
      entityType: entityUserProfiles,
      rawRows: rawRows,
      fromJson: UserProfile.fromJson,
      findLocal: (incoming) async {
        final row = await (_db.select(_db.userProfiles)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        return row == null ? null : _mapUserProfile(row);
      },
      incomingId: (p) => p.id,
      incomingUpdatedAt: (p) => p.updatedAt,
      localUpdatedAt: (p) => p.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (p) => _db.into(_db.userProfiles).insert(
            UserProfilesCompanion.insert(
              id: p.id,
              displayName: p.displayName,
              isGuest: Value<bool>(p.isGuest),
              email: Value<String?>(p.email),
              createdAt: p.createdAt.toUtc(),
              updatedAt: p.updatedAt.toUtc(),
              deleted: Value<bool>(p.deleted),
              deviceId: Value<String>(p.deviceId),
              schemaVersion: Value<int>(p.schemaVersion),
            ),
          ),
      updateRow: (_, p) => (_db.update(_db.userProfiles)
            ..where((t) => t.id.equals(p.id)))
          .write(
        UserProfilesCompanion(
          displayName: Value<String>(p.displayName),
          isGuest: Value<bool>(p.isGuest),
          email: Value<String?>(p.email),
          createdAt: Value<DateTime>(p.createdAt.toUtc()),
          updatedAt: Value<DateTime>(p.updatedAt.toUtc()),
          deleted: Value<bool>(p.deleted),
          deviceId: Value<String>(p.deviceId),
          schemaVersion: Value<int>(p.schemaVersion),
        ),
      ),
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  Future<void> _mergePatentCache({
    required List<dynamic>? rawRows,
    required ConflictResolutionStrategy strategy,
    required Map<String, int> importedCounts,
    required Map<String, int> updatedCounts,
    required Map<String, int> skippedCounts,
    required List<PatdataConflict> conflicts,
  }) {
    return _mergeTable<PatentCacheEntry, PatentCacheEntry>(
      entityType: entityPatentCache,
      rawRows: rawRows,
      fromJson: PatentCacheEntry.fromJson,
      findLocal: (incoming) async {
        final byId = await (_db.select(_db.patentCacheEntries)
              ..where((t) => t.id.equals(incoming.id)))
            .getSingleOrNull();
        if (byId != null) return _mapPatentCache(byId);
        final byKey = await (_db.select(_db.patentCacheEntries)
              ..where((t) => t.patentKey.equals(incoming.patentKey)))
            .getSingleOrNull();
        return byKey == null ? null : _mapPatentCache(byKey);
      },
      incomingId: (c) => c.id,
      incomingUpdatedAt: (c) => c.updatedAt,
      localUpdatedAt: (c) => c.updatedAt,
      isEqual: (a, b) => a == b,
      insertRow: (c) => _db.into(_db.patentCacheEntries).insert(
            PatentCacheEntriesCompanion.insert(
              id: c.id,
              patentKey: c.patentKey,
              patentJson: c.patentJson,
              expiresAt: Value<DateTime?>(c.expiresAt?.toUtc()),
              createdAt: c.createdAt.toUtc(),
              updatedAt: c.updatedAt.toUtc(),
              deleted: Value<bool>(c.deleted),
              deviceId: Value<String>(c.deviceId),
              schemaVersion: Value<int>(c.schemaVersion),
            ),
          ),
      updateRow: (local, c) async {
        if (local.id != c.id) {
          await (_db.delete(_db.patentCacheEntries)
                ..where((t) => t.id.equals(local.id)))
              .go();
          await _db.into(_db.patentCacheEntries).insert(
                PatentCacheEntriesCompanion.insert(
                  id: c.id,
                  patentKey: c.patentKey,
                  patentJson: c.patentJson,
                  expiresAt: Value<DateTime?>(c.expiresAt?.toUtc()),
                  createdAt: c.createdAt.toUtc(),
                  updatedAt: c.updatedAt.toUtc(),
                  deleted: Value<bool>(c.deleted),
                  deviceId: Value<String>(c.deviceId),
                  schemaVersion: Value<int>(c.schemaVersion),
                ),
              );
          return;
        }
        await (_db.delete(_db.patentCacheEntries)
              ..where(
                (t) => t.patentKey.equals(c.patentKey) & t.id.equals(c.id).not(),
              ))
            .go();
        await (_db.update(_db.patentCacheEntries)
              ..where((t) => t.id.equals(c.id)))
            .write(
          PatentCacheEntriesCompanion(
            patentKey: Value<String>(c.patentKey),
            patentJson: Value<String>(c.patentJson),
            expiresAt: Value<DateTime?>(c.expiresAt?.toUtc()),
            createdAt: Value<DateTime>(c.createdAt.toUtc()),
            updatedAt: Value<DateTime>(c.updatedAt.toUtc()),
            deleted: Value<bool>(c.deleted),
            deviceId: Value<String>(c.deviceId),
            schemaVersion: Value<int>(c.schemaVersion),
          ),
        );
      },
      strategy: strategy,
      importedCounts: importedCounts,
      updatedCounts: updatedCounts,
      skippedCounts: skippedCounts,
      conflicts: conflicts,
    );
  }

  PatentCollection _mapCollection(CollectionRow row) {
    return PatentCollection(
      id: row.id,
      name: row.name,
      description: row.description,
      colorHex: row.colorHex,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  FavoriteItem _mapFavorite(FavoriteRow row) {
    return FavoriteItem(
      id: row.id,
      patentId: row.patentId,
      patentNumber: row.patentNumber,
      title: row.title,
      collectionId: row.collectionId,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  PatentNote _mapNote(NoteRow row) {
    return PatentNote(
      id: row.id,
      patentId: row.patentId,
      content: row.content,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  SearchHistoryItem _mapHistory(SearchHistoryRow row) {
    return SearchHistoryItem(
      id: row.id,
      query: row.query,
      mode: row.mode,
      filtersJson: row.filtersJson,
      resultCount: row.resultCount,
      pinned: row.pinned,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  SavedSearch _mapSavedSearch(SavedSearchRow row) {
    return SavedSearch(
      id: row.id,
      name: row.name,
      query: row.query,
      mode: row.mode,
      filtersJson: row.filtersJson,
      lastRunAt: row.lastRunAt?.toUtc(),
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  TranslationCacheEntry _mapTranslationCache(TranslationCacheRow row) {
    return TranslationCacheEntry(
      id: row.id,
      sourceHash: row.sourceHash,
      sourceLang: row.sourceLang,
      targetLang: row.targetLang,
      sourceText: row.sourceText,
      translatedText: row.translatedText,
      engine: row.engine,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  UserProfile _mapUserProfile(UserProfileRow row) {
    return UserProfile(
      id: row.id,
      displayName: row.displayName,
      isGuest: row.isGuest,
      email: row.email,
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }

  PatentCacheEntry _mapPatentCache(PatentCacheRow row) {
    return PatentCacheEntry(
      id: row.id,
      patentKey: row.patentKey,
      patentJson: row.patentJson,
      expiresAt: row.expiresAt?.toUtc(),
      createdAt: row.createdAt.toUtc(),
      updatedAt: row.updatedAt.toUtc(),
      deleted: row.deleted,
      deviceId: row.deviceId,
      schemaVersion: row.schemaVersion,
    );
  }
}
