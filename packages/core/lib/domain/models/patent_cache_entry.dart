import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Locally cached serialized patent document with optional expiration.
@immutable
class PatentCacheEntry implements SyncRecord {
  const PatentCacheEntry({
    required this.id,
    required this.patentKey,
    required this.patentJson,
    this.expiresAt,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory PatentCacheEntry.fromJson(Map<String, dynamic> json) {
    final rawExpiresAt = json['expiresAt'] as String?;
    return PatentCacheEntry(
      id: json['id'] as String,
      patentKey: json['patentKey'] as String,
      patentJson: json['patentJson'] as String,
      expiresAt:
          rawExpiresAt == null ? null : DateTime.parse(rawExpiresAt).toUtc(),
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String patentKey;
  final String patentJson;
  final DateTime? expiresAt;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  bool isExpiredAt(DateTime instant) {
    final expiry = expiresAt;
    if (expiry == null) return false;
    return !instant.toUtc().isBefore(expiry.toUtc());
  }

  PatentCacheEntry copyWith({
    String? id,
    String? patentKey,
    String? patentJson,
    DateTime? expiresAt,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return PatentCacheEntry(
      id: id ?? this.id,
      patentKey: patentKey ?? this.patentKey,
      patentJson: patentJson ?? this.patentJson,
      expiresAt: expiresAt ?? this.expiresAt,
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
      'patentKey': patentKey,
      'patentJson': patentJson,
      'expiresAt': expiresAt?.toUtc().toIso8601String(),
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
    return other is PatentCacheEntry &&
        other.id == id &&
        other.patentKey == patentKey &&
        other.patentJson == patentJson &&
        other.expiresAt?.toUtc() == expiresAt?.toUtc() &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        patentKey,
        patentJson,
        expiresAt?.toUtc(),
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'PatentCacheEntry(id: $id, patentKey: $patentKey, '
        'expiresAt: ${expiresAt?.toUtc().toIso8601String()}, deleted: $deleted)';
  }
}
