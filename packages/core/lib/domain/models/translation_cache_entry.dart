import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Cached translation output keyed by source text hash, languages, and engine.
@immutable
class TranslationCacheEntry implements SyncRecord {
  const TranslationCacheEntry({
    required this.id,
    required this.sourceHash,
    required this.sourceLang,
    required this.targetLang,
    required this.sourceText,
    required this.translatedText,
    required this.engine,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory TranslationCacheEntry.fromJson(Map<String, dynamic> json) {
    return TranslationCacheEntry(
      id: json['id'] as String,
      sourceHash: json['sourceHash'] as String,
      sourceLang: json['sourceLang'] as String,
      targetLang: json['targetLang'] as String,
      sourceText: json['sourceText'] as String,
      translatedText: json['translatedText'] as String,
      engine: json['engine'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String sourceHash;
  final String sourceLang;
  final String targetLang;
  final String sourceText;
  final String translatedText;
  final String engine;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  TranslationCacheEntry copyWith({
    String? id,
    String? sourceHash,
    String? sourceLang,
    String? targetLang,
    String? sourceText,
    String? translatedText,
    String? engine,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return TranslationCacheEntry(
      id: id ?? this.id,
      sourceHash: sourceHash ?? this.sourceHash,
      sourceLang: sourceLang ?? this.sourceLang,
      targetLang: targetLang ?? this.targetLang,
      sourceText: sourceText ?? this.sourceText,
      translatedText: translatedText ?? this.translatedText,
      engine: engine ?? this.engine,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
      deviceId: deviceId ?? this.deviceId,
      schemaVersion: schemaVersion ?? this.schemaVersion,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'sourceHash': sourceHash,
      'sourceLang': sourceLang,
      'targetLang': targetLang,
      'sourceText': sourceText,
      'translatedText': translatedText,
      'engine': engine,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'deleted': deleted,
      'deviceId': deviceId,
      'schemaVersion': schemaVersion,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TranslationCacheEntry &&
        other.id == id &&
        other.sourceHash == sourceHash &&
        other.sourceLang == sourceLang &&
        other.targetLang == targetLang &&
        other.sourceText == sourceText &&
        other.translatedText == translatedText &&
        other.engine == engine &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        sourceHash,
        sourceLang,
        targetLang,
        sourceText,
        translatedText,
        engine,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'TranslationCacheEntry(id: $id, sourceHash: $sourceHash, '
        '$sourceLang->$targetLang, engine: $engine, deleted: $deleted)';
  }
}
