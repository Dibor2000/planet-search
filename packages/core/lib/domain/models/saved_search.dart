import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Named, reusable patent search query and filter preset.
@immutable
class SavedSearch implements SyncRecord {
  const SavedSearch({
    required this.id,
    required this.name,
    required this.query,
    required this.mode,
    this.filtersJson,
    this.lastRunAt,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory SavedSearch.fromJson(Map<String, dynamic> json) {
    final rawLastRun = json['lastRunAt'] as String?;
    return SavedSearch(
      id: json['id'] as String,
      name: json['name'] as String,
      query: json['query'] as String,
      mode: json['mode'] as String,
      filtersJson: json['filtersJson'] as String?,
      lastRunAt: rawLastRun == null ? null : DateTime.parse(rawLastRun).toUtc(),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String name;
  final String query;
  final String mode;
  final String? filtersJson;
  final DateTime? lastRunAt;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  SavedSearch copyWith({
    String? id,
    String? name,
    String? query,
    String? mode,
    String? filtersJson,
    DateTime? lastRunAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return SavedSearch(
      id: id ?? this.id,
      name: name ?? this.name,
      query: query ?? this.query,
      mode: mode ?? this.mode,
      filtersJson: filtersJson ?? this.filtersJson,
      lastRunAt: lastRunAt ?? this.lastRunAt,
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
      'name': name,
      'query': query,
      'mode': mode,
      'filtersJson': filtersJson,
      'lastRunAt': lastRunAt?.toUtc().toIso8601String(),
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
    return other is SavedSearch &&
        other.id == id &&
        other.name == name &&
        other.query == query &&
        other.mode == mode &&
        other.filtersJson == filtersJson &&
        other.lastRunAt?.toUtc() == lastRunAt?.toUtc() &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        query,
        mode,
        filtersJson,
        lastRunAt?.toUtc(),
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'SavedSearch(id: $id, name: $name, query: $query, mode: $mode, '
        'deleted: $deleted)';
  }
}
