import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Recorded patent search execution in local history.
@immutable
class SearchHistoryItem implements SyncRecord {
  const SearchHistoryItem({
    required this.id,
    required this.query,
    required this.mode,
    this.filtersJson,
    this.resultCount = 0,
    this.pinned = false,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory SearchHistoryItem.fromJson(Map<String, dynamic> json) {
    return SearchHistoryItem(
      id: json['id'] as String,
      query: json['query'] as String,
      mode: json['mode'] as String,
      filtersJson: json['filtersJson'] as String?,
      resultCount: (json['resultCount'] as num?)?.toInt() ?? 0,
      pinned: json['pinned'] as bool? ?? false,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String query;
  final String mode;
  final String? filtersJson;
  final int resultCount;
  final bool pinned;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  SearchHistoryItem copyWith({
    String? id,
    String? query,
    String? mode,
    String? filtersJson,
    int? resultCount,
    bool? pinned,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return SearchHistoryItem(
      id: id ?? this.id,
      query: query ?? this.query,
      mode: mode ?? this.mode,
      filtersJson: filtersJson ?? this.filtersJson,
      resultCount: resultCount ?? this.resultCount,
      pinned: pinned ?? this.pinned,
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
      'query': query,
      'mode': mode,
      'filtersJson': filtersJson,
      'resultCount': resultCount,
      'pinned': pinned,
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
    return other is SearchHistoryItem &&
        other.id == id &&
        other.query == query &&
        other.mode == mode &&
        other.filtersJson == filtersJson &&
        other.resultCount == resultCount &&
        other.pinned == pinned &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        query,
        mode,
        filtersJson,
        resultCount,
        pinned,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'SearchHistoryItem(id: $id, query: $query, mode: $mode, '
        'resultCount: $resultCount, pinned: $pinned, deleted: $deleted)';
  }
}
