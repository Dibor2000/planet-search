import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/database_provider.dart';

/// Supported default search language codes exposed in Settings.
const List<String> kAvailableSearchLanguages = <String>[
  'en',
  'ru',
  'zh',
  'ja',
  'ko',
  'de',
  'fr',
  'es',
];

/// Supported default patent office / country codes exposed in Settings.
const List<String> kAvailableSearchCountries = <String>[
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
];

/// Supported patent data source identifiers exposed in Settings.
const List<String> kAvailablePatentSources = <String>[
  'google_patents',
  'rospatent_api',
  'openalex',
  'crossref',
  'arxiv',
  'zenodo',
  ...kInternationalRegistryIds,
  'epo_ops',
  'uspto',
  'rospatent_opendata',
];

/// Persisted application preferences for search, sources, translation, and AI.
@immutable
class AppSettingsState {
  const AppSettingsState({
    this.autoTranslate = true,
    this.showVpnHints = true,
    this.vpnBannerDismissedDate,
    this.searchLanguages = defaultSearchLanguages,
    this.searchCountries = defaultSearchCountries,
    this.enabledSources = defaultEnabledSources,
    this.aiMode = AiMode.local,
    this.aiTaskTranslation = true,
    this.aiTaskSearch = true,
    this.epoConsumerKey = '',
    this.epoConsumerSecret = '',
    this.usptoPatentsViewApiKey = '',
    this.usptoOdpApiKey = '',
    this.rospatentApiToken = '',
    this.aiProviderUrl = '',
    this.aiProviderApiKey = '',
    this.aiProviderModel = '',
    this.customSites = const <CustomSiteSource>[],
  });

  static const Set<String> defaultSearchLanguages = <String>{
    'en',
    'ru',
    'zh',
    'ja',
    'ko',
    'de',
    'fr',
    'es',
  };
  static const Set<String> defaultSearchCountries = <String>{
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
  };
  static const Set<String> defaultEnabledSources = <String>{
    'google_patents',
    'rospatent_api',
    'openalex',
    'crossref',
    'arxiv',
    'zenodo',
    'osti_us',
    'nasa_ntrs',
    'pubmed_us',
    'clinicaltrials_us',
    'hal_fr',
    'econbiz_de',
    'datacite_de',
    'europe_pmc',
    'ukri_uk',
    'openaire_eu',
    'doaj',
    'cinii_jp',
    'open_canada',
    'csiro_au',
    'internet_archive',
    'plos',
    'epo_ops',
    'uspto',
    'rospatent_opendata',
  };

  final bool autoTranslate;
  final bool showVpnHints;
  final String? vpnBannerDismissedDate;
  final Set<String> searchLanguages;
  final Set<String> searchCountries;
  final Set<String> enabledSources;
  final AiMode aiMode;
  final bool aiTaskTranslation;
  final bool aiTaskSearch;
  final String epoConsumerKey;
  final String epoConsumerSecret;
  final String usptoPatentsViewApiKey;
  final String usptoOdpApiKey;
  final String rospatentApiToken;
  final String aiProviderUrl;
  final String aiProviderApiKey;
  final String aiProviderModel;
  final List<CustomSiteSource> customSites;

  /// Returns whether VPN/partial-result banners should currently be shown.
  ///
  /// Returns `false` when disabled in Settings or already dismissed via `×`
  /// on the same local calendar day (`now ?? DateTime.now()`).
  bool shouldShowVpnBanner({DateTime? now}) {
    if (!showVpnHints) return false;
    final dismissed = vpnBannerDismissedDate?.trim();
    if (dismissed == null || dismissed.isEmpty) return true;
    return dismissed != formatLocalDateKey(now ?? DateTime.now());
  }

