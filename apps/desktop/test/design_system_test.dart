import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/gallery/component_gallery_screen.dart';

void main() {
  Future<void> pumpFrames(WidgetTester tester, [int count = 6]) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> configureDesktopViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpGalleryApp(WidgetTester tester) async {
    await configureDesktopViewport(tester);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final guestBtn = find.byKey(const Key('continue_as_guest_button'));
    if (guestBtn.evaluate().isNotEmpty) {
      await tester.tap(guestBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    // Navigate from HomePlaceholderScreen to /gallery using the AppButton.
    final openGalleryButton = find.byKey(const Key('open_gallery_button'));
    expect(openGalleryButton, findsOneWidget);
    await tester.tap(openGalleryButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(ComponentGalleryScreen), findsOneWidget);
  }

  testWidgets(
    'ComponentGalleryScreen renders cleanly in Light and Dark themes at 1280x900',
    (tester) async {
      await pumpGalleryApp(tester);

      // Verify RU locale and Light theme switching.
      await tester.tap(find.text('Светлая'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      final lightApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(lightApp.themeMode, ThemeMode.light);

      // Verify all 10 UI-kit component types are present.
      expect(find.byType(AppButton), findsWidgets);
      expect(find.byType(AppSearchField), findsOneWidget);
      expect(find.byType(ModeChip), findsNWidgets(3));
      expect(find.byType(StatusBadge), findsWidgets);
      expect(find.byType(MatchScoreIndicator), findsWidgets);
      expect(find.byType(PatentCardPlaceholder), findsOneWidget);
      expect(find.byType(AppTooltip), findsWidgets);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.byType(SkeletonBox), findsWidgets);
      expect(find.byType(PatentCardSkeleton), findsOneWidget);

      // Switch to Dark theme and verify zero overflow/errors.
      await tester.tap(find.text('Тёмная'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      final darkApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(darkApp.themeMode, ThemeMode.dark);

      // Switch to EN locale and verify back navigation to '/'.
      await tester.tap(find.text('EN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Design System Gallery'), findsOneWidget);

      await tester.tap(find.byKey(const Key('gallery_back_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Workspace is ready'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Interactive checks: AppSearchField, ModeChip, AppDialog, StatusBadge, MatchScoreIndicator, keyboard focus',
    (tester) async {
      await pumpGalleryApp(tester);

      // Switch to EN for deterministic label assertions.
      await tester.tap(find.text('EN'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // 1. AppSearchField text entry & clear.
      final searchFieldFinder = find.byKey(const Key('gallery_search_field'));
      await tester.ensureVisible(searchFieldFinder);
      await pumpFrames(tester);

      final textFieldFinder = find.descendant(
        of: searchFieldFinder,
        matching: find.byType(TextField),
      );
      await tester.enterText(textFieldFinder, 'graphene battery');
      await pumpFrames(tester);
      expect(find.text('Current query: graphene battery'), findsOneWidget);

      final clearIconFinder = find.descendant(
        of: searchFieldFinder,
        matching: find.byIcon(Icons.close_rounded),
      );
      expect(clearIconFinder, findsOneWidget);
      await tester.tap(clearIconFinder);
      await pumpFrames(tester, 2);
      expect(find.text('Query is empty'), findsOneWidget);

      // Keyboard focusability & Escape clear/unfocus on AppSearchField.
      await tester.enterText(textFieldFinder, 'lithium');
      await pumpFrames(tester);
      expect(find.text('Current query: lithium'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpFrames(tester, 2);
      expect(find.text('Query is empty'), findsOneWidget);

      // 2. ModeChip selection & disabled state.
      final keywordChip = find.byKey(const Key('mode_chip_keyword'));
      final semanticChip = find.byKey(const Key('mode_chip_semantic'));
      final disabledChip = find.byKey(const Key('mode_chip_image_disabled'));

      await tester.ensureVisible(semanticChip);
      await pumpFrames(tester);

      expect(
        tester.widget<ModeChip>(keywordChip).selected,
        isTrue,
      );
      expect(
        tester.widget<ModeChip>(semanticChip).selected,
        isFalse,
      );
      expect(
        tester.widget<ModeChip>(disabledChip).enabled,
        isFalse,
      );
      expect(find.text('Soon'), findsOneWidget);

      await tester.tap(semanticChip);
      await tester.pump();
      expect(
        tester.widget<ModeChip>(semanticChip).selected,
        isTrue,
      );
      expect(find.text('Selected mode: Semantic search'), findsOneWidget);

      // Tapping disabled chip must not change selection.
      await tester.tap(disabledChip);
      await tester.pump();
      expect(find.text('Selected mode: Semantic search'), findsOneWidget);

      // 3. StatusBadge all 5 statuses.
      for (final status in PatentStatus.values) {
        expect(
          find.byWidgetPredicate(
            (widget) => widget is StatusBadge && widget.status == status,
          ),
          findsWidgets,
        );
      }
      expect(find.text('Active'), findsWidgets);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Revoked'), findsOneWidget);
      expect(find.text('Unknown'), findsOneWidget);

      // 4. MatchScoreIndicator ring & bar semantics across 92%, 64%, 28%.
      final semanticsHandle = tester.ensureSemantics();
      try {
        for (final score in const <int>[92, 64, 28]) {
          final ringFinder = find.byWidgetPredicate(
            (widget) =>
                widget is MatchScoreIndicator &&
                widget.style == MatchScoreStyle.ring &&
                widget.score == score,
          );
          expect(ringFinder, findsOneWidget);
          final ringSemantics = tester.getSemantics(ringFinder);
          expect(ringSemantics.value, '$score%');
          expect(ringSemantics.label, contains('$score%'));

          final barFinder = find.byWidgetPredicate(
            (widget) =>
                widget is MatchScoreIndicator &&
                widget.style == MatchScoreStyle.bar &&
                widget.score == score,
          );
          expect(barFinder, findsWidgets);
          final barSemantics = tester.getSemantics(barFinder.first);
          expect(barSemantics.value, '$score%');
          expect(barSemantics.label, contains('$score%'));
        }
      } finally {
        semanticsHandle.dispose();
      }

      // 5. AppDialog open & dismiss.
      final dialogTrigger = find.byKey(const Key('gallery_open_dialog_button'));
      await tester.ensureVisible(dialogTrigger);
      await pumpFrames(tester);

      await tester.tap(dialogTrigger);
      await pumpFrames(tester, 4);

      expect(find.byType(AppDialog), findsOneWidget);
      expect(find.text('Confirm Action'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await pumpFrames(tester, 4);

      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('Dialog cancelled'), findsOneWidget);

      // Open danger dialog and confirm.
      final dangerTrigger =
          find.byKey(const Key('gallery_open_danger_dialog_button'));
      await tester.tap(dangerTrigger);
      await pumpFrames(tester, 4);

      expect(find.byType(AppDialog), findsOneWidget);
      expect(find.text('Delete local cache?'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await pumpFrames(tester, 4);

      expect(find.byType(AppDialog), findsNothing);
      expect(find.text('Dialog confirmed'), findsOneWidget);

      // 6. Keyboard focusability traversal across controls.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final firstFocus = FocusManager.instance.primaryFocus;
      expect(firstFocus, isNotNull);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final secondFocus = FocusManager.instance.primaryFocus;
      expect(secondFocus, isNotNull);
      expect(secondFocus, isNot(equals(firstFocus)));
    },
  );
}
