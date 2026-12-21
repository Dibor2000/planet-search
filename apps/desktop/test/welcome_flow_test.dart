import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/secure_key_storage.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/home/home_screen.dart';
import 'package:patent_search_desktop/features/welcome/welcome_screen.dart';

void main() {
  Future<void> configureDesktopViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'first launch shows WelcomeScreen, creates guest profile, and persists across restart',
    (tester) async {
      await configureDesktopViewport(tester);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });

      // 1. First launch renders WelcomeScreen with Guest button and disabled "Soon" auth buttons.
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('run_1'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const PatentSearchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);
      expect(find.text('Добро пожаловать в Поиск патентов'), findsOneWidget);

      // WelcomeScreen shows only the single-icon theme toggle and no language switcher.
      expect(find.byKey(const Key('theme_toggle_button')), findsOneWidget);
      expect(find.byKey(const Key('locale_selector')), findsNothing);
      expect(find.text('EN'), findsNothing);

      final guestButton = find.byKey(const Key('continue_as_guest_button'));
      expect(guestButton, findsOneWidget);

      // Verify Yandex ID and Email buttons are rendered, disabled, and show "Скоро" pills (no Google/Microsoft).
      expect(find.text('Войти через Яндекс ID'), findsOneWidget);
      expect(find.text('Войти по Email'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.textContaining('Microsoft'), findsNothing);
      expect(find.text('Скоро'), findsNWidgets(2));

      for (final buttonKey in const <Key>[
        Key('welcome_yandex_button'),
        Key('welcome_email_button'),
      ]) {
        final buttonFinder = find.byKey(buttonKey);
        expect(buttonFinder, findsOneWidget);
        final inkWell = tester.widget<InkWell>(
          find.descendant(of: buttonFinder, matching: find.byType(InkWell)),
        );
        expect(inkWell.onTap, isNull);
        final semanticsWidget = tester.widget<Semantics>(
          find.descendant(
            of: buttonFinder,
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && (w.properties.button ?? false),
            ),
          ),
        );
        expect(semanticsWidget.properties.enabled, isFalse);
        expect(
          find.descendant(of: buttonFinder, matching: find.byType(AppTooltip)),
          findsOneWidget,
        );
      }

      // Tapping a disabled remote auth button must keep user on WelcomeScreen.
      await tester.tap(find.byKey(const Key('welcome_yandex_button')));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);

      // 2. Clicking "Continue as Guest" creates a local UserProfile (with UUID),
      //    marks first run complete, and navigates to HomeScreen.
      await tester.tap(guestButton);
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(const Key('home_profile_badge')), findsOneWidget);
      expect(find.text('Guest'), findsOneWidget);

      final authRepo = LocalAuthRepository(db);
      expect(await authRepo.isFirstRunCompleted(), isTrue);
      final createdProfile = await authRepo.getCurrentProfile();
      expect(createdProfile, isNotNull);
      expect(createdProfile!.isGuest, isTrue);
      expect(createdProfile.displayName, 'Guest');
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(createdProfile.id),
        isTrue,
      );

      // 3. Recreating the app (new ProviderScope on the same DB) opens WelcomeScreen
      //    again for Guest users, and continuing as Guest reuses the same profile ID.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('run_2'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const PatentSearchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(HomeScreen), findsNothing);

      await tester.tap(find.byKey(const Key('continue_as_guest_button')));
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byKey(const Key('home_profile_badge')), findsOneWidget);
      expect(find.text('Guest'), findsOneWidget);

      final reusedProfile = await authRepo.getCurrentProfile();
      expect(reusedProfile, isNotNull);
      expect(reusedProfile!.id, equals(createdProfile.id));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'non-guest profile skips WelcomeScreen and opens HomeScreen directly',
    (tester) async {
      await configureDesktopViewport(tester);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });

      final now = DateTime.now().toUtc();
      await db.into(db.userProfiles).insert(
            UserProfilesCompanion.insert(
              id: 'user-non-guest-1',
              displayName: 'Elena',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.update(db.userProfiles).write(
            const UserProfilesCompanion(
              isGuest: Value<bool>(false),
            ),
          );
      await LocalAuthRepository(db).markFirstRunCompleted();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: const PatentSearchApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Elena'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'WindowsSecureKeyStorage generates and persists a 32-byte hex key',
    () async {
      final generated = WindowsSecureKeyStorage.generateHexKey();
      expect(generated, hasLength(64));
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(generated), isTrue);

      if (Platform.isWindows) {
        final testTarget =
            'PatentSearch.Test.DbEncryptionKey.${DateTime.now().microsecondsSinceEpoch}';
        final storage = WindowsSecureKeyStorage(targetName: testTarget);
        addTearDown(storage.deleteKeyForTesting);

        final firstKey = await storage.getOrCreateKey();
        final secondKey = await storage.getOrCreateKey();

        expect(firstKey, hasLength(64));
        expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(firstKey), isTrue);
        expect(secondKey, equals(firstKey));

        // Verify a fresh WindowsSecureKeyStorage instance reads the persisted credential.
        final reloaded = WindowsSecureKeyStorage(targetName: testTarget);
        expect(await reloaded.getOrCreateKey(), equals(firstKey));
      }
    },
  );
}
