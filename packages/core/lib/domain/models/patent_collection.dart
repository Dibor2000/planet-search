import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// User-defined folder/collection for grouping favorite patents.
@immutable
class PatentCollection implements SyncRecord {
  const PatentCollection({
    required this.id,
    required this.name,
    this.description,
    this.colorHex,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory PatentCollection.fromJson(Map<String, dynamic> json) {
    return PatentCollection(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      colorHex: json['colorHex'] as String?,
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
  final String? description;
  final String? colorHex;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  PatentCollection copyWith({
    String? id,
    String? name,
    String? description,
    String? colorHex,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return PatentCollection(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      colorHex: colorHex ?? this.colorHex,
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
      'description': description,
      'colorHex': colorHex,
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
    return other is PatentCollection &&
        other.id == id &&
        other.name == name &&
        other.description == description &&
        other.colorHex == colorHex &&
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
        description,
        colorHex,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'PatentCollection(id: $id, name: $name, colorHex: $colorHex, '
        'deleted: $deleted)';
  }
}
