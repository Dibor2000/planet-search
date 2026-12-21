import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late DriftSettingsRepository repository;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repository = DriftSettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('DriftSettingsRepository', () {
    test('persists and retrieves settings', () async {
      expect(await repository.getSetting('theme_mode'), isNull);

      await repository.setSetting('theme_mode', 'dark');
      await repository.setSetting('locale', 'ru', deviceId: 'dev-1');

      expect(await repository.getSetting('theme_mode'), equals('dark'));
      expect(await repository.getSetting('locale'), equals('ru'));
      expect(
        await repository.getAllSettings(),
        equals(<String, String>{
          'theme_mode': 'dark',
          'locale': 'ru',
        }),
      );
    });

    test('overwrites existing setting while preserving row id', () async {
      await repository.setSetting('theme_mode', 'light', deviceId: 'dev-1');
      final firstRow = await db.select(db.settingsEntries).getSingle();

      await repository.setSetting('theme_mode', 'dark', deviceId: 'dev-2');
      final updatedRow = await db.select(db.settingsEntries).getSingle();

      expect(updatedRow.id, equals(firstRow.id));
      expect(updatedRow.value, equals('dark'));
      expect(updatedRow.deviceId, equals('dev-2'));
      expect(updatedRow.deleted, isFalse);
      expect(await repository.getSetting('theme_mode'), equals('dark'));
    });

    test('soft-deletes and revives setting cleanly', () async {
      await repository.setSetting('locale', 'en');
      await repository.removeSetting('locale', deviceId: 'dev-cleanup');

      expect(await repository.getSetting('locale'), isNull);
      expect(await repository.getAllSettings(), isEmpty);

      final tombstoneRow = await db.select(db.settingsEntries).getSingle();
      expect(tombstoneRow.deleted, isTrue);
      expect(tombstoneRow.deviceId, equals('dev-cleanup'));

      await repository.setSetting('locale', 'ru', deviceId: 'dev-revive');
      expect(await repository.getSetting('locale'), equals('ru'));

      final revivedRow = await db.select(db.settingsEntries).getSingle();
      expect(revivedRow.id, equals(tombstoneRow.id));
      expect(revivedRow.deleted, isFalse);
      expect(revivedRow.deviceId, equals('dev-revive'));
    });

    test('watchSetting emits live updates and filters deleted rows', () async {
      final emitted = <String?>[];
      final sub = repository.watchSetting('theme_mode').listen(emitted.add);

      await Future<void>.delayed(const Duration(milliseconds: 30));
      await repository.setSetting('theme_mode', 'system');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await repository.setSetting('theme_mode', 'dark');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await repository.removeSetting('theme_mode');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await repository.setSetting('theme_mode', 'light');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      await sub.cancel();

      expect(
        emitted,
        equals(<String?>[null, 'system', 'dark', null, 'light']),
      );
    });
  });
}
