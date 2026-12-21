import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Bookmarked patent entry optionally assigned to a [PatentCollection].
@immutable
class FavoriteItem implements SyncRecord {
  const FavoriteItem({
    required this.id,
    required this.patentId,
    required this.patentNumber,
    required this.title,
    this.collectionId,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory FavoriteItem.fromJson(Map<String, dynamic> json) {
    return FavoriteItem(
      id: json['id'] as String,
      patentId: json['patentId'] as String,
      patentNumber: json['patentNumber'] as String,
      title: json['title'] as String,
      collectionId: json['collectionId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String patentId;
  final String patentNumber;
  final String title;
  final String? collectionId;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  FavoriteItem copyWith({
    String? id,
    String? patentId,
    String? patentNumber,
    String? title,
    String? collectionId,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return FavoriteItem(
      id: id ?? this.id,
      patentId: patentId ?? this.patentId,
      patentNumber: patentNumber ?? this.patentNumber,
      title: title ?? this.title,
      collectionId: collectionId ?? this.collectionId,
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
      'patentId': patentId,
      'patentNumber': patentNumber,
      'title': title,
      'collectionId': collectionId,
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
    return other is FavoriteItem &&
        other.id == id &&
        other.patentId == patentId &&
        other.patentNumber == patentNumber &&
        other.title == title &&
        other.collectionId == collectionId &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        patentId,
        patentNumber,
        title,
        collectionId,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'FavoriteItem(id: $id, patentId: $patentId, '
        'patentNumber: $patentNumber, collectionId: $collectionId, '
        'deleted: $deleted)';
  }
}
