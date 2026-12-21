import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Local or remote authenticated user profile.
@immutable
class UserProfile implements SyncRecord {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.isGuest = true,
    this.email,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.deviceId = 'local',
    this.schemaVersion = 2,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      displayName: json['displayName'] as String,
      isGuest: json['isGuest'] as bool? ?? true,
      email: json['email'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
      deleted: json['deleted'] as bool? ?? false,
      deviceId: json['deviceId'] as String? ?? 'local',
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 2,
    );
  }

  @override
  final String id;

  final String displayName;
  final bool isGuest;
  final String? email;
  final DateTime createdAt;

  @override
  final DateTime updatedAt;

  @override
  final bool deleted;

  @override
  final String deviceId;

  @override
  final int schemaVersion;

  UserProfile copyWith({
    String? id,
    String? displayName,
    bool? isGuest,
    String? email,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? deleted,
    String? deviceId,
    int? schemaVersion,
  }) {
    return UserProfile(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      isGuest: isGuest ?? this.isGuest,
      email: email ?? this.email,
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
      'displayName': displayName,
      'isGuest': isGuest,
      'email': email,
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
    return other is UserProfile &&
        other.id == id &&
        other.displayName == displayName &&
        other.isGuest == isGuest &&
        other.email == email &&
        other.createdAt.toUtc() == createdAt.toUtc() &&
        other.updatedAt.toUtc() == updatedAt.toUtc() &&
        other.deleted == deleted &&
        other.deviceId == deviceId &&
        other.schemaVersion == schemaVersion;
  }

  @override
  int get hashCode => Object.hash(
        id,
        displayName,
        isGuest,
        email,
        createdAt.toUtc(),
        updatedAt.toUtc(),
        deleted,
        deviceId,
        schemaVersion,
      );

  @override
  String toString() {
    return 'UserProfile(id: $id, displayName: $displayName, isGuest: $isGuest, '
        'email: $email, deleted: $deleted)';
  }
}
