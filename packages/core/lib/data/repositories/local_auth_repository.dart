import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../domain/interfaces/auth_repository.dart';
import '../../domain/models/user_profile.dart';
import '../db/app_database.dart';

/// Local-first Drift-backed implementation of [AuthRepository].
class LocalAuthRepository implements AuthRepository {
  const LocalAuthRepository(this._db);

  static const String firstRunCompletedKey = 'first_run_completed';
  static const Uuid _uuid = Uuid();

  final AppDatabase _db;

  @override
  Future<UserProfile?> getCurrentProfile() async {
    final row = await _activeProfileQuery().getSingleOrNull();
    return row == null ? null : _mapProfile(row);
  }

  @override
  Stream<UserProfile?> watchCurrentProfile() {
    return _activeProfileQuery().watchSingleOrNull().map(
          (row) => row == null ? null : _mapProfile(row),
        );
  }

  @override
  Future<UserProfile> continueAsGuest({
    String displayName = 'Guest',
    String deviceId = 'local',
  }) async {
    final trimmedName = displayName.trim();
    final resolvedName = trimmedName.isEmpty ? 'Guest' : trimmedName;
    final now = DateTime.now().toUtc();

    final existing = await _activeProfileQuery().getSingleOrNull();
    if (existing != null) {
      await (_db.update(_db.userProfiles)
            ..where((t) => t.id.equals(existing.id)))
          .write(
        UserProfilesCompanion(
          displayName: Value<String>(resolvedName),
          isGuest: const Value<bool>(true),
          updatedAt: Value<DateTime>(now),
          deviceId: Value<String>(deviceId),
        ),
      );
      final updated = await (_db.select(_db.userProfiles)
            ..where((t) => t.id.equals(existing.id)))
          .getSingle();
      return _mapProfile(updated);
    }

    final id = _uuid.v4();
    await _db.into(_db.userProfiles).insert(
          UserProfilesCompanion.insert(
            id: id,
            displayName: resolvedName,
            isGuest: const Value<bool>(true),
            createdAt: now,
            updatedAt: now,
            deleted: const Value<bool>(false),
            deviceId: Value<String>(deviceId),
            schemaVersion: const Value<int>(2),
          ),
        );

    final inserted = await (_db.select(_db.userProfiles)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapProfile(inserted);
  }

  @override
  Future<bool> isFirstRunCompleted() async {
    final value = await _db.getSetting(firstRunCompletedKey);
    return value == 'true';
  }

  @override
  Future<void> markFirstRunCompleted({String deviceId = 'local'}) {
    return _db.setSetting(firstRunCompletedKey, 'true', deviceId: deviceId);
  }

  @override
  Future<void> signOut({String deviceId = 'local'}) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.userProfiles)
          ..where((t) => t.deleted.equals(false)))
        .write(
      UserProfilesCompanion(
        deleted: const Value<bool>(true),
        updatedAt: Value<DateTime>(now),
        deviceId: Value<String>(deviceId),
      ),
    );
  }

  @override
  Future<UserProfile> signInWithProvider(AuthProviderType provider) {
    switch (provider) {
      case AuthProviderType.guest:
        return continueAsGuest();
      case AuthProviderType.yandex:
      case AuthProviderType.email:
        throw UnsupportedError('RemoteAuth is planned for v2');
    }
  }

  SimpleSelectStatement<$UserProfilesTable, UserProfileRow>
      _activeProfileQuery() {
    return _db.select(_db.userProfiles)
      ..where((t) => t.deleted.equals(false))
      ..orderBy(<OrderingTerm Function($UserProfilesTable)>[
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ])
      ..limit(1);
  }

  UserProfile _mapProfile(UserProfileRow row) {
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
}
