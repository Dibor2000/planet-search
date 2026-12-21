import '../../domain/interfaces/settings_repository.dart';
import '../db/app_database.dart';

/// Drift-backed implementation of [SettingsRepository].
class DriftSettingsRepository implements SettingsRepository {
  const DriftSettingsRepository(this._db);

  final AppDatabase _db;

  @override
  Future<String?> getSetting(String key) => _db.getSetting(key);

  @override
  Future<void> setSetting(
    String key,
    String value, {
    String deviceId = 'local',
  }) {
    return _db.setSetting(key, value, deviceId: deviceId);
  }

  @override
  Stream<String?> watchSetting(String key) => _db.watchSetting(key);

  @override
  Future<void> removeSetting(
    String key, {
    String deviceId = 'local',
  }) {
    return _db.removeSetting(key, deviceId: deviceId);
  }

  @override
  Future<Map<String, String>> getAllSettings() => _db.getAllSettings();
}
