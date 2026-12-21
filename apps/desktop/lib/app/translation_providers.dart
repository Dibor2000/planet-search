import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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

/// Provides the [OfflineTranslatorService] wired with [CTranslate2FfiBackend],
/// [GlossaryTranslator] fallback, [TranslationCacheRepository], and
/// [PatentDictionary].
final offlineTranslatorProvider =
    FutureProvider<OfflineTranslatorService>((ref) async {
  final packManager = await ref.watch(languagePackManagerProvider.future);
  final dictionary = await ref.watch(patentDictionaryProvider.future);
  final cacheRepository = ref.watch(translationCacheRepositoryProvider);

  final primaryBackend = CTranslate2FfiBackend(packManager: packManager);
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
