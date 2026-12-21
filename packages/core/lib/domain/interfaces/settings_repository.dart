/// Persistence contract for application settings backed by local storage.
abstract interface class SettingsRepository {
  Future<String?> getSetting(String key);

  Future<void> setSetting(
    String key,
    String value, {
    String deviceId = 'local',
  });

  Stream<String?> watchSetting(String key);

  Future<void> removeSetting(
    String key, {
    String deviceId = 'local',
  });

  Future<Map<String, String>> getAllSettings();
}
