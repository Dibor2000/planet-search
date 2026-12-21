import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

final RegExp _uuidV4Regex = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

void main() {
  late AppDatabase db;
  late LocalAuthRepository authRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    authRepo = LocalAuthRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('LocalAuthRepository', () {
    test('tracks first-run completion flag in settings', () async {
      expect(await authRepo.isFirstRunCompleted(), isFalse);

      await authRepo.markFirstRunCompleted(deviceId: 'dev-win');

      expect(await authRepo.isFirstRunCompleted(), isTrue);
      expect(
        await db.getSetting(LocalAuthRepository.firstRunCompletedKey),
        equals('true'),
      );
    });

    test('creates local guest profile with UUID and UTC timestamps', () async {
      expect(await authRepo.getCurrentProfile(), isNull);

      final emitted = <UserProfile?>[];
      final sub = authRepo.watchCurrentProfile().listen(emitted.add);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final profile = await authRepo.continueAsGuest(displayName: 'Researcher');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(_uuidV4Regex.hasMatch(profile.id), isTrue);
      expect(profile.displayName, equals('Researcher'));
      expect(profile.isGuest, isTrue);
      expect(profile.email, isNull);
      expect(profile.createdAt.isUtc, isTrue);
      expect(profile.updatedAt.isUtc, isTrue);
      expect(profile.deleted, isFalse);
      expect(profile.deviceId, equals('local'));
      expect(profile.schemaVersion, equals(2));

      final current = await authRepo.getCurrentProfile();
      expect(current?.id, equals(profile.id));

      await authRepo.signOut(deviceId: 'dev-logout');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await sub.cancel();

      expect(await authRepo.getCurrentProfile(), isNull);
      final tombstone = await (db.select(db.userProfiles)
            ..where((t) => t.id.equals(profile.id)))
          .getSingle();
      expect(tombstone.deleted, isTrue);
      expect(tombstone.deviceId, equals('dev-logout'));

      expect(emitted.first, isNull);
      expect(emitted.any((p) => p?.id == profile.id), isTrue);
      expect(emitted.last, isNull);
    });

    test('persists guest profile and first-run flag across DB reopen',
        () async {
      final previousWarn = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(() {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarn;
      });
      final tempDir =
          Directory.systemTemp.createTempSync('patent_search_core_auth_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final dbFile = File('${tempDir.path}${Platform.pathSeparator}auth.sqlite');

      final db1 = AppDatabase(NativeDatabase(dbFile));
      final repo1 = LocalAuthRepository(db1);
      final created = await repo1.continueAsGuest(displayName: 'Guest Alice');
      await repo1.markFirstRunCompleted();
      await db1.close();

      final db2 = AppDatabase(NativeDatabase(dbFile));
      try {
        final repo2 = LocalAuthRepository(db2);
        expect(await repo2.isFirstRunCompleted(), isTrue);
        final loaded = await repo2.getCurrentProfile();
        expect(loaded?.id, equals(created.id));
        expect(loaded?.displayName, equals('Guest Alice'));
        expect(loaded?.isGuest, isTrue);
      } finally {
        await db2.close();
      }
    });

    test('signInWithProvider handles guest and throws UnsupportedError for remote',
        () async {
      final guest = await authRepo.signInWithProvider(AuthProviderType.guest);
      expect(guest.isGuest, isTrue);
      expect(guest.displayName, equals('Guest'));

      for (final provider in <AuthProviderType>[
        AuthProviderType.yandex,
        AuthProviderType.email,
      ]) {
        expect(
          () => authRepo.signInWithProvider(provider),
          throwsA(
            isA<UnsupportedError>().having(
              (e) => e.message,
              'message',
              equals('RemoteAuth is planned for v2'),
            ),
          ),
        );
      }
    });
  });
}
