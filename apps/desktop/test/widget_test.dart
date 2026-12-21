import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/theme_controller.dart';

void main() {
  testWidgets(
    'Home has single-icon theme toggle (no language switcher), and Settings switches RU/EN & persists theme mode',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
        await db.close();
      });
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

      final guestBtn = find.byKey(const Key('continue_as_guest_button'));
      if (guestBtn.evaluate().isNotEmpty) {
        await tester.tap(guestBtn);
        await tester.pumpAndSettle();
      }

      // Default locale is Russian.
      expect(find.text('Поиск патентов'), findsOneWidget);
      expect(find.text('Рабочее пространство готово'), findsOneWidget);

      // HomeScreen exposes only the single-icon theme toggle and no language switcher.
      final themeToggle = find.byKey(const Key('theme_toggle_button'));
      expect(themeToggle, findsOneWidget);
      expect(find.byKey(const Key('locale_selector')), findsNothing);
      expect(find.byKey(const Key('settings_locale_selector')), findsNothing);
      expect(find.text('EN'), findsNothing);

      final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(initialApp.themeMode, ThemeMode.system);

      // Tapping theme_toggle_button switches system(light) -> dark -> light.
      await tester.tap(themeToggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(themeToggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Tap once more to leave it in Dark for persistence check.
      await tester.tap(themeToggle);
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      // Navigate to Settings and switch language to EN using settings_locale_selector.
      await tester.tap(find.byKey(const Key('open_settings_button')));
      await tester.pumpAndSettle();

      final settingsLocale = find.byKey(const Key('settings_locale_selector'));
      expect(settingsLocale, findsOneWidget);
      await tester.ensureVisible(settingsLocale);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: settingsLocale, matching: find.text('EN')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('settings_back_button')));
      await tester.pumpAndSettle();

      expect(find.text('Patent Search'), findsOneWidget);
      expect(find.text('Workspace is ready'), findsOneWidget);

      // Creating a new ProviderContainer on the same DB reads back the saved theme & locale.
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final persisted = await container.read(themeControllerProvider.future);
      expect(persisted.themeMode, ThemeMode.dark);
      expect(persisted.locale, const Locale('en'));
    },
  );
}
