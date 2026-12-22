import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../features/settings/settings_controller.dart';
import 'database_provider.dart';

const String kGlossaryAssetPath =
    'assets/dictionaries/patent_glossary_ru_en.json';
const String kSynonymsEnAssetPath = 'assets/dictionaries/synonyms_en.json';
const String kSynonymsRuAssetPath = 'assets/dictionaries/synonyms_ru.json';
const String kIpcCpcIndexAssetPath = 'assets/dictionaries/ipc_cpc_index.json';
const String kRospatentSampleAssetPath = 'assets/data/rospatent_sample.csv';
const String kRospatentSoftwareSampleAssetPath =
    'assets/data/rospatent_software_sample.csv';

/// Optional API credentials for external patent registries (EPO OPS, USPTO, Rospatent).
@immutable
class ProviderApiCredentials {
  const ProviderApiCredentials({
    this.epoConsumerKey = const String.fromEnvironment('EPO_OPS_CONSUMER_KEY'),
    this.epoConsumerSecret =
        const String.fromEnvironment('EPO_OPS_CONSUMER_SECRET'),
    this.usptoPatentsViewApiKey =
        const String.fromEnvironment('USPTO_PATENTSVIEW_API_KEY'),
    this.usptoOdpApiKey = const String.fromEnvironment('USPTO_ODP_API_KEY'),
    this.rospatentApiToken =
        const String.fromEnvironment('ROSPATENT_API_TOKEN'),
  });

  final String epoConsumerKey;
  final String epoConsumerSecret;
  final String usptoPatentsViewApiKey;
  final String usptoOdpApiKey;
  final String rospatentApiToken;

  bool get hasEpoCredentials =>
      epoConsumerKey.trim().isNotEmpty && epoConsumerSecret.trim().isNotEmpty;

  bool get hasUsptoCredentials =>
      usptoPatentsViewApiKey.trim().isNotEmpty ||
      usptoOdpApiKey.trim().isNotEmpty;

  bool get hasRospatentToken => rospatentApiToken.trim().isNotEmpty;
}

/// Provides API credentials for optional online patent providers.
final providerApiCredentialsProvider = Provider<ProviderApiCredentials>((ref) {
  return const ProviderApiCredentials();
});

/// Loads the bundled RU/EN glossary, synonym groups, and IPC/CPC index from assets.
final patentDictionaryProvider = FutureProvider<PatentDictionary>((ref) async {
  final bundles = await Future.wait<String>(<Future<String>>[
    rootBundle.loadString(kGlossaryAssetPath),
    rootBundle.loadString(kSynonymsEnAssetPath),
    rootBundle.loadString(kSynonymsRuAssetPath),
    rootBundle.loadString(kIpcCpcIndexAssetPath),
  ]);

  return PatentDictionary.fromJsonStrings(
    glossaryJson: bundles[0],
    synonymsEnJson: bundles[1],
    synonymsRuJson: bundles[2],
    ipcCpcJson: bundles[3],
  );
});

/// Callback signature for querying available models from a user-supplied AI provider.
typedef AiModelsFetcher = Future<List<AiProviderModelInfo>> Function({
  required String providerUrl,
  required String apiKey,
});

/// Provides the injectable [AiModelsFetcher] backed by [CustomAiProvider.listModels].
final aiModelsFetcherProvider = Provider<AiModelsFetcher>((ref) {
  return ({required String providerUrl, required String apiKey}) async {
    final provider = CustomAiProvider(baseUrl: providerUrl, apiKey: apiKey);
    try {
      return await provider.listModels();
    } finally {
      provider.close();
    }
  };
});

/// Provides the local query analysis, translation, classification, and ranking service,
/// optionally enhanced with a user-configured AI provider (BYOK) when enabled in Settings.
final queryPreparationServiceProvider =
    FutureProvider<QueryPreparationService>((ref) async {
  final dictionary = await ref.watch(patentDictionaryProvider.future);
  final settings = await ref.watch(settingsControllerProvider.future);
  final aiUrl = settings.aiProviderUrl.trim();
  final aiKey = settings.aiProviderApiKey.trim();
  final aiModel = settings.aiProviderModel.trim();
  final useCustomAi = settings.aiMode == AiMode.byok &&
      CustomAiProvider.isValidProviderUrl(aiUrl) &&
      aiKey.isNotEmpty &&
      settings.aiTaskSearch;
  CustomAiProvider? aiProvider;
  if (useCustomAi) {
    aiProvider = CustomAiProvider(
      baseUrl: aiUrl,
      apiKey: aiKey,
      model: aiModel,
    );
    ref.onDispose(aiProvider.close);
  }
  final targetLanguages = settings.searchLanguages.isEmpty
      ? QueryPreparationService.defaultTargetLanguages
      : settings.searchLanguages.toList(growable: false);
  final freeTranslator = FreeQueryTranslator();
  ref.onDispose(freeTranslator.close);
  return QueryPreparationService(
    dictionary: dictionary,
    aiProvider: aiProvider,
    freeTranslator: freeTranslator,
    targetLanguages: targetLanguages,
  );
});

