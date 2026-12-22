import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:patent_search_desktop/app/app.dart';
import 'package:patent_search_desktop/app/database_provider.dart';
import 'package:patent_search_desktop/app/search_providers.dart';
import 'package:patent_search_desktop/design_system/design_system.dart';
import 'package:patent_search_desktop/features/settings/settings_controller.dart';
import 'package:patent_search_desktop/features/settings/settings_screen.dart';
import 'package:patent_search_desktop/features/settings/update_controller.dart';
import 'package:patent_search_desktop/features/transfer/transfer_wizard_screen.dart';

void main() {
  Future<void> configureViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<AppDatabase> createReadyDb(WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    final authRepo = LocalAuthRepository(db);
    await authRepo.continueAsGuest(displayName: 'Guest');
    await authRepo.markFirstRunCompleted();
    return db;
  }

  Future<void> openSettings(
    WidgetTester tester,
    AppDatabase db, {
    bool switchToEnglish = false,
    List<Override> extraOverrides = const <Override>[],
  }) async {
    if (switchToEnglish) {
      await DriftSettingsRepository(db).setSetting('locale', 'en');
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          ...extraOverrides,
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

    await tester.tap(find.byKey(const Key('open_settings_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  Future<void> tapWithScroll(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'All 6 settings sections render cleanly in RU and EN on wide and narrow viewports without overflow',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      await openSettings(tester, db, switchToEnglish: false);

      // RU sections + nav rail visible on wide screen.
      expect(find.text('Настройки'), findsOneWidget);
      expect(find.byKey(const Key('settings_nav_general')), findsOneWidget);
      expect(
        find.byKey(const Key('settings_nav_searchSources')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('settings_nav_ai')), findsOneWidget);
      expect(find.byKey(const Key('settings_nav_dataCache')), findsOneWidget);
      expect(find.byKey(const Key('settings_nav_account')), findsOneWidget);
      expect(find.byKey(const Key('settings_nav_about')), findsOneWidget);

      expect(find.text('Основные'), findsNWidgets(2));
      expect(find.text('Поиск и источники'), findsNWidgets(2));
      expect(find.text('ИИ'), findsNWidgets(2));
      expect(find.text('Данные и кэш'), findsNWidgets(2));
      expect(find.text('Аккаунт'), findsNWidgets(2));
      expect(find.text('О программе'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // Switch to EN directly inside Settings and verify immediate UI localization.
      await tapWithScroll(tester, find.text('EN'));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('General'), findsNWidgets(2));
      expect(find.text('Search & Sources'), findsNWidgets(2));
      expect(find.text('AI'), findsNWidgets(2));
      expect(find.text('Data & Cache'), findsNWidgets(2));
      expect(find.text('Account'), findsNWidgets(2));
      expect(find.text('About'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      // Resize to narrow (< 720px): nav rail hides, sections stack without overflow.
      await configureViewport(tester, const Size(640, 800));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings_nav_general')), findsNothing);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Search & Sources'), findsOneWidget);
      expect(find.text('AI'), findsOneWidget);
      expect(find.text('Data & Cache'), findsOneWidget);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('About'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Toggling auto-translate, languages, countries, sources, and AI tasks updates UI immediately and persists across a new ProviderContainer',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      await openSettings(tester, db, switchToEnglish: true);

      // 1. Auto-translate & VPN hints switches: true -> false.
      final autoTranslateFinder =
          find.byKey(const Key('settings_auto_translate_switch'));
      expect(tester.widget<Switch>(autoTranslateFinder).value, isTrue);
      await tapWithScroll(tester, autoTranslateFinder);
      expect(tester.widget<Switch>(autoTranslateFinder).value, isFalse);

      final vpnHintsFinder =
          find.byKey(const Key('settings_show_vpn_hints_switch'));
      expect(tester.widget<Switch>(vpnHintsFinder).value, isTrue);
      await tapWithScroll(tester, vpnHintsFinder);
      expect(tester.widget<Switch>(vpnHintsFinder).value, isFalse);

      // 2. Search languages: all 8 enabled by default; toggle 'zh' and 'ru' off.
      final zhChip = find.byKey(const Key('settings_search_lang_zh'));
      final ruChip = find.byKey(const Key('settings_search_lang_ru'));
      expect(tester.widget<ModeChip>(zhChip).selected, isTrue);
      expect(tester.widget<ModeChip>(ruChip).selected, isTrue);
      await tapWithScroll(tester, zhChip);
      await tapWithScroll(tester, ruChip);
      expect(tester.widget<ModeChip>(zhChip).selected, isFalse);
      expect(tester.widget<ModeChip>(ruChip).selected, isFalse);

      // 3. Countries: all 8 enabled by default; toggle 'JP' and 'EP' off.
      final jpChip = find.byKey(const Key('settings_search_country_JP'));
      final epChip = find.byKey(const Key('settings_search_country_EP'));
      expect(tester.widget<ModeChip>(jpChip).selected, isTrue);
      expect(tester.widget<ModeChip>(epChip).selected, isTrue);
      await tapWithScroll(tester, jpChip);
      await tapWithScroll(tester, epChip);
      expect(tester.widget<ModeChip>(jpChip).selected, isFalse);
      expect(tester.widget<ModeChip>(epChip).selected, isFalse);

      // 4. Sources: all 9 sources enabled by default; disable 'uspto'.
      final googlePatentsSwitch =
          find.byKey(const Key('settings_source_google_patents'));
      await tester.ensureVisible(googlePatentsSwitch);
      expect(tester.widget<Switch>(googlePatentsSwitch).value, isTrue);
      final rospatentApiSwitch =
          find.byKey(const Key('settings_source_rospatent_api'));
      expect(tester.widget<Switch>(rospatentApiSwitch).value, isTrue);
      final openAlexSwitch = find.byKey(const Key('settings_source_openalex'));
      expect(tester.widget<Switch>(openAlexSwitch).value, isTrue);
      final crossRefSwitch = find.byKey(const Key('settings_source_crossref'));
      expect(tester.widget<Switch>(crossRefSwitch).value, isTrue);
      final arxivSwitch = find.byKey(const Key('settings_source_arxiv'));
      expect(tester.widget<Switch>(arxivSwitch).value, isTrue);
      final zenodoSwitch = find.byKey(const Key('settings_source_zenodo'));
      expect(tester.widget<Switch>(zenodoSwitch).value, isTrue);
      final usptoSwitch = find.byKey(const Key('settings_source_uspto'));
      expect(tester.widget<Switch>(usptoSwitch).value, isTrue);
      await tapWithScroll(tester, usptoSwitch);
      expect(tester.widget<Switch>(usptoSwitch).value, isFalse);

      // 5. AI task switches: disable both Translation and Search.
      final aiTranslationSwitch =
          find.byKey(const Key('settings_ai_task_translation_switch'));
      final aiSearchSwitch =
          find.byKey(const Key('settings_ai_task_search_switch'));
      expect(tester.widget<Switch>(aiTranslationSwitch).value, isTrue);
      expect(tester.widget<Switch>(aiSearchSwitch).value, isTrue);
      await tapWithScroll(tester, aiTranslationSwitch);
      await tapWithScroll(tester, aiSearchSwitch);
      expect(tester.widget<Switch>(aiTranslationSwitch).value, isFalse);
      expect(tester.widget<Switch>(aiSearchSwitch).value, isFalse);

      // Verify persistence in a brand-new ProviderContainer on the same DB.
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final persisted =
          await container.read(settingsControllerProvider.future);
      expect(persisted.autoTranslate, isFalse);
      expect(persisted.showVpnHints, isFalse);
      expect(
        persisted.searchLanguages,
        {'en', 'ja', 'ko', 'de', 'fr', 'es'},
      );
      expect(
        persisted.searchCountries,
        {'WO', 'US', 'RU', 'CN', 'KR', 'DE', 'FR', 'GB', 'CA', 'AU'},
      );
      expect(
        persisted.enabledSources,
        Set<String>.from(kAvailablePatentSources)..remove('uspto'),
      );
      expect(persisted.aiMode, AiMode.local);
      expect(persisted.aiTaskTranslation, isFalse);
      expect(persisted.aiTaskSearch, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Theme and language switches in Settings update app appearance immediately and persist',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      await openSettings(tester, db, switchToEnglish: true);

      // Initially light/system (default light in test harness). Switch to Dark.
      await tapWithScroll(tester, find.text('Dark'));
      final scaffoldContext = tester.element(find.byType(SettingsScreen));
      expect(Theme.of(scaffoldContext).brightness, Brightness.dark);

      // Switch language to RU and verify immediate UI update.
      await tapWithScroll(tester, find.text('RU'));
      expect(find.text('Настройки'), findsOneWidget);
      expect(find.text('Тёмная'), findsOneWidget);

      final repo = DriftSettingsRepository(db);
      expect(await repo.getSetting('theme_mode'), 'dark');
      expect(await repo.getSetting('locale'), 'ru');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AI modes: Local and Custom BYOK provider (URL + API key + optional model) work while Subscription is disabled; key persists and is excluded from .patdata with no Gemini mentions',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      await openSettings(tester, db, switchToEnglish: true);

      final localChip = find.byKey(const Key('settings_ai_mode_local'));
      final byokChip = find.byKey(const Key('settings_ai_mode_byok'));
      final subChip = find.byKey(const Key('settings_ai_mode_subscription'));

      await tester.ensureVisible(localChip);
      await tester.pumpAndSettle();

      expect(tester.widget<ModeChip>(localChip).selected, isTrue);
      expect(tester.widget<ModeChip>(localChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(byokChip).enabled, isTrue);
      expect(tester.widget<ModeChip>(byokChip).selected, isFalse);
      expect(tester.widget<ModeChip>(byokChip).soonLabel, isNull);
      expect(
        tester.widget<ModeChip>(byokChip).label,
        'Own API key',
      );
      expect(find.textContaining('Gemini'), findsNothing);
      expect(find.textContaining('aistudio'), findsNothing);
      expect(tester.widget<ModeChip>(subChip).enabled, isFalse);
      expect(tester.widget<ModeChip>(subChip).selected, isFalse);
      expect(tester.widget<ModeChip>(subChip).soonLabel, 'Soon');
      expect(
        find.byKey(const Key('settings_ai_provider_url_field')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('settings_ai_api_key_field')),
        findsNothing,
      );

      // Tapping disabled Subscription keeps Local active.
      await tapWithScroll(tester, subChip);
      expect(tester.widget<ModeChip>(localChip).selected, isTrue);
      expect(tester.widget<ModeChip>(subChip).selected, isFalse);

      // Tapping BYOK selects AiMode.byok and reveals the custom provider card.
      await tapWithScroll(tester, byokChip);
      expect(tester.widget<ModeChip>(byokChip).selected, isTrue);
      expect(tester.widget<ModeChip>(localChip).selected, isFalse);

      final urlField = find.byKey(const Key('settings_ai_provider_url_field'));
      final apiKeyField = find.byKey(const Key('settings_ai_api_key_field'));
      final modelField = find.byKey(const Key('settings_ai_model_field'));
      final saveButton = find.byKey(const Key('settings_save_ai_provider_button'));
      expect(urlField, findsOneWidget);
      expect(apiKeyField, findsOneWidget);
      expect(modelField, findsOneWidget);
      expect(tester.widget<TextField>(apiKeyField).obscureText, isTrue);
      expect(find.textContaining('Gemini'), findsNothing);
      expect(find.textContaining('aistudio'), findsNothing);

      // Invalid provider URL displays validation error and does not save.
      await tester.enterText(urlField, 'not-a-valid-url');
      await tapWithScroll(tester, saveButton);
      expect(
        find.text('Enter a valid http:// or https:// provider URL.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_ai_provider_saved_banner')),
        findsNothing,
      );

      // Valid custom provider config saves and persists.
      await tester.enterText(urlField, 'https://api.deepseek.com/v1');
      await tester.enterText(apiKeyField, 'sk-custom-test-key-123');
      await tester.enterText(modelField, 'deepseek-chat');
      await tapWithScroll(tester, saveButton);
      expect(
        find.byKey(const Key('settings_ai_provider_saved_banner')),
        findsOneWidget,
      );

      // Verify persistence in a fresh ProviderContainer and exclusion from .patdata.
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final persisted =
          await container.read(settingsControllerProvider.future);
      expect(persisted.aiMode, AiMode.byok);
      expect(persisted.aiProviderUrl, 'https://api.deepseek.com/v1');
      expect(persisted.aiProviderApiKey, 'sk-custom-test-key-123');
      expect(persisted.aiProviderModel, 'deepseek-chat');

      final rawKey =
          await DriftSettingsRepository(db).getSetting('api_key_ai_provider');
      expect(rawKey, 'sk-custom-test-key-123');

      final exportBytes = await tester.runAsync(
        () => PatdataService(db).exportArchive(password: 'test-pass-123'),
      );
      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(targetDb.close);
      await tester.runAsync(
        () => PatdataService(targetDb).importArchive(
          bytes: exportBytes!,
          password: 'test-pass-123',
        ),
      );
      final importedSettings =
          await DriftSettingsRepository(targetDb).getAllSettings();
      expect(importedSettings.containsKey('api_key_ai_provider'), isFalse);

      // Verify RU label for BYOK mode and absence of Gemini / aistudio strings.
      await tapWithScroll(tester, find.text('RU'));
      expect(
        tester.widget<ModeChip>(byokChip).label,
        'Свой API-ключ',
      );
      expect(find.textContaining('Gemini'), findsNothing);
      expect(find.textContaining('aistudio'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Custom AI model discovery fetches available models, allows selecting a model, persists selection, and handles errors cleanly',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      String? capturedUrl;
      String? capturedKey;
      var shouldFail = false;

      await openSettings(
        tester,
        db,
        switchToEnglish: true,
        extraOverrides: [
          aiModelsFetcherProvider.overrideWithValue(
            ({required String providerUrl, required String apiKey}) async {
              capturedUrl = providerUrl;
              capturedKey = apiKey;
              if (shouldFail) {
                throw const ProviderException(
                  'AI provider returned HTTP 401',
                  providerId: CustomAiProvider.providerId,
                  statusCode: 401,
                );
              }
              return const <AiProviderModelInfo>[
                AiProviderModelInfo(id: 'deepseek-chat', displayName: 'DeepSeek Chat'),
                AiProviderModelInfo(id: 'deepseek-reasoner', displayName: 'DeepSeek Reasoner'),
              ];
            },
          ),
        ],
      );

      final byokChip = find.byKey(const Key('settings_ai_mode_byok'));
      await tapWithScroll(tester, byokChip);

      final urlField = find.byKey(const Key('settings_ai_provider_url_field'));
      final apiKeyField = find.byKey(const Key('settings_ai_api_key_field'));
      final modelField = find.byKey(const Key('settings_ai_model_field'));
      final detectButton =
          find.byKey(const Key('settings_fetch_ai_models_button'));

      await tester.enterText(urlField, 'https://api.deepseek.com/v1');
      await tester.enterText(apiKeyField, 'sk-ds-test-999');

      // 1. Detect models succeeds, auto-selects default model, and shows dropdown.
      await tapWithScroll(tester, detectButton);
      expect(capturedUrl, 'https://api.deepseek.com/v1');
      expect(capturedKey, 'sk-ds-test-999');
      expect(find.byKey(const Key('settings_ai_models_count_text')), findsOneWidget);
      expect(tester.widget<TextField>(modelField).controller!.text, 'deepseek-chat');

      final dropdown = find.byType(DropdownButtonFormField<String>);
      expect(dropdown, findsOneWidget);
      await tester.ensureVisible(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('DeepSeek Reasoner (deepseek-reasoner)').last);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(modelField).controller!.text,
        'deepseek-reasoner',
      );

      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_save_ai_provider_button')),
      );
      expect(
        find.byKey(const Key('settings_ai_provider_saved_banner')),
        findsOneWidget,
      );

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final persisted = await container.read(settingsControllerProvider.future);
      expect(persisted.aiProviderModel, 'deepseek-reasoner');

      // 2. Fetch failure shows clean banner without crashing.
      shouldFail = true;
      await tapWithScroll(tester, detectButton);
      expect(
        find.byKey(const Key('settings_ai_models_error_banner')),
        findsOneWidget,
      );
      expect(find.textContaining('HTTP 401'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Clear History and Clear Cache require confirmation and clear SQLite repositories',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      final historyRepo = DriftSearchHistoryRepository(db);
      final translationRepo = DriftTranslationCacheRepository(db);
      final patentCacheRepo = DriftPatentCacheRepository(db);

      await historyRepo.addEntry(
        query: 'pinned lithium battery',
        mode: 'standard',
        pinned: true,
      );
      await historyRepo.addEntry(
        query: 'recent solid electrolyte',
        mode: 'advanced',
      );
      await translationRepo.put(
        sourceHash: 'hash-1',
        sourceLang: 'en',
        targetLang: 'ru',
        sourceText: 'Electrode assembly',
        translatedText: 'Электродный узел',
        engine: 'local',
      );
      await patentCacheRepo.put(
        patentKey: 'US-EXPIRED-1',
        patentJson: '{"id":"US-EXPIRED-1"}',
        expiresAt: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      );

      await openSettings(tester, db, switchToEnglish: true);

      // Cancel Clear History first -> DB stays intact.
      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_clear_history_button')),
      );
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await historyRepo.getRecent(limit: 20), hasLength(2));

      // Confirm Clear History -> clears all entries including pinned.
      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_clear_history_button')),
      );
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(await historyRepo.getRecent(limit: 20), isEmpty);
      expect(find.text('Search history cleared.'), findsOneWidget);

      // Confirm Clear Cache -> clears TranslationCacheRepository and purges expired PatentCacheRepository.
      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_clear_cache_button')),
      );
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(
        await translationRepo.lookup(
          sourceHash: 'hash-1',
          sourceLang: 'en',
          targetLang: 'ru',
          engine: 'local',
        ),
        isNull,
      );
      expect(
        await patentCacheRepo.getByKey('US-EXPIRED-1', ignoreExpired: true),
        isNull,
      );
      expect(find.text('Local cache cleared.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Account profile summary, enabled .patdata transfer navigation, legal disclaimer, and Check for updates work',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);
      final profile = await LocalAuthRepository(db).getCurrentProfile();
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'version': '1.0.0',
            'releaseDate': '2026-12-16T00:00:00Z',
            'changelogRu': 'Текущая версия',
            'changelogEn': 'Current release',
            'downloadUrl': 'https://example.org/PatentSearch-Setup-1.0.0.exe',
            'sha256':
                '0000000000000000000000000000000000000000000000000000000000000000',
            'sizeBytes': 1024,
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });
      final updateService = UpdateService(httpClient: mockClient);

      await openSettings(
        tester,
        db,
        switchToEnglish: true,
        extraOverrides: [
          updateServiceProvider.overrideWithValue(updateService),
        ],
      );

      // Account section: displayName, Guest badge, UUID, enabled Export/Import .patdata buttons.
      final accountCard =
          find.byKey(const Key('settings_account_profile_card'));
      await tester.ensureVisible(accountCard);
      await tester.pumpAndSettle();

      expect(find.text('Guest'), findsOneWidget);
      expect(find.text('Local guest'), findsOneWidget);
      expect(find.textContaining(profile!.id), findsOneWidget);

      final yandexBtn =
          find.byKey(const Key('settings_yandex_signin_button'));
      final emailBtn = find.byKey(const Key('settings_email_signin_button'));
      await tester.ensureVisible(emailBtn);
      await tester.pumpAndSettle();
      expect(yandexBtn, findsOneWidget);
      expect(emailBtn, findsOneWidget);
      expect(find.text('Sign in with Yandex ID'), findsOneWidget);
      expect(find.text('Sign in with Email'), findsOneWidget);
      expect(find.text('Soon'), findsAtLeastNWidgets(2));

      final exportBtn =
          find.byKey(const Key('settings_export_patdata_button'));
      final importBtn =
          find.byKey(const Key('settings_import_patdata_button'));
      expect(tester.widget<AppButton>(exportBtn).onPressed, isNotNull);
      expect(tester.widget<AppButton>(importBtn).onPressed, isNotNull);

      // About section: version 1.0.0, legal disclaimer, and Check for updates.
      final checkUpdatesBtn =
          find.byKey(const Key('settings_check_updates_button'));
      await tester.ensureVisible(checkUpdatesBtn);
      await tester.pumpAndSettle();

      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.textContaining('not legal advice'), findsOneWidget);

      // Verify all 4 legal/policy buttons exist and open detailed dialogs.
      expect(
        find.byKey(const Key('settings_privacy_policy_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_terms_of_use_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_legal_disclaimer_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_open_source_licenses_button')),
        findsOneWidget,
      );

      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_privacy_policy_button')),
      );
      expect(
        find.byKey(const Key('settings_privacy_policy_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('SQLite3MultipleCiphers'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('settings_legal_dialog_close_button')),
      );
      await tester.pumpAndSettle();

      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_terms_of_use_button')),
      );
      expect(
        find.byKey(const Key('settings_terms_of_use_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('AS IS'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('settings_legal_dialog_close_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_updates_status_banner')),
        findsNothing,
      );
      await tester.tap(checkUpdatesBtn);
      for (var i = 0; i < 60; i++) {
        if (find
            .byKey(const Key('settings_updates_status_banner'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }

      expect(
        find.byKey(const Key('settings_updates_status_banner')),
        findsOneWidget,
      );
      expect(
        find.text('You are up to date (version 1.0.0).'),
        findsOneWidget,
      );

      // Tapping Export .patdata navigates to TransferWizardScreen.
      await tapWithScroll(tester, exportBtn);
      expect(find.byType(TransferWizardScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Defaults enable all 8 languages, all 12 countries, and all 25 sources; saving API keys activates EPO/USPTO/Rospatent providers and excludes secrets from .patdata',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      // Verify defaults before any edits.
      final defaultContainer = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(defaultContainer.dispose);
      final defaults =
          await defaultContainer.read(settingsControllerProvider.future);
      expect(
        defaults.searchLanguages,
        {'en', 'ru', 'zh', 'ja', 'ko', 'de', 'fr', 'es'},
      );
      expect(
        defaults.searchCountries,
        {'WO', 'EP', 'US', 'RU', 'CN', 'JP', 'KR', 'DE', 'FR', 'GB', 'CA', 'AU'},
      );
      expect(
        defaults.enabledSources,
        Set<String>.from(kAvailablePatentSources),
      );

      final defaultProviders = await tester.runAsync(
        () => defaultContainer.read(patentProvidersProvider.future),
      );
      final defaultIds = defaultProviders!.map((p) => p.id).toList();
      expect(defaultIds, contains('google_patents'));
      expect(defaultIds, contains('rospatent_api'));
      expect(defaultIds, contains('rospatent_opendata'));
      expect(defaultIds, contains('openalex'));
      expect(defaultIds, contains('crossref'));
      expect(defaultIds, contains('arxiv'));
      expect(defaultIds, contains('zenodo'));
      expect(defaultIds, containsAll(kInternationalRegistryIds));

      await openSettings(tester, db, switchToEnglish: true);

      // Data source rows show only names (descriptions are omitted).
      expect(
        find.text('Open scholarly works and citation index (no API key required).'),
        findsNothing,
      );

      // API keys guide button opens concise step-by-step instructions.
      final guideBtn = find.byKey(const Key('settings_api_keys_guide_button'));
      await tapWithScroll(tester, guideBtn);
      expect(
        find.byKey(const Key('settings_api_keys_guide_dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('developers.epo.org'), findsOneWidget);
      expect(find.textContaining('patentsview.org/apis/keyrequest'), findsOneWidget);
      expect(find.textContaining('searchplatform.rospatent.gov.ru'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('settings_api_keys_guide_close_button')),
      );
      await tester.pumpAndSettle();

      // Enter API keys in Settings and save.
      final epoKeyField =
          find.byKey(const Key('settings_api_key_epo_consumer_key'));
      final epoSecretField =
          find.byKey(const Key('settings_api_key_epo_consumer_secret'));
      final usptoPvField =
          find.byKey(const Key('settings_api_key_uspto_patentsview'));
      final usptoOdpField = find.byKey(const Key('settings_api_key_uspto_odp'));
      final rospatentTokenField =
          find.byKey(const Key('settings_api_key_rospatent_token'));

      await tester.ensureVisible(epoKeyField);
      await tester.pumpAndSettle();
      await tester.enterText(epoKeyField, 'epo-key-123');
      await tester.enterText(epoSecretField, 'epo-secret-456');
      await tester.enterText(usptoPvField, 'pv-key-789');
      await tester.enterText(usptoOdpField, 'odp-key-012');
      await tester.enterText(rospatentTokenField, 'rospatent-bearer-abc');

      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_save_api_keys_button')),
      );
      expect(
        find.byKey(const Key('settings_api_keys_saved_banner')),
        findsOneWidget,
      );

      // New container reads saved keys and activates EPO OPS, USPTO, and Rospatent API providers.
      final containerAfterSave = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(containerAfterSave.dispose);

      final savedSettings =
          await containerAfterSave.read(settingsControllerProvider.future);
      expect(savedSettings.epoConsumerKey, 'epo-key-123');
      expect(savedSettings.epoConsumerSecret, 'epo-secret-456');
      expect(savedSettings.usptoPatentsViewApiKey, 'pv-key-789');
      expect(savedSettings.usptoOdpApiKey, 'odp-key-012');
      expect(savedSettings.rospatentApiToken, 'rospatent-bearer-abc');

      final activeProviders = await tester.runAsync(
        () => containerAfterSave.read(patentProvidersProvider.future),
      );
      final activeIds = activeProviders!.map((p) => p.id).toSet();
      expect(
        activeIds,
        containsAll(<String>[
          'rospatent_api',
          'rospatent_opendata',
          'epo_ops',
          'uspto',
          'openalex',
        ]),
      );

      // Verify .patdata export excludes all api_key_* entries.
      final exportBytes = await tester.runAsync(
        () => PatdataService(db).exportArchive(password: 'test-pass-123'),
      );
      final targetDb = AppDatabase(NativeDatabase.memory());
      addTearDown(targetDb.close);
      await tester.runAsync(
        () => PatdataService(targetDb).importArchive(
          bytes: exportBytes!,
          password: 'test-pass-123',
        ),
      );
      final importedSettings =
          await DriftSettingsRepository(targetDb).getAllSettings();
      for (final key in importedSettings.keys) {
        expect(key.startsWith('api_key_'), isFalse);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SettingsController runs one-time sources_migrated_v5 migration enabling all 25 sources & 12 countries and preserves later toggles',
    (tester) async {
      final db = await createReadyDb(tester);
      final repo = DriftSettingsRepository(db);
      await repo.setSetting(
        SettingsController.enabledSourcesKey,
        jsonEncode(<String>['rospatent_api', 'rospatent_opendata']),
      );
      await repo.setSetting(SettingsController.sourcesMigratedV4Key, 'true');

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final migrated =
          await container.read(settingsControllerProvider.future);
      expect(
        migrated.enabledSources,
        equals(Set<String>.from(kAvailablePatentSources)),
      );
      expect(
        migrated.searchCountries,
        equals(const <String>{
          'WO',
          'EP',
          'US',
          'RU',
          'CN',
          'JP',
          'KR',
          'DE',
          'FR',
          'GB',
          'CA',
          'AU',
        }),
      );
      expect(
        await repo.getSetting(SettingsController.sourcesMigratedV5Key),
        'true',
      );

      // Subsequent manual toggling off of openalex is preserved (migration runs once).
      await container
          .read(settingsControllerProvider.notifier)
          .toggleSource('openalex');

      final reloaded = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(reloaded.dispose);
      final afterToggle =
          await reloaded.read(settingsControllerProvider.future);
      expect(
        afterToggle.enabledSources,
        equals(Set<String>.from(kAvailablePatentSources)..remove('openalex')),
      );
    },
  );

  testWidgets(
    'Custom search sites section validates URLs, persists sites, wires patentProvidersProvider, toggles, and removes sites',
    (tester) async {
      await configureViewport(tester, const Size(1280, 900));
      final db = await createReadyDb(tester);

      await openSettings(tester, db, switchToEnglish: true);

      final customSection =
          find.byKey(const Key('settings_custom_sites_section'));
      await tester.ensureVisible(customSection);
      await tester.pumpAndSettle();
      expect(customSection, findsOneWidget);

      await tapWithScroll(
        tester,
        find.byKey(const Key('settings_add_custom_site_button')),
      );
      expect(
        find.byKey(const Key('settings_add_custom_site_dialog')),
        findsOneWidget,
      );

      // Invalid URL without http/https shows inline validation error.
      await tester.enterText(
        find.byKey(const Key('settings_custom_site_name_input')),
        'Google Patents',
      );
      await tester.enterText(
        find.byKey(const Key('settings_custom_site_url_input')),
        'ftp://invalid.example.com',
      );
      await tester.tap(
        find.byKey(const Key('settings_custom_site_save_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_custom_site_error')),
        findsOneWidget,
      );

      // Valid https:// URL closes dialog and adds site.
      await tester.enterText(
        find.byKey(const Key('settings_custom_site_url_input')),
        'https://patents.example.org/search?q={query}',
      );
      await tester.tap(
        find.byKey(const Key('settings_custom_site_save_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_add_custom_site_dialog')),
        findsNothing,
      );
      expect(find.text('Google Patents'), findsOneWidget);
      expect(
        find.text('https://patents.example.org/search?q={query}'),
        findsOneWidget,
      );

      // Verify persistence & patentProvidersProvider wiring in a fresh container.
      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);
      final settings =
          await container.read(settingsControllerProvider.future);
      expect(settings.customSites, hasLength(1));
      final siteId = settings.customSites.first.id;

      final providers = await tester.runAsync(
        () => container.read(patentProvidersProvider.future),
      );
      expect(providers!.map((p) => p.id), contains('custom_$siteId'));

      // Toggle off in UI -> stays in list but disabled in patentProvidersProvider.
      await tapWithScroll(
        tester,
        find.byKey(Key('settings_custom_site_switch_$siteId')),
      );
      final containerAfterToggle = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(containerAfterToggle.dispose);
      final providersAfterToggle = await tester.runAsync(
        () => containerAfterToggle.read(patentProvidersProvider.future),
      );
      expect(
        providersAfterToggle!.map((p) => p.id),
        isNot(contains('custom_$siteId')),
      );

      // Remove site via trash icon.
      await tapWithScroll(
        tester,
        find.byKey(Key('settings_custom_site_remove_$siteId')),
      );
      expect(find.text('Google Patents'), findsNothing);
      final containerAfterRemove = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(containerAfterRemove.dispose);
      final settingsAfterRemove =
          await containerAfterRemove.read(settingsControllerProvider.future);
      expect(settingsAfterRemove.customSites, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