  /// Formats [date] as local calendar `YYYY-MM-DD`.
  static String formatLocalDateKey(DateTime date) {
    final local = date.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  AppSettingsState copyWith({
    bool? autoTranslate,
    bool? showVpnHints,
    String? vpnBannerDismissedDate,
    bool clearVpnBannerDismissedDate = false,
    Set<String>? searchLanguages,
    Set<String>? searchCountries,
    Set<String>? enabledSources,
    AiMode? aiMode,
    bool? aiTaskTranslation,
    bool? aiTaskSearch,
    String? epoConsumerKey,
    String? epoConsumerSecret,
    String? usptoPatentsViewApiKey,
    String? usptoOdpApiKey,
    String? rospatentApiToken,
    String? aiProviderUrl,
    String? aiProviderApiKey,
    String? aiProviderModel,
    List<CustomSiteSource>? customSites,
  }) {
    return AppSettingsState(
      autoTranslate: autoTranslate ?? this.autoTranslate,
      showVpnHints: showVpnHints ?? this.showVpnHints,
      vpnBannerDismissedDate: clearVpnBannerDismissedDate
          ? null
          : (vpnBannerDismissedDate ?? this.vpnBannerDismissedDate),
      searchLanguages: searchLanguages != null
          ? Set<String>.unmodifiable(searchLanguages)
          : this.searchLanguages,
      searchCountries: searchCountries != null
          ? Set<String>.unmodifiable(searchCountries)
          : this.searchCountries,
      enabledSources: enabledSources != null
          ? Set<String>.unmodifiable(enabledSources)
          : this.enabledSources,
      aiMode: aiMode ?? this.aiMode,
      aiTaskTranslation: aiTaskTranslation ?? this.aiTaskTranslation,
      aiTaskSearch: aiTaskSearch ?? this.aiTaskSearch,
      epoConsumerKey: epoConsumerKey ?? this.epoConsumerKey,
      epoConsumerSecret: epoConsumerSecret ?? this.epoConsumerSecret,
      usptoPatentsViewApiKey:
          usptoPatentsViewApiKey ?? this.usptoPatentsViewApiKey,
      usptoOdpApiKey: usptoOdpApiKey ?? this.usptoOdpApiKey,
      rospatentApiToken: rospatentApiToken ?? this.rospatentApiToken,
      aiProviderUrl: aiProviderUrl ?? this.aiProviderUrl,
      aiProviderApiKey: aiProviderApiKey ?? this.aiProviderApiKey,
      aiProviderModel: aiProviderModel ?? this.aiProviderModel,
      customSites: customSites != null
          ? List<CustomSiteSource>.unmodifiable(customSites)
          : this.customSites,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettingsState &&
        other.autoTranslate == autoTranslate &&
        other.showVpnHints == showVpnHints &&
        other.vpnBannerDismissedDate == vpnBannerDismissedDate &&
        _setEquals(other.searchLanguages, searchLanguages) &&
        _setEquals(other.searchCountries, searchCountries) &&
        _setEquals(other.enabledSources, enabledSources) &&
        other.aiMode == aiMode &&
        other.aiTaskTranslation == aiTaskTranslation &&
        other.aiTaskSearch == aiTaskSearch &&
        other.epoConsumerKey == epoConsumerKey &&
        other.epoConsumerSecret == epoConsumerSecret &&
        other.usptoPatentsViewApiKey == usptoPatentsViewApiKey &&
        other.usptoOdpApiKey == usptoOdpApiKey &&
        other.rospatentApiToken == rospatentApiToken &&
        other.aiProviderUrl == aiProviderUrl &&
        other.aiProviderApiKey == aiProviderApiKey &&
        other.aiProviderModel == aiProviderModel &&
        _listEquals(other.customSites, customSites);
  }

  @override
  int get hashCode => Object.hash(
        autoTranslate,
        showVpnHints,
        vpnBannerDismissedDate,
        Object.hashAllUnordered(searchLanguages),
        Object.hashAllUnordered(searchCountries),
        Object.hashAllUnordered(enabledSources),
        aiMode,
        aiTaskTranslation,
        aiTaskSearch,
        epoConsumerKey,
        epoConsumerSecret,
        usptoPatentsViewApiKey,
        usptoOdpApiKey,
        rospatentApiToken,
        aiProviderUrl,
        aiProviderApiKey,
        aiProviderModel,
        Object.hashAll(customSites),
      );

  static bool _setEquals(Set<String> a, Set<String> b) {
    return a.length == b.length && a.containsAll(b);
  }

  static bool _listEquals<T>(List<T> a, List<T> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Manages reading, optimistic updating, and persisting settings in SQLite.
class SettingsController extends AsyncNotifier<AppSettingsState> {
  static const String autoTranslateKey = 'auto_translate';
  static const String showVpnHintsKey = 'show_vpn_hints';
  static const String vpnBannerDismissedDateKey = 'vpn_banner_dismissed_date';
  static const String defaultSearchLanguagesKey = 'default_search_languages';
  static const String defaultSearchCountriesKey = 'default_search_countries';
  static const String enabledSourcesKey = 'enabled_sources';
  static const String sourcesMigratedV2Key = 'sources_migrated_v2';
  static const String sourcesMigratedV3Key = 'sources_migrated_v3';
  static const String sourcesMigratedV4Key = 'sources_migrated_v4';
  static const String sourcesMigratedV5Key = 'sources_migrated_v5';
  static const String customSitesKey = 'custom_search_sites';
  static const String aiModeKey = 'ai_mode';
  static const String aiTaskTranslationKey = 'ai_task_translation';
  static const String aiTaskSearchKey = 'ai_task_search';
  static const String epoConsumerKeySetting = 'api_key_epo_consumer_key';
  static const String epoConsumerSecretSetting = 'api_key_epo_consumer_secret';
  static const String usptoPatentsViewApiKeySetting =
      'api_key_uspto_patentsview';
  static const String usptoOdpApiKeySetting = 'api_key_uspto_odp';
  static const String rospatentApiTokenSetting = 'api_key_rospatent_token';
  static const String aiProviderUrlSetting = 'ai_provider_url';
  static const String aiProviderApiKeySetting = 'api_key_ai_provider';
  static const String aiProviderModelSetting = 'ai_provider_model';
  static const String legacyGeminiApiKeySetting = 'api_key_gemini';

  @override
  Future<AppSettingsState> build() async {
    final repo = ref.watch(settingsRepositoryProvider);
    final raw = await repo.getAllSettings();

    var searchCountries = _decodeStringSet(
      raw[defaultSearchCountriesKey],
      fallback: AppSettingsState.defaultSearchCountries,
    );
    var enabledSources = _decodeStringSet(
      raw[enabledSourcesKey],
      fallback: AppSettingsState.defaultEnabledSources,
    );
    if (raw[sourcesMigratedV5Key] != 'true') {
      final migratedSources = Set<String>.from(enabledSources)
        ..addAll(kAvailablePatentSources);
      final migratedCountries = Set<String>.from(searchCountries)
        ..addAll(const <String>['FR', 'GB', 'CA', 'AU']);
      enabledSources = migratedSources;
      searchCountries = migratedCountries;
      await repo.setSetting(
        enabledSourcesKey,
        _encodeStringSet(migratedSources),
      );
      await repo.setSetting(
        defaultSearchCountriesKey,
        _encodeStringSet(migratedCountries),
      );
      await repo.setSetting(sourcesMigratedV2Key, 'true');
      await repo.setSetting(sourcesMigratedV3Key, 'true');
      await repo.setSetting(sourcesMigratedV4Key, 'true');
      await repo.setSetting(sourcesMigratedV5Key, 'true');
    }

    return AppSettingsState(
      autoTranslate: _decodeBool(raw[autoTranslateKey], fallback: true),
      showVpnHints: _decodeBool(raw[showVpnHintsKey], fallback: true),
      vpnBannerDismissedDate: _nonEmptyTrimmed(raw[vpnBannerDismissedDateKey]),
      searchLanguages: Set<String>.unmodifiable(
        _decodeStringSet(
          raw[defaultSearchLanguagesKey],
          fallback: AppSettingsState.defaultSearchLanguages,
        ),
      ),
      searchCountries: Set<String>.unmodifiable(searchCountries),
      enabledSources: Set<String>.unmodifiable(enabledSources),
      aiMode: _decodeAiMode(raw[aiModeKey]),
      aiTaskTranslation: _decodeBool(
        raw[aiTaskTranslationKey],
        fallback: true,
      ),
      aiTaskSearch: _decodeBool(raw[aiTaskSearchKey], fallback: true),
      epoConsumerKey: (raw[epoConsumerKeySetting] ?? '').trim(),
      epoConsumerSecret: (raw[epoConsumerSecretSetting] ?? '').trim(),
      usptoPatentsViewApiKey: (raw[usptoPatentsViewApiKeySetting] ?? '').trim(),
      usptoOdpApiKey: (raw[usptoOdpApiKeySetting] ?? '').trim(),
      rospatentApiToken: (raw[rospatentApiTokenSetting] ?? '').trim(),
      aiProviderUrl: (raw[aiProviderUrlSetting] ?? '').trim(),
      aiProviderApiKey: (raw[aiProviderApiKeySetting] ?? '').trim().isNotEmpty
          ? (raw[aiProviderApiKeySetting] ?? '').trim()
          : (raw[legacyGeminiApiKeySetting] ?? '').trim(),
      aiProviderModel: (raw[aiProviderModelSetting] ?? '').trim(),
      customSites: List<CustomSiteSource>.unmodifiable(
        _decodeCustomSites(raw[customSitesKey]),
      ),
    );
  }

  /// Enables or disables automatic translation of foreign patent results.
  Future<void> setAutoTranslate(bool value) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(current.copyWith(autoTranslate: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(autoTranslateKey, value.toString());
  }

  /// Enables or disables VPN reminder banners across search and language packs.
  Future<void> setShowVpnHints(bool value) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(current.copyWith(showVpnHints: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(showVpnHintsKey, value.toString());
  }

  /// Dismisses the partial-results VPN banner until the next calendar day.
  Future<void> dismissVpnBannerForToday({DateTime? now}) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final todayKey = AppSettingsState.formatLocalDateKey(now ?? DateTime.now());
    state = AsyncData(current.copyWith(vpnBannerDismissedDate: todayKey));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(vpnBannerDismissedDateKey, todayKey);
  }

  /// Toggles a default search language code (`en`, `ru`, `zh`, etc.).
  Future<void> toggleSearchLanguage(String languageCode) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final updated = _toggledSet(
      current.searchLanguages,
      languageCode.trim().toLowerCase(),
    );
    state = AsyncData(current.copyWith(searchLanguages: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(defaultSearchLanguagesKey, _encodeStringSet(updated));
  }

  /// Toggles a default patent office / country code (`WO`, `EP`, `US`, `RU`, etc.).
  Future<void> toggleSearchCountry(String countryCode) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final updated = _toggledSet(
      current.searchCountries,
      countryCode.trim().toUpperCase(),
    );
    state = AsyncData(current.copyWith(searchCountries: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(defaultSearchCountriesKey, _encodeStringSet(updated));
  }

  /// Toggles an active patent data source.
  Future<void> toggleSource(String sourceId) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final updated = _toggledSet(current.enabledSources, sourceId.trim());
    state = AsyncData(current.copyWith(enabledSources: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(enabledSourcesKey, _encodeStringSet(updated));
  }

  /// Adds a user-configured external search site and persists it as JSON.
  Future<void> addCustomSite({
    required String name,
    required String urlTemplate,
  }) async {
    final trimmedName = name.trim();
    final trimmedUrl = urlTemplate.trim();
    if (trimmedName.isEmpty || trimmedUrl.isEmpty) {
      return;
    }
    final current = state.valueOrNull ?? const AppSettingsState();
    final newSite = CustomSiteSource(
      id: 'site_${DateTime.now().toUtc().microsecondsSinceEpoch}',
      name: trimmedName,
      urlTemplate: trimmedUrl,
      enabled: true,
    );
    final updated = List<CustomSiteSource>.unmodifiable(
      <CustomSiteSource>[...current.customSites, newSite],
    );
    state = AsyncData(current.copyWith(customSites: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(customSitesKey, _encodeCustomSites(updated));
  }

  /// Toggles whether a [CustomSiteSource] is active during patent search.
  Future<void> toggleCustomSite(String id) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final updated = List<CustomSiteSource>.unmodifiable(
      current.customSites.map(
        (site) => site.id == id ? site.copyWith(enabled: !site.enabled) : site,
      ),
    );
    state = AsyncData(current.copyWith(customSites: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(customSitesKey, _encodeCustomSites(updated));
  }

  /// Removes a [CustomSiteSource] by its [id].
  Future<void> removeCustomSite(String id) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    final updated = List<CustomSiteSource>.unmodifiable(
      current.customSites.where((site) => site.id != id),
    );
    state = AsyncData(current.copyWith(customSites: updated));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(customSitesKey, _encodeCustomSites(updated));
  }

  /// Saves optional API credentials for EPO OPS, USPTO, and Rospatent API.
  Future<void> saveApiKeys({
    required String epoConsumerKey,
    required String epoConsumerSecret,
    required String usptoPatentsViewApiKey,
    required String usptoOdpApiKey,
    required String rospatentApiToken,
  }) async {
    final trimmedEpoKey = epoConsumerKey.trim();
    final trimmedEpoSecret = epoConsumerSecret.trim();
    final trimmedUsptoPv = usptoPatentsViewApiKey.trim();
    final trimmedUsptoOdp = usptoOdpApiKey.trim();
    final trimmedRospatent = rospatentApiToken.trim();

    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(
      current.copyWith(
        epoConsumerKey: trimmedEpoKey,
        epoConsumerSecret: trimmedEpoSecret,
        usptoPatentsViewApiKey: trimmedUsptoPv,
        usptoOdpApiKey: trimmedUsptoOdp,
        rospatentApiToken: trimmedRospatent,
      ),
    );

    final repo = ref.read(settingsRepositoryProvider);
    await Future.wait<void>(<Future<void>>[
      repo.setSetting(epoConsumerKeySetting, trimmedEpoKey),
      repo.setSetting(epoConsumerSecretSetting, trimmedEpoSecret),
      repo.setSetting(usptoPatentsViewApiKeySetting, trimmedUsptoPv),
      repo.setSetting(usptoOdpApiKeySetting, trimmedUsptoOdp),
      repo.setSetting(rospatentApiTokenSetting, trimmedRospatent),
    ]);
  }

  /// Saves the custom AI provider endpoint URL, API key (excluded from
  /// `.patdata` exports), and optional model identifier.
  Future<void> saveAiProviderConfig({
    required String providerUrl,
    required String apiKey,
    String model = '',
  }) async {
    final trimmedUrl = providerUrl.trim();
    final trimmedKey = apiKey.trim();
    final trimmedModel = model.trim();
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(
      current.copyWith(
        aiProviderUrl: trimmedUrl,
        aiProviderApiKey: trimmedKey,
        aiProviderModel: trimmedModel,
      ),
    );
    final repo = ref.read(settingsRepositoryProvider);
    await Future.wait<void>(<Future<void>>[
      repo.setSetting(aiProviderUrlSetting, trimmedUrl),
      repo.setSetting(aiProviderApiKeySetting, trimmedKey),
      repo.setSetting(aiProviderModelSetting, trimmedModel),
      repo.setSetting(legacyGeminiApiKeySetting, ''),
    ]);
  }

  /// Updates the active [AiMode] ([AiMode.local] and [AiMode.byok] are supported).
  Future<void> setAiMode(AiMode mode) async {
    if (mode != AiMode.local && mode != AiMode.byok) {
      return;
    }
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(current.copyWith(aiMode: mode));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(aiModeKey, mode.name);
  }

  /// Enables or disables AI-assisted translation refinement.
  Future<void> setAiTaskTranslation(bool value) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(current.copyWith(aiTaskTranslation: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(aiTaskTranslationKey, value.toString());
  }

  /// Enables or disables AI-assisted semantic search and query expansion.
  Future<void> setAiTaskSearch(bool value) async {
    final current = state.valueOrNull ?? const AppSettingsState();
    state = AsyncData(current.copyWith(aiTaskSearch: value));
    await ref
        .read(settingsRepositoryProvider)
        .setSetting(aiTaskSearchKey, value.toString());
  }

  /// Removes all search history entries (including pinned queries) and saved
  /// recent search snapshots from SQLite (preserving favorites).
  Future<void> clearHistory() async {
    await ref
        .read(searchHistoryRepositoryProvider)
        .clearAll(keepPinned: false);
    await ref.read(localSearchSnapshotStoreProvider).clearSearchSnapshots();
  }

  /// Clears cached translations and purges expired patent cache entries.
  Future<void> clearCache() async {
    await ref.read(translationCacheRepositoryProvider).clearAll();
    await ref.read(patentCacheRepositoryProvider).purgeExpired();
  }

  static Set<String> _toggledSet(Set<String> source, String item) {
    if (item.isEmpty) {
      return source;
    }
    final next = Set<String>.from(source);
    if (!next.add(item)) {
      next.remove(item);
    }
    return Set<String>.unmodifiable(next);
  }

  static bool _decodeBool(String? raw, {required bool fallback}) {
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    return fallback;
  }

  static String? _nonEmptyTrimmed(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static Set<String> _decodeStringSet(
    String? raw, {
    required Set<String> fallback,
  }) {
    if (raw == null) {
      return fallback;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toSet();
      }
    } on FormatException {
      // Fall back to comma-separated values if non-JSON text was stored.
    }
    final parts = raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    return parts.isEmpty ? fallback : parts;
  }

  static String _encodeStringSet(Set<String> values) {
    final sorted = values.toList()..sort();
    return jsonEncode(sorted);
  }

  static List<CustomSiteSource> _decodeCustomSites(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const <CustomSiteSource>[];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <CustomSiteSource>[];
      }
      final sites = <CustomSiteSource>[];
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) {
          sites.add(CustomSiteSource.fromJson(entry));
        } else if (entry is Map) {
          sites.add(
            CustomSiteSource.fromJson(
              entry.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
      return sites;
    } catch (_) {
      return const <CustomSiteSource>[];
    }
  }

  static String _encodeCustomSites(List<CustomSiteSource> sites) {
    return jsonEncode(sites.map((s) => s.toJson()).toList(growable: false));
  }

  static AiMode _decodeAiMode(String? raw) {
    for (final mode in AiMode.values) {
      if (mode.name == raw) {
        return mode;
      }
    }
    return AiMode.local;
  }
}

/// Global provider for application settings backed by [SettingsRepository].
final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppSettingsState>(
  SettingsController.new,
);