/// Builds active [PatentProvider] instances from settings, bundled data, and API keys.
final patentProvidersProvider =
    FutureProvider<List<PatentProvider>>((ref) async {
  final settings = await ref.watch(settingsControllerProvider.future);
  final cacheRepo = ref.watch(patentCacheRepositoryProvider);
  final credentials = ref.watch(providerApiCredentialsProvider);

  final providers = <PatentProvider>[];

  if (settings.enabledSources.contains(GooglePatentsProvider.providerId)) {
    final googlePatents = GooglePatentsProvider();
    ref.onDispose(googlePatents.close);
    providers.add(CachedPatentProvider(googlePatents, cacheRepo));
  }

  if (settings.enabledSources.contains(RospatentApiProvider.providerId)) {
    final rospatentToken = settings.rospatentApiToken.trim().isNotEmpty
        ? settings.rospatentApiToken.trim()
        : credentials.rospatentApiToken.trim();
    final rospatentApi = RospatentApiProvider(
      accessToken: rospatentToken.isEmpty ? null : rospatentToken,
    );
    ref.onDispose(rospatentApi.close);
    providers.add(CachedPatentProvider(rospatentApi, cacheRepo));
  }

  if (settings.enabledSources.contains(OpenAlexOnlineProvider.providerId)) {
    final openAlex = OpenAlexOnlineProvider();
    ref.onDispose(openAlex.close);
    providers.add(CachedPatentProvider(openAlex, cacheRepo));
  }

  if (settings.enabledSources.contains(CrossRefPatentProvider.providerId)) {
    final crossRef = CrossRefPatentProvider();
    ref.onDispose(crossRef.close);
    providers.add(CachedPatentProvider(crossRef, cacheRepo));
  }

  if (settings.enabledSources.contains(ArxivPatentProvider.providerId)) {
    final arxiv = ArxivPatentProvider();
    ref.onDispose(arxiv.close);
    providers.add(CachedPatentProvider(arxiv, cacheRepo));
  }

  if (settings.enabledSources.contains(ZenodoPatentProvider.providerId)) {
    final zenodo = ZenodoPatentProvider();
    ref.onDispose(zenodo.close);
    providers.add(CachedPatentProvider(zenodo, cacheRepo));
  }

  for (final registryId in kInternationalRegistryIds) {
    if (!settings.enabledSources.contains(registryId)) continue;
    final provider = createInternationalRegistryProvider(registryId);
    if (provider is InternationalRegistryProvider) {
      ref.onDispose(provider.close);
    } else if (provider is PubMedPatentProvider) {
      ref.onDispose(provider.close);
    }
    providers.add(CachedPatentProvider(provider, cacheRepo));
  }

  if (settings.enabledSources.contains(RospatentOpenDataProvider.providerId)) {
    final csvContent = await rootBundle.loadString(kRospatentSampleAssetPath);
    final rospatent = RospatentOpenDataProvider.fromCsv(csvContent);
    providers.add(CachedPatentProvider(rospatent, cacheRepo));
  }

  final epoKey = settings.epoConsumerKey.trim().isNotEmpty
      ? settings.epoConsumerKey.trim()
      : credentials.epoConsumerKey.trim();
  final epoSecret = settings.epoConsumerSecret.trim().isNotEmpty
      ? settings.epoConsumerSecret.trim()
      : credentials.epoConsumerSecret.trim();
  if (settings.enabledSources.contains(EpoOpsPatentProvider.providerId) &&
      epoKey.isNotEmpty &&
      epoSecret.isNotEmpty) {
    final epo = EpoOpsPatentProvider(
      consumerKey: epoKey,
      consumerSecret: epoSecret,
    );
    ref.onDispose(epo.close);
    providers.add(CachedPatentProvider(epo, cacheRepo));
  }

  final usptoPvKey = settings.usptoPatentsViewApiKey.trim().isNotEmpty
      ? settings.usptoPatentsViewApiKey.trim()
      : credentials.usptoPatentsViewApiKey.trim();
  final usptoOdpKey = settings.usptoOdpApiKey.trim().isNotEmpty
      ? settings.usptoOdpApiKey.trim()
      : credentials.usptoOdpApiKey.trim();
  if (settings.enabledSources.contains(UsptoPatentProvider.providerId) &&
      (usptoPvKey.isNotEmpty || usptoOdpKey.isNotEmpty)) {
    final uspto = UsptoPatentProvider(
      patentsViewApiKey: usptoPvKey.isEmpty ? null : usptoPvKey,
      odpApiKey: usptoOdpKey.isEmpty ? null : usptoOdpKey,
    );
    ref.onDispose(uspto.close);
    providers.add(CachedPatentProvider(uspto, cacheRepo));
  }

  for (final site in settings.customSites) {
    if (!site.enabled) continue;
    final customProvider = CustomSitePatentProvider(site);
    ref.onDispose(customProvider.close);
    providers.add(CachedPatentProvider(customProvider, cacheRepo));
  }

  return List<PatentProvider>.unmodifiable(providers);
});

/// Provides the federated copyright/non-patent literature search service
/// (Rospatent software/databases CSV + CrossRef + OpenLibrary).
final copyrightSearchServiceProvider =
    FutureProvider<FederatedCopyrightSearchService>((ref) async {
  final csvContent =
      await rootBundle.loadString(kRospatentSoftwareSampleAssetPath);
  final rospatentSoftware = RospatentSoftwareProvider.fromCsv(csvContent);
  final crossRef = CrossRefCopyrightProvider();
  final openLibrary = OpenLibraryCopyrightProvider();
  ref.onDispose(() {
    crossRef.dispose();
    openLibrary.dispose();
  });

  return FederatedCopyrightSearchService(<CopyrightProvider>[
    rospatentSoftware,
    crossRef,
    openLibrary,
  ]);
});

/// Provides the local preliminary patentability analyzer.
final patentabilityAnalyzerProvider = Provider<PatentabilityAnalyzer>((ref) {
  return const PatentabilityAnalyzer();
});
