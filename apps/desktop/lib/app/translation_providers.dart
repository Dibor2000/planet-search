import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../features/settings/settings_controller.dart';
import 'database_provider.dart';
import 'search_providers.dart';

/// Resolves `<appSupportDir>/translator_packs` for offline NMT language packs.
///
/// Falls back to a temporary directory if `path_provider` is unavailable
/// (for example in widget tests without platform channel mocks).
final translatorPacksDirectoryProvider = FutureProvider<Directory>((ref) async {
  try {
    final supportDir = await getApplicationSupportDirectory();
    final packsDir = Directory(p.join(supportDir.path, 'translator_packs'));
    await packsDir.create(recursive: true);
    return packsDir;
  } on MissingPluginException {
    final fallback = Directory(
      p.join(Directory.systemTemp.path, 'patent_search_translator_packs'),
    );
    await fallback.create(recursive: true);
    return fallback;
  }
});

/// Provides the [LanguagePackManager] storing packs under `<appSupportDir>/translator_packs`.
///
/// Overrideable in tests with a temporary directory or mock HTTP client.
final languagePackManagerProvider =
    FutureProvider<LanguagePackManager>((ref) async {
  final packsDir = await ref.watch(translatorPacksDirectoryProvider.future);
  final manager = LanguagePackManager(packsDirectory: packsDir);
  ref.onDispose(manager.dispose);
  return manager;
});

/// Provides the [OfflineTranslatorService] wired with a hybrid primary backend
/// ([CTranslate2FfiBackend] -> [OnlineMachineTranslationBackend]),
/// [GlossaryTranslator] offline fallback, [TranslationCacheRepository], and
/// [PatentDictionary].
final offlineTranslatorProvider =
    FutureProvider<OfflineTranslatorService>((ref) async {
  final packManager = await ref.watch(languagePackManagerProvider.future);
  final dictionary = await ref.watch(patentDictionaryProvider.future);
  final cacheRepository = ref.watch(translationCacheRepositoryProvider);

  final offlineNmt = CTranslate2FfiBackend(packManager: packManager);
  final onlineMt = OnlineMachineTranslationBackend();
  final primaryBackend = CompositeTranslationBackend(
    backends: <TranslationBackend>[offlineNmt, onlineMt],
  );
  final fallbackTranslator = GlossaryTranslator(dictionary: dictionary);

  final service = OfflineTranslatorService(
    primaryBackend: primaryBackend,
    fallbackTranslator: fallbackTranslator,
    cacheRepository: cacheRepository,
    packManager: packManager,
    dictionary: dictionary,
  );
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

/// Callback signature for AI-assisted patent document block translation.
typedef AiPatentBlockTranslator = Future<String> Function({
  required String text,
  required String sourceLang,
  required String targetLang,
  required String sectionName,
  CancellationToken? cancelToken,
});

/// Provides an optional cached [AiPatentBlockTranslator] backed by the user's
/// configured custom AI provider (`Settings -> AI -> Own API key`), or `null`
/// when BYOK AI credentials are not configured.
final aiPatentTranslatorProvider = Provider<AiPatentBlockTranslator?>((ref) {
  final settings = ref.watch(settingsControllerProvider).valueOrNull;
  if (settings == null ||
      settings.aiMode != AiMode.byok ||
      !settings.aiTaskTranslation) {
    return null;
  }

  final aiUrl = settings.aiProviderUrl.trim();
  final aiKey = settings.aiProviderApiKey.trim();
  if (!CustomAiProvider.isValidProviderUrl(aiUrl) || aiKey.isEmpty) {
    return null;
  }

  final aiModel = settings.aiProviderModel.trim();
  final provider = CustomAiProvider(
    baseUrl: aiUrl,
    apiKey: aiKey,
    model: aiModel,
  );
  ref.onDispose(provider.close);

  final effectiveModel = aiModel.isNotEmpty
      ? aiModel
      : CustomAiProvider.resolveDefaultModel(Uri.parse(aiUrl));
  final engineKey = 'custom_ai_translator:$effectiveModel';
  final cacheRepo = ref.watch(translationCacheRepositoryProvider);

  return ({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String sectionName,
    CancellationToken? cancelToken,
  }) async {
    final sourceHash = OfflineTranslatorService.computeSourceHash(text);
    final cached = await cacheRepo.lookup(
      sourceHash: sourceHash,
      sourceLang: sourceLang,
      targetLang: targetLang,
      engine: engineKey,
    );
    if (cached != null) {
      return cached.translatedText;
    }

    final translated = await provider.translatePatentText(
      text: text,
      sourceLang: sourceLang,
      targetLang: targetLang,
      sectionName: sectionName,
      cancelToken: cancelToken,
    );
    await cacheRepo.put(
      sourceHash: sourceHash,
      sourceLang: sourceLang,
      targetLang: targetLang,
      sourceText: text,
      translatedText: translated,
      engine: engineKey,
    );
    return translated;
  };
});
