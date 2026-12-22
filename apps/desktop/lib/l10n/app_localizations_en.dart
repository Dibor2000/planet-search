// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Patent Search';

  @override
  String get emptyStateTitle => 'Workspace is ready';

  @override
  String get emptyStateMessage =>
      'Local search, analysis, and translation of patent documents.';

  @override
  String get themeLabel => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeToggleToDark => 'Switch to dark theme';

  @override
  String get themeToggleToLight => 'Switch to light theme';

  @override
  String get languageLabel => 'Language';

  @override
  String get languageRu => 'RU';

  @override
  String get languageEn => 'EN';

  @override
  String get openComponentGallery => 'Component Gallery';

  @override
  String get galleryTitle => 'Design System Gallery';

  @override
  String get gallerySubtitle =>
      'Interactive showcase of the 10 core UI components';

  @override
  String get galleryBackToHome => 'Back to home';

  @override
  String get gallerySectionButtons => 'Buttons (AppButton)';

  @override
  String get gallerySectionSearch => 'Search Field (AppSearchField)';

  @override
  String get gallerySectionModes => 'Mode Chips (ModeChip)';

  @override
  String get gallerySectionStatuses => 'Status Badges (StatusBadge)';

  @override
  String get gallerySectionMatchScore =>
      'Match Score Indicators (MatchScoreIndicator)';

  @override
  String get gallerySectionPatentCard => 'Patent Card (PatentCardPlaceholder)';

  @override
  String get gallerySectionDialog => 'Dialog (AppDialog)';

  @override
  String get gallerySectionTooltips => 'Tooltips (AppTooltip)';

  @override
  String get gallerySectionEmptyState => 'Empty State (EmptyState)';

  @override
  String get gallerySectionSkeletons =>
      'Skeleton Loaders (SkeletonBox & PatentCardSkeleton)';

  @override
  String get galleryButtonPrimary => 'Primary';

  @override
  String get galleryButtonSecondary => 'Secondary';

  @override
  String get galleryButtonGhost => 'Ghost';

  @override
  String get galleryButtonDanger => 'Danger';

  @override
  String get galleryButtonSmall => 'Small';

  @override
  String get galleryButtonMedium => 'Medium';

  @override
  String get galleryButtonLarge => 'Large';

  @override
  String get galleryButtonLoading => 'Loading';

  @override
  String get galleryButtonDisabled => 'Disabled';

  @override
  String get galleryButtonExpanded => 'Full width';

  @override
  String galleryButtonClicked(String label) {
    return 'Button pressed: $label';
  }

  @override
  String get gallerySearchHint =>
      'Search by patent number, IPC, or keywords...';

  @override
  String gallerySearchQueryLabel(String query) {
    return 'Current query: $query';
  }

  @override
  String get gallerySearchEmptyQuery => 'Query is empty';

  @override
  String get gallerySearchActionLabel => 'Search';

  @override
  String get modeKeywordSearch => 'Keyword search';

  @override
  String get modeSemanticSearch => 'Semantic search';

  @override
  String get modeImageSearch => 'Drawing search';

  @override
  String get modeSoonLabel => 'Soon';

  @override
  String get modeImageSoonTooltip =>
      'Drawing search will be available in an upcoming release';

  @override
  String gallerySelectedMode(String mode) {
    return 'Selected mode: $mode';
  }

  @override
  String get statusActive => 'Active';

  @override
  String get statusPending => 'Pending';

  @override
  String get statusExpired => 'Expired';

  @override
  String get statusRevoked => 'Revoked';

  @override
  String get statusUnknown => 'Unknown';

  @override
  String get matchScoreLabel => 'Match';

  @override
  String get matchScoreHigh => 'High (92%)';

  @override
  String get matchScoreMedium => 'Medium (64%)';

  @override
  String get matchScoreLow => 'Low (28%)';

  @override
  String get galleryPatentSampleTitle =>
      'Method for local vector indexing and patent claim retrieval with hybrid ranking';

  @override
  String get galleryPatentSampleSummary =>
      'The invention relates to information retrieval systems providing fast offline search across patent claims and descriptions with explainable match ranking and local drawing caching.';

  @override
  String get galleryPatentSampleCountry => 'US';

  @override
  String get galleryPatentSampleNumber => 'US 11,842,019 B2';

  @override
  String get galleryPatentSampleDate => '2024-03-18';

  @override
  String galleryPatentCardTapped(String number) {
    return 'Opened card: $number';
  }

  @override
  String get galleryPatentImageLabel => 'Figure 1';

  @override
  String get galleryDialogTrigger => 'Open Dialog';

  @override
  String get galleryDialogDangerTrigger => 'Open Danger Dialog';

  @override
  String get galleryDialogTitle => 'Confirm Action';

  @override
  String get galleryDialogContent =>
      'The local search index will be rebuilt from cached documents. Original patent files will not be modified.';

  @override
  String get galleryDialogDangerTitle => 'Delete local cache?';

  @override
  String get galleryDialogDangerContent =>
      'All cached segments and vector indices will be permanently removed.';

  @override
  String get galleryDialogConfirm => 'Confirm';

  @override
  String get galleryDialogDelete => 'Delete';

  @override
  String get galleryDialogCancel => 'Cancel';

  @override
  String get galleryDialogResultConfirmed => 'Dialog confirmed';

  @override
  String get galleryDialogResultCancelled => 'Dialog cancelled';

  @override
  String get galleryTooltipTarget => 'Hover or focus here';

  @override
  String get galleryTooltipMessage =>
      'Compact design-system tooltip with crisp contrast';

  @override
  String get galleryTooltipSecondaryTarget => 'Keyboard shortcut';

  @override
  String get galleryTooltipSecondaryMessage =>
      'Press Escape to clear or unfocus the search field';

  @override
  String get galleryEmptyTitle => 'No patents found';

  @override
  String get galleryEmptyDescription =>
      'Try adjusting your keywords, clearing country filters, or widening the date range.';

  @override
  String get galleryEmptyAction => 'Reset filters';

  @override
  String get galleryEmptyActionTriggered => 'Filters reset';

  @override
  String get gallerySkeletonBoxLabel => 'SkeletonBox primitives';

  @override
  String get gallerySkeletonCardLabel => 'PatentCardSkeleton placeholder';

  @override
  String get welcomeTitle => 'Welcome to Patent Search';

  @override
  String get welcomeSubtitle =>
      'Local-first workspace for patent search, analysis, and translation. Your data stays encrypted on this device.';

  @override
  String get welcomeContinueAsGuest => 'Continue as Guest';

  @override
  String get welcomeGuestHint =>
      'Start immediately without an account — all searches, favorites, and notes are stored locally.';

  @override
  String get welcomeRemoteAuthDivider => 'Cloud accounts';

  @override
  String get welcomeAuthYandex => 'Sign in with Yandex ID';

  @override
  String get welcomeAuthEmail => 'Sign in with Email';

  @override
  String get welcomeRemoteAuthSoonTooltip =>
      'Remote sign-in and cloud sync will be available in v2';

  @override
  String get homeGuestProfileLabel => 'Local guest';

  @override
  String get homeHistoryTitle => 'Search history';

  @override
  String get homeHistorySearchHint => 'Filter history...';

  @override
  String get homeHistoryGroupPinned => 'Pinned';

  @override
  String get homeHistoryGroupToday => 'Today';

  @override
  String get homeHistoryGroupYesterday => 'Yesterday';

  @override
  String get homeHistoryGroupEarlier => 'Earlier';

  @override
  String get homeHistoryEmptyTitle => 'No searches yet';

  @override
  String get homeHistoryEmptyFilter => 'No matching history entries';

  @override
  String get homeHistoryCollapseTooltip => 'Collapse history';

  @override
  String get homeHistoryExpandTooltip => 'Expand history';

  @override
  String get homeHistoryMenuTooltip => 'Open search history';

  @override
  String get homeHistoryPinTooltip => 'Pin query';

  @override
  String get homeHistoryUnpinTooltip => 'Unpin query';

  @override
  String get homeHistoryDeleteTooltip => 'Delete entry';

  @override
  String homeHistoryResultCount(int count) {
    return '$count results';
  }

  @override
  String get homeSettingsTooltip => 'Settings';

  @override
  String get homeDialogClose => 'Close';

  @override
  String get homeSearchHint =>
      'Enter keywords, patent number, or technical problem...';

  @override
  String get homeSearchClearTooltip => 'Clear search';

  @override
  String get homeSearchSubmitLabel => 'Search';

  @override
  String get searchModeStandard => 'Standard';

  @override
  String get searchModeAdvanced => 'Advanced';

  @override
  String get searchModePatentability => 'Patentability';

  @override
  String get searchModeCopyright => 'Copyright';

  @override
  String get searchModeByNumber => 'By Number';

  @override
  String get searchModeSoonTooltip =>
      'This search mode will be available in a future stage';

  @override
  String get homeResultsPreviewHeading => 'Results preview';

  @override
  String homeResultsPreviewSubtitle(String query, String mode) {
    return 'Query: \"$query\" · Mode: $mode (mock preview — search providers connect in Stage 7)';
  }

  @override
  String get homeResultsBackButton => 'New search';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsBackToHome => 'Back';

  @override
  String get settingsSectionGeneral => 'General';

  @override
  String get settingsSectionSearchSources => 'Search & Sources';

  @override
  String get settingsSectionAi => 'AI';

  @override
  String get settingsSectionDataCache => 'Data & Cache';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsGeneralSubtitle =>
      'Appearance, interface language, and automatic translation defaults.';

  @override
  String get settingsThemeDescription =>
      'Choose light, dark, or match your system appearance.';

  @override
  String get settingsLanguageDescription =>
      'Switch the application interface between Russian and English.';

  @override
  String get settingsAutoTranslateTitle => 'Auto-translate results';

  @override
  String get settingsAutoTranslateDescription =>
      'Automatically translate foreign patent abstracts and claims into your interface language.';

  @override
  String get settingsSearchSourcesSubtitle =>
      'Default query languages, patent offices, and active data providers.';

  @override
  String get settingsSearchLanguagesTitle => 'Default search languages';

  @override
  String get settingsSearchLanguagesDescription =>
      'Languages used for query expansion and bilingual matching.';

  @override
  String get settingsSearchCountriesTitle =>
      'Default patent offices & countries';

  @override
  String get settingsSearchCountriesDescription =>
      'Jurisdictions pre-selected for new patent searches.';

  @override
  String get settingsEnabledSourcesTitle => 'Data sources';

  @override
  String get settingsEnabledSourcesDescription =>
      'Patent registries queried during search.';

  @override
  String get settingsSourceGooglePatents => 'Google Patents (Global)';

  @override
  String get settingsSourceGooglePatentsDescription =>
      'Free worldwide patents (US, EP, WO, CN, JP, KR, DE) with full claims, drawings, and PDFs without an API key.';

  @override
  String get settingsSourceCrossRef => 'CrossRef (Worldwide DOIs)';

  @override
  String get settingsSourceCrossRefDescription =>
      'Free international repository of research papers, prior art, and technical DOI metadata without an API key.';

  @override
  String get settingsSourceArxiv => 'arXiv (Preprints)';

  @override
  String get settingsSourceArxivDescription =>
      'Free open archive of physics, computer science, and engineering papers with direct PDF links without an API key.';

  @override
  String get settingsSourceZenodo => 'CERN Zenodo (Open Research)';

  @override
  String get settingsSourceZenodoDescription =>
      'Free European open-access research repository with datasets, reports, and PDFs without an API key.';

  @override
  String get settingsSourceOstiUs => 'OSTI.GOV (US Dept. of Energy)';

  @override
  String get settingsSourceOstiUsDescription =>
      'Free US DOE repository of energy R&D, patents, and technical reports without an API key.';

  @override
  String get settingsSourceNasaNtrs => 'NASA NTRS (USA)';

  @override
  String get settingsSourceNasaNtrsDescription =>
      'Free NASA Technical Reports Server with aerospace patents, papers, and PDFs without an API key.';

  @override
  String get settingsSourcePubmedUs => 'NIH PubMed (USA)';

  @override
  String get settingsSourcePubmedUsDescription =>
      'Free US National Library of Medicine index for biotech and pharma prior art without an API key.';

  @override
  String get settingsSourceClinicalTrialsUs => 'ClinicalTrials.gov (USA)';

  @override
  String get settingsSourceClinicalTrialsUsDescription =>
      'Free US clinical and pharmaceutical studies registry without an API key.';

  @override
  String get settingsSourceHalFr => 'HAL Archive (France)';

  @override
  String get settingsSourceHalFrDescription =>
      'Free French CNRS/INRIA open archive of engineering papers, patents, and PDFs without an API key.';

  @override
  String get settingsSourceEconbizDe => 'EconBiz ZBW (Germany)';

  @override
  String get settingsSourceEconbizDeDescription =>
      'Free German Leibniz search portal for industrial economics, R&D reports, and PDFs without an API key.';

  @override
  String get settingsSourceDataciteDe => 'DataCite TIB (Germany / Global)';

  @override
  String get settingsSourceDataciteDeDescription =>
      'Free German TIB and global DOI registry of technical datasets, software, and studies without an API key.';

  @override
  String get settingsSourceEuropePmc => 'Europe PMC (UK / EU)';

  @override
  String get settingsSourceEuropePmcDescription =>
      'Free European life-sciences and biotechnology research index with PDF links without an API key.';

  @override
  String get settingsSourceUkriUk => 'UKRI GtR (United Kingdom)';

  @override
  String get settingsSourceUkriUkDescription =>
      'Free UK Research and Innovation portal covering funded engineering and tech projects without an API key.';

  @override
  String get settingsSourceOpenaireEu => 'OpenAIRE (European Union)';

  @override
  String get settingsSourceOpenaireEuDescription =>
      'Free Horizon EU open-science research and innovation archive without an API key.';

  @override
  String get settingsSourceDoaj => 'DOAJ (Sweden / 130+ Countries)';

  @override
  String get settingsSourceDoajDescription =>
      'Free Swedish directory of peer-reviewed open journals across 130+ countries without an API key.';

  @override
  String get settingsSourceCiniiJp => 'CiNii Research (Japan)';

  @override
  String get settingsSourceCiniiJpDescription =>
      'Free Japanese NII index of technical papers, theses, and KAKEN R&D projects without an API key.';

  @override
  String get settingsSourceOpenCanada => 'Open Canada (Canada)';

  @override
  String get settingsSourceOpenCanadaDescription =>
      'Free Canadian federal technical datasets, IP reports, and public studies without an API key.';

  @override
  String get settingsSourceCsiroAu => 'CSIRO Data Portal (Australia)';

  @override
  String get settingsSourceCsiroAuDescription =>
      'Free Australian national science agency research collections without an API key.';

  @override
  String get settingsSourceInternetArchive => 'Internet Archive (USA / Global)';

  @override
  String get settingsSourceInternetArchiveDescription =>
      'Free archive of historical USPTO patents, engineering manuals, and technical scans without an API key.';

  @override
  String get settingsSourcePlos => 'PLOS (USA / Global)';

  @override
  String get settingsSourcePlosDescription =>
      'Free open-access scientific publications registry without an API key.';

  @override
  String get settingsSourceOpenAlex => 'OpenAlex (Online Search)';

  @override
  String get settingsSourceOpenAlexDescription =>
      'Free public index of research & technical documents — works out of the box without an API key.';

  @override
  String get settingsSourceEpoOps => 'EPO Open Patent Services (OPS)';

  @override
  String get settingsSourceEpoOpsDescription =>
      'European and PCT bibliographic, abstract, and family records (requires free API keys below).';

  @override
  String get settingsSourceUspto => 'USPTO PatentsView';

  @override
  String get settingsSourceUsptoDescription =>
      'United States granted patents and published applications (requires free API key below).';

  @override
  String get settingsSourceRospatent => 'Rospatent Open Data';

  @override
  String get settingsSourceRospatentDescription =>
      'Russian Federation patent registry and Eurasian records.';

  @override
  String get settingsApiKeysTitle => 'Source API keys';

  @override
  String get settingsApiKeysDescription =>
      'Optional credentials for live queries to EPO OPS, USPTO, and Rospatent registries. Stored locally and excluded from .patdata exports.';

  @override
  String get settingsApiKeyEpoConsumerKeyLabel => 'EPO OPS Consumer Key';

  @override
  String get settingsApiKeyEpoConsumerSecretLabel => 'EPO OPS Consumer Secret';

  @override
  String get settingsApiKeyUsptoPatentsViewLabel => 'USPTO PatentsView API Key';

  @override
  String get settingsApiKeyUsptoOdpLabel => 'USPTO ODP API Key';

  @override
  String get settingsApiKeyRospatentTokenLabel => 'Rospatent API Bearer Token';

  @override
  String get settingsApiKeysSaveButton => 'Save keys';

  @override
  String get settingsApiKeysSavedMessage =>
      'API keys saved and applied to search.';

  @override
  String get settingsSearchLangEn => 'EN · English';

  @override
  String get settingsSearchLangRu => 'RU · Russian';

  @override
  String get settingsSearchLangZh => 'ZH · Chinese';

  @override
  String get settingsSearchLangJa => 'JA · Japanese';

  @override
  String get settingsSearchLangKo => 'KO · Korean';

  @override
  String get settingsSearchLangDe => 'DE · German';

  @override
  String get settingsSearchLangFr => 'FR · French';

  @override
  String get settingsSearchLangEs => 'ES · Spanish';

  @override
  String get settingsCountryWo => 'WO · WIPO (PCT)';

  @override
  String get settingsCountryEp => 'EP · EPO';

  @override
  String get settingsCountryUs => 'US · USA';

  @override
  String get settingsCountryRu => 'RU · Russia';

  @override
  String get settingsCountryCn => 'CN · China';

  @override
  String get settingsCountryJp => 'JP · Japan';

  @override
  String get settingsCountryKr => 'KR · Korea';

  @override
  String get settingsCountryDe => 'DE · Germany';

  @override
  String get settingsCountryFr => 'FR · France';

  @override
  String get settingsCountryGb => 'GB · United Kingdom';

  @override
  String get settingsCountryCa => 'CA · Canada';

  @override
  String get settingsCountryAu => 'AU · Australia';

  @override
  String get settingsAiSubtitle =>
      'Choose the AI execution mode and tasks powered by local or cloud models.';

  @override
  String get settingsAiModeTitle => 'AI mode';

  @override
  String get settingsAiModeDescription =>
      'Local execution runs offline on your device. Own API key lets you connect any compatible AI provider via URL and API key for query expansion and semantic reranking; Cloud Subscription will arrive later.';

  @override
  String get settingsAiModeLocal => 'Local';

  @override
  String get settingsAiModeByok => 'Own API key';

  @override
  String get settingsAiModeSubscription => 'Subscription';

  @override
  String get settingsAiModeSoonTooltip =>
      'Cloud Subscription AI mode will be available in a future release';

  @override
  String get settingsAiProviderTitle => 'Custom AI provider';

  @override
  String get settingsAiProviderHint =>
      'Enter the API endpoint URL of any compatible AI provider (OpenAI-compatible API, OpenRouter, DeepSeek, Anthropic, local Ollama/LM Studio, etc.) and your API key. Your key is stored locally and excluded from .patdata exports.';

  @override
  String get settingsAiProviderUrlLabel => 'Provider URL';

  @override
  String get settingsAiProviderUrlPlaceholder => 'https://api.openai.com/v1';

  @override
  String get settingsAiProviderUrlInvalid =>
      'Enter a valid http:// or https:// provider URL.';

  @override
  String get settingsAiApiKeyLabel => 'API Key';

  @override
  String get settingsAiModelLabel => 'Model (optional)';

  @override
  String get settingsAiModelPlaceholder =>
      'e.g. gpt-4o-mini, deepseek-chat, claude-3-5-haiku-latest';

  @override
  String get settingsAiFetchModelsButton => 'Detect models';

  @override
  String get settingsAiFetchingModels => 'Checking provider models...';

  @override
  String settingsAiModelsFound(int count) {
    return 'Available models: $count';
  }

  @override
  String get settingsAiModelsSelectLabel => 'Select a detected model';

  @override
  String get settingsAiModelsEmpty =>
      'The provider returned no compatible chat models. You can enter a model name manually below.';

  @override
  String get settingsAiModelsNeedCredentials =>
      'Enter a valid provider URL and API key first to detect available models.';

  @override
  String settingsAiModelsError(String error) {
    return 'Could not fetch models from provider ($error). You can still enter a model name manually.';
  }

  @override
  String get settingsAiProviderSaveButton => 'Save';

  @override
  String get settingsAiProviderSavedMessage =>
      'AI provider settings saved and active for search.';

  @override
  String get settingsAiTasksTitle => 'AI-assisted tasks';

  @override
  String get settingsAiTaskTranslationTitle => 'Translation';

  @override
  String get settingsAiTaskTranslationDescription =>
      'Use AI terminology alignment when translating patent abstracts and claims.';

  @override
  String get settingsAiTaskSearchTitle => 'Search';

  @override
  String get settingsAiTaskSearchDescription =>
      'Generate synonyms, IPC hints, and semantic query expansion.';

  @override
  String get settingsDataCacheSubtitle =>
      'Manage locally stored search history, translation memory, and cached patent documents.';

  @override
  String get settingsClearHistoryTitle => 'Search history';

  @override
  String get settingsClearHistoryDescription =>
      'Remove all saved search queries, including pinned entries, from the local database.';

  @override
  String get settingsClearHistoryButton => 'Clear search history';

  @override
  String get settingsClearHistoryDialogTitle => 'Clear search history?';

  @override
  String get settingsClearHistoryDialogBody =>
      'All saved search history entries, including pinned queries, will be permanently removed from this device.';

  @override
  String get settingsClearHistorySuccess => 'Search history cleared.';

  @override
  String get settingsClearCacheTitle => 'Translation & patent cache';

  @override
  String get settingsClearCacheDescription =>
      'Clear cached translations and purge expired patent document snapshots.';

  @override
  String get settingsClearCacheButton => 'Clear cache';

  @override
  String get settingsClearCacheDialogTitle => 'Clear local cache?';

  @override
  String get settingsClearCacheDialogBody =>
      'All cached translations and expired patent cache entries will be deleted.';

  @override
  String get settingsClearCacheSuccess => 'Local cache cleared.';

  @override
  String get settingsDialogCancel => 'Cancel';

  @override
  String get settingsDialogConfirmClear => 'Clear';

  @override
  String get settingsAccountSubtitle =>
      'Active local profile and portable workspace backup.';

  @override
  String get settingsAccountProfileIdLabel => 'Profile UUID';

  @override
  String get settingsAccountBackupTitle => 'Portable backup (.patdata)';

  @override
  String get settingsAccountBackupDescription =>
      'Export or import encrypted local collections, notes, and settings.';

  @override
  String get settingsAccountExportButton => 'Export .patdata';

  @override
  String get settingsAccountImportButton => 'Import .patdata';

  @override
  String get settingsAccountBackupSoonTooltip =>
      'Encrypted .patdata export and import will be available in a future release';

  @override
  String get settingsAboutSubtitle =>
      'Application version, legal notice, and update status.';

  @override
  String get settingsAboutVersionLabel => 'Version';

  @override
  String get settingsAboutDisclaimerTitle => 'Legal disclaimer';

  @override
  String get settingsAboutDisclaimerBody =>
      'Patent Search provides informational search, translation, and analysis tools only. Search results and translations are not legal advice and do not constitute a formal patentability or freedom-to-operate opinion.';

  @override
  String get settingsCheckUpdatesButton => 'Check for updates';

  @override
  String settingsUpdatesUpToDate(Object version) {
    return 'You are up to date (version $version).';
  }

  @override
  String get searchStagePreparing => 'Analyzing and normalizing query...';

  @override
  String get searchStageTranslating =>
      'Translating patent terms and synonyms...';

  @override
  String get searchStageClassifying => 'Predicting IPC/CPC classifications...';

  @override
  String get searchStageBuildingQueries => 'Building provider query plans...';

  @override
  String get searchStageSearchingExact => 'Searching exact matches...';

  @override
  String get searchStageSearchingExpanded =>
      'Expanding search with synonyms...';

  @override
  String get searchStageDeduplicating => 'Deduplicating patent families...';

  @override
  String get searchStageRanking => 'Ranking results by relevance...';

  @override
  String get searchStageCompleted => 'Search complete';

  @override
  String get searchStageFailed => 'Search failed';

  @override
  String get searchStageCancelled => 'Search cancelled';

  @override
  String get searchCancelButton => 'Cancel';

  @override
  String get searchRetryButton => 'Retry';

  @override
  String get searchPredictedIpcLabel => 'Predicted IPC/CPC';

  @override
  String get homeResultsHeading => 'Search results';

  @override
  String homeResultsSummary(int count, String query, String mode) {
    return '$count results · Query: \"$query\" · Mode: $mode';
  }

  @override
  String get patentNoAbstract => 'No abstract available.';

  @override
  String searchPartialErrorBanner(String providers) {
    return 'Some data sources returned errors ($providers), so not all results are shown. Try enabling a VPN for full results.';
  }

  @override
  String searchIntermediateResultsBanner(int count) {
    return 'Searching… Showing intermediate results ($count)';
  }

  @override
  String get searchCachedResultsBanner =>
      'Showing locally saved search results';

  @override
  String get searchRefreshCachedButton => 'Refresh';

  @override
  String get searchEmptyTitle => 'No patents found';

  @override
  String searchEmptyDescription(String query) {
    return 'No matching patents were found for \"$query\". Try broadening keywords or checking active sources in Settings.';
  }

  @override
  String get searchErrorTitle => 'Search failed';

  @override
  String get searchErrorDescription =>
      'Could not complete the search due to a provider or network error, so results could not be loaded. Check your connection or try enabling a VPN and retry.';

  @override
  String get searchCancelledTitle => 'Search cancelled';

  @override
  String searchCancelledDescription(String query) {
    return 'The search for \"$query\" was stopped before completion.';
  }

  @override
  String resultsShowingCount(int shown, int filtered) {
    return 'Showing $shown of $filtered';
  }

  @override
  String resultsShowingFilteredCount(int shown, int filtered, int total) {
    return 'Showing $shown of $filtered ($total total)';
  }

  @override
  String get resultsSortLabel => 'Sort';

  @override
  String get resultsSortRelevance => 'Relevance';

  @override
  String get resultsSortFilingDate => 'Filing date';

  @override
  String get resultsSortPubDate => 'Publication date';

  @override
  String get resultsSortCountry => 'Country';

  @override
  String get resultsSortStatus => 'Status';

  @override
  String get resultsSortAscendingTooltip => 'Ascending order';

  @override
  String get resultsSortDescendingTooltip => 'Descending order';

  @override
  String get resultsFilterCountryLabel => 'Country';

  @override
  String get resultsFilterStatusLabel => 'Status';

  @override
  String get resultsFilterYearFromHint => 'From year';

  @override
  String get resultsFilterYearToHint => 'To year';

  @override
  String get resultsFilterIpcHint => 'IPC (e.g. H01M)';

  @override
  String get resultsResetFiltersButton => 'Reset filters';

  @override
  String resultsLoadMoreButton(int remaining) {
    return 'Load more ($remaining remaining)';
  }

  @override
  String get resultsFilteredEmptyTitle => 'No matching patents';

  @override
  String resultsFilteredEmptyDescription(int total) {
    return 'No results match your active filters. Reset filters to view all $total results.';
  }

  @override
  String patentCardFilingDatePrefix(String date) {
    return 'Filed $date';
  }

  @override
  String get patentSliderNoImages => 'No drawings';

  @override
  String get patentSliderLoadError => 'Image unavailable';

  @override
  String patentSliderImageSemantics(int index, int total) {
    return 'Drawing $index of $total';
  }

  @override
  String get settingsLanguagePacksTitle => 'Offline translation packs';

  @override
  String get settingsLanguagePacksDescription =>
      'Quantized int8 models run on CPU.';

  @override
  String get settingsLanguagePacksLoading => 'Loading language packs...';

  @override
  String get settingsLanguagePacksLoadError =>
      'Could not load offline language packs.';

  @override
  String get settingsLanguagePacksRetryButton => 'Retry';

  @override
  String get settingsLanguagePackStatusNotInstalled => 'Not installed';

  @override
  String get settingsLanguagePackStatusInstalled => 'Installed';

  @override
  String settingsLanguagePackStatusDownloading(int percent) {
    return 'Downloading ($percent%)';
  }

  @override
  String get settingsLanguagePackStatusVerifying => 'Verifying SHA-256...';

  @override
  String get settingsLanguagePackStatusExtracting => 'Extracting...';

  @override
  String get settingsLanguagePackStatusCorrupted => 'Corrupted';

  @override
  String get settingsLanguagePackStatusError => 'Error';

  @override
  String get settingsLanguagePackStatusCancelled => 'Cancelled';

  @override
  String get settingsLanguagePackDownloadButton => 'Download';

  @override
  String get settingsLanguagePackCancelButton => 'Cancel';

  @override
  String get settingsLanguagePackDeleteButton => 'Delete';

  @override
  String get settingsLanguagePackDeleteDialogTitle => 'Delete language pack?';

  @override
  String settingsLanguagePackDeleteDialogBody(String pair) {
    return 'Remove the offline $pair pack from this device? You can download it again later.';
  }

  @override
  String get settingsLanguagePackConfirmDelete => 'Delete';

  @override
  String settingsLanguagePackErrorBanner(String message) {
    return 'Download failed: $message';
  }

  @override
  String settingsLanguagePackSizeMb(String size) {
    return '$size MB';
  }

  @override
  String get patentDetailBackTooltip => 'Back to results';

  @override
  String get patentDetailFavoriteAdd => 'Add to favorites';

  @override
  String get patentDetailFavoriteRemove => 'Remove from favorites';

  @override
  String get patentDetailCopyLink => 'Copy link';

  @override
  String get patentDetailLinkCopied => 'Link copied to clipboard';

  @override
  String get patentDetailOpenSource => 'Open source';

  @override
  String get patentDetailOpenSourceFailed => 'Could not open source link';

  @override
  String get patentDetailDownloadPdf => 'Download PDF';

  @override
  String get patentDetailDownloadPdfTitle => 'Save patent PDF';

  @override
  String get patentDetailDownloadPdfPathLabel => 'Destination path';

  @override
  String get patentDetailDownloadPdfPathHint => 'Enter full file path (.pdf)';

  @override
  String get patentDetailDownloadPdfConfirm => 'Download';

  @override
  String get patentDetailDownloadPdfCancel => 'Cancel';

  @override
  String patentDetailDownloadPdfProgress(int percent) {
    return 'Downloading PDF ($percent%)';
  }

  @override
  String patentDetailDownloadPdfSaved(String path) {
    return 'PDF saved to $path';
  }

  @override
  String get patentDetailDownloadPdfUnavailable =>
      'PDF link is not available for this patent';

  @override
  String patentDetailDownloadPdfError(String message) {
    return 'PDF download failed: $message';
  }

  @override
  String get patentDetailTranslateToRu => 'Translate to RU';

  @override
  String get patentDetailAiTranslate => 'AI Translate';

  @override
  String get patentDetailShowOriginal => 'Original';

  @override
  String get patentDetailMachineTranslationBadge => 'Machine translation';

  @override
  String get patentDetailAiTranslationBadge => 'AI translation';

  @override
  String get patentDetailAiNotConfigured =>
      'Configure your AI provider URL and API key in Settings -> AI -> Own API key to use AI translation.';

  @override
  String get patentDetailOpenSettingsAction => 'Settings';

  @override
  String get patentDetailTranslatingBlock => 'Translating...';

  @override
  String patentDetailTranslationError(String message) {
    return 'Translation error: $message';
  }

  @override
  String get patentDetailLoadingDetails => 'Loading full patent details...';

  @override
  String get patentDetailMetaNumber => 'Publication number';

  @override
  String get patentDetailMetaCountry => 'Jurisdiction';

  @override
  String get patentDetailMetaKind => 'Kind code';

  @override
  String get patentDetailMetaFilingDate => 'Filing date';

  @override
  String get patentDetailMetaPubDate => 'Publication date';

  @override
  String get patentDetailMetaPriorityDate => 'Priority date';

  @override
  String get patentDetailMetaApplicants => 'Applicants';

  @override
  String get patentDetailMetaInventors => 'Inventors';

  @override
  String get patentDetailMetaClassification => 'IPC / CPC';

  @override
  String get patentDetailMetaFamilyId => 'Family ID';

  @override
  String get patentDetailMetaCitations => 'Citations';

  @override
  String get patentDetailSectionAbstract => 'Abstract';

  @override
  String get patentDetailSectionClaims => 'Claims';

  @override
  String get patentDetailSectionDescription => 'Description';

  @override
  String get patentDetailSectionGallery => 'Drawings & Figures';

  @override
  String get patentDetailNoClaims => 'No claims available.';

  @override
  String get patentDetailNoDescription => 'No description available.';

  @override
  String get patentDetailNoImages => 'No drawings available.';

  @override
  String get patentDetailGalleryCloseTooltip => 'Close viewer (Esc)';

  @override
  String get patentDetailGalleryPrevTooltip => 'Previous drawing';

  @override
  String get patentDetailGalleryNextTooltip => 'Next drawing';

  @override
  String patentDetailGalleryPageIndicator(int index, int total) {
    return 'Figure $index of $total';
  }

  @override
  String get homeSearchHintByNumber =>
      'Enter patent number (e.g. EP3910531A1, US11625641B2, RU2798412C1)...';

  @override
  String get homeSearchHintCopyright =>
      'Search articles, books, software, or databases (title, author, DOI, ISBN)...';

  @override
  String get advancedSearchTitle => 'Advanced search filters';

  @override
  String get advancedSearchApplicantLabel => 'Applicant';

  @override
  String get advancedSearchApplicantHint => 'e.g. Bosch, Tech Lab';

  @override
  String get advancedSearchInventorLabel => 'Inventor';

  @override
  String get advancedSearchInventorHint => 'e.g. Ivanov, Smith';

  @override
  String get advancedSearchIpcLabel => 'IPC / CPC codes';

  @override
  String get advancedSearchIpcHint => 'e.g. G06N 3/08, H01M';

  @override
  String get advancedSearchCountriesLabel => 'Countries / Offices';

  @override
  String get advancedSearchYearFromLabel => 'Year from';

  @override
  String get advancedSearchYearToLabel => 'Year to';

  @override
  String get advancedSearchStatusLabel => 'Legal status';

  @override
  String get advancedSearchStatusAny => 'Any status';

  @override
  String get advancedSearchFieldsLabel => 'Search fields';

  @override
  String get advancedSearchFieldTitle => 'Title';

  @override
  String get advancedSearchFieldAbstract => 'Abstract';

  @override
  String get advancedSearchFieldClaims => 'Claims';

  @override
  String get advancedSearchApplyButton => 'Search with filters';

  @override
  String get advancedSearchResetButton => 'Reset';

  @override
  String get advancedSearchEditFiltersButton => 'Edit filters';

  @override
  String get advancedSearchSummaryDefault => 'Advanced filter';

  @override
  String get patentabilityTitle => 'Preliminary Patentability Check';

  @override
  String get patentabilitySubtitle =>
      'Describe your technical solution to extract key features, search prior art, and generate a structured overlap report.';

  @override
  String get patentabilityIdeaLabel => 'Invention description';

  @override
  String get patentabilityIdeaHint =>
      'Describe the technical problem, components, and distinguishing features of your idea...';

  @override
  String get patentabilityAnalyzeButton => 'Analyze';

  @override
  String get patentabilityAnalyzingLabel => 'Analyzing prior art...';

  @override
  String get patentabilityErrorTitle => 'Analysis failed';

  @override
  String get patentabilityRiskLow => 'Low Risk';

  @override
  String get patentabilityRiskMedium => 'Medium Risk';

  @override
  String get patentabilityRiskHigh => 'High Risk';

  @override
  String patentabilityOverlapScore(String score) {
    return '$score% overlap';
  }

  @override
  String patentabilityFeatureCounts(int covered, int total, int novel) {
    return '$covered of $total features covered · $novel novel';
  }

  @override
  String get patentabilityDisclaimerHeading => 'Legal notice';

  @override
  String get patentabilitySectionFeatures => 'Feature Comparison';

  @override
  String get patentabilityColFeature => 'Extracted feature';

  @override
  String get patentabilityColStatus => 'Status';

  @override
  String get patentabilityColConfidence => 'Confidence';

  @override
  String get patentabilityColMatchedFields => 'Fields';

  @override
  String get patentabilityColMatchingPatents => 'Matching prior art';

  @override
  String get patentabilityStatusCovered => 'Covered';

  @override
  String get patentabilityStatusNovel => 'Novel';

  @override
  String get patentabilityNoFeatures =>
      'No distinct technical features could be extracted from the description.';

  @override
  String get patentabilitySectionPriorArt => 'Closest Prior-Art Patents';

  @override
  String get patentabilityNoPriorArt =>
      'No prior-art patents matched the extracted queries.';

  @override
  String get patentabilitySectionRecommendations => 'Recommendations';

  @override
  String get patentabilityExportPdfButton => 'Export PDF';

  @override
  String get patentabilityExportPdfDialogTitle =>
      'Export patentability report (PDF)';

  @override
  String patentabilityExportPdfSaved(String path) {
    return 'Report saved to $path';
  }

  @override
  String patentabilityExportPdfError(String message) {
    return 'PDF export failed: $message';
  }

  @override
  String get copyrightResultsHeading => 'Copyright & Literature Results';

  @override
  String get copyrightEmptyTitle => 'No works found';

  @override
  String copyrightEmptyDescription(String query) {
    return 'No matching publications, books, software, or databases were found for \"$query\".';
  }

  @override
  String get copyrightTypeArticle => 'Article';

  @override
  String get copyrightTypeBook => 'Book';

  @override
  String get copyrightTypeSoftware => 'Software';

  @override
  String get copyrightTypeDatabase => 'Database';

  @override
  String get copyrightTypeCreativeWork => 'Creative Work';

  @override
  String get copyrightTypeUnknown => 'Work';

  @override
  String get copyrightOpenUrlButton => 'Open URL';

  @override
  String get copyrightOpenUrlFailed => 'Could not open work URL';

  @override
  String get copyrightNoAbstract => 'No description available.';

  @override
  String copyrightRegNumberPrefix(String number) {
    return 'Reg. No. $number';
  }

  @override
  String get homeOpenLibraryButton => 'Library';

  @override
  String get homeSaveSearchButton => 'Save search';

  @override
  String get saveSearchDialogTitle => 'Save search';

  @override
  String get saveSearchNameLabel => 'Search name';

  @override
  String get saveSearchNameHint => 'e.g. Solid-state battery patents';

  @override
  String get saveSearchConfirmButton => 'Save';

  @override
  String get saveSearchCancelButton => 'Cancel';

  @override
  String saveSearchSavedMessage(String name) {
    return 'Saved search \"$name\"';
  }

  @override
  String get libraryTitle => 'Library';

  @override
  String get libraryBackToHome => 'Back';

  @override
  String get libraryTabFavorites => 'Favorites';

  @override
  String get libraryTabCollections => 'Collections';

  @override
  String get libraryTabSavedSearches => 'Saved Searches';

  @override
  String get libraryFilterAllCollections => 'All collections';

  @override
  String get libraryFilterUnassigned => 'No collection';

  @override
  String get libraryMoveToCollectionLabel => 'Collection';

  @override
  String get libraryOpenPatentButton => 'Open';

  @override
  String get libraryRemoveFavoriteTooltip => 'Remove from favorites';

  @override
  String get libraryFavoritesEmptyTitle => 'No favorite patents yet';

  @override
  String get libraryFavoritesEmptyDescription =>
      'Bookmark patents from search results or the patent detail view to see them here.';

  @override
  String get libraryFavoritesFilteredEmptyTitle =>
      'No favorites in this collection';

  @override
  String get libraryFavoritesFilteredEmptyDescription =>
      'Assign a favorite patent to this collection or switch the filter above.';

  @override
  String get libraryCreateCollectionButton => 'New collection';

  @override
  String get libraryCreateCollectionDialogTitle => 'Create collection';

  @override
  String get libraryCollectionNameLabel => 'Name';

  @override
  String get libraryCollectionNameHint => 'e.g. Prior Art Watchlist';

  @override
  String get libraryCollectionDescriptionLabel => 'Description (optional)';

  @override
  String get libraryCollectionDescriptionHint =>
      'Notes on what belongs in this collection';

  @override
  String get libraryCollectionColorLabel => 'Color';

  @override
  String get libraryCollectionCreateConfirm => 'Create';

  @override
  String get libraryCollectionDeleteTooltip => 'Delete collection';

  @override
  String libraryCollectionItemCount(int count) {
    return '$count items';
  }

  @override
  String get libraryCollectionsEmptyTitle => 'No collections yet';

  @override
  String get libraryCollectionsEmptyDescription =>
      'Create collections to organize your bookmarked patents by project or topic.';

  @override
  String get librarySavedSearchRunButton => 'Run';

  @override
  String get librarySavedSearchDeleteTooltip => 'Delete saved search';

  @override
  String librarySavedSearchLastRun(String date) {
    return 'Last run: $date';
  }

  @override
  String get librarySavedSearchesEmptyTitle => 'No saved searches yet';

  @override
  String get librarySavedSearchesEmptyDescription =>
      'Run a search on the home screen and click \"Save search\" to reuse it later.';

  @override
  String get patentDetailSectionNotes => 'Personal Notes';

  @override
  String get patentDetailNoteAddHint =>
      'Write a personal note about this patent...';

  @override
  String get patentDetailNoteAddButton => 'Add note';

  @override
  String get patentDetailNoteEditTooltip => 'Edit note';

  @override
  String get patentDetailNoteDeleteTooltip => 'Delete note';

  @override
  String get patentDetailNoteSaveButton => 'Save';

  @override
  String get patentDetailNoteCancelButton => 'Cancel';

  @override
  String get patentDetailNoNotes => 'No personal notes yet. Add one above.';

  @override
  String patentDetailNoteUpdated(String date) {
    return 'Updated $date';
  }

  @override
  String get transferTitle => 'Device Transfer (.patdata)';

  @override
  String get transferBackButton => 'Back';

  @override
  String get transferTabExport => 'Export';

  @override
  String get transferTabImport => 'Import';

  @override
  String get transferExportSubtitle =>
      'Create an encrypted .patdata archive to back up or move your workspace to another device.';

  @override
  String get transferExportCategoriesTitle => 'Data categories to include';

  @override
  String get transferCategoryHistory => 'Search history';

  @override
  String get transferCategoryFavorites => 'Favorites';

  @override
  String get transferCategoryCollections => 'Collections';

  @override
  String get transferCategoryNotes => 'Personal notes';

  @override
  String get transferCategorySavedSearches => 'Saved searches';

  @override
  String get transferCategorySettings => 'App settings (secrets excluded)';

  @override
  String get transferCategoryTranslationCache => 'Translation cache';

  @override
  String get transferExportPasswordLabel => 'Archive password';

  @override
  String get transferExportPasswordHint => 'Enter a strong encryption password';

  @override
  String get transferExportConfirmPasswordLabel => 'Confirm password';

  @override
  String get transferExportConfirmPasswordHint => 'Re-enter the password';

  @override
  String get transferExportPathLabel => 'Target .patdata file path';

  @override
  String get transferExportPathHint => 'Enter full path ending with .patdata';

  @override
  String get transferExportAction => 'Export .patdata';

  @override
  String transferExportSuccess(int bytes, String path) {
    return 'Exported encrypted archive ($bytes bytes) to $path';
  }

  @override
  String get transferImportSubtitle =>
      'Decrypt and merge a .patdata archive into your local SQLite database.';

  @override
  String get transferImportPathLabel => 'Source .patdata file path';

  @override
  String get transferImportPathHint =>
      'Enter path to an existing .patdata file';

  @override
  String get transferImportPasswordLabel => 'Archive password';

  @override
  String get transferImportPasswordHint =>
      'Enter the password used during export';

  @override
  String get transferImportStrategyTitle => 'Conflict resolution strategy';

  @override
  String get transferStrategyLastWriteWins => 'Last-Write-Wins';

  @override
  String get transferStrategyPreferIncoming => 'Prefer Incoming';

  @override
  String get transferStrategyPreferLocal => 'Prefer Local';

  @override
  String get transferImportAction => 'Import .patdata';

  @override
  String get transferImportSummaryTitle => 'Import complete';

  @override
  String transferImportSummaryTotals(
      int imported, int updated, int skipped, int conflicts) {
    return 'Imported: $imported · Updated: $updated · Skipped: $skipped · Conflicts: $conflicts';
  }

  @override
  String get transferErrorNoCategory =>
      'Select at least one data category to export.';

  @override
  String get transferErrorEmptyPassword => 'Password cannot be empty.';

  @override
  String get transferErrorPasswordMismatch => 'Passwords do not match.';

  @override
  String get transferErrorEmptyPath => 'File path cannot be empty.';

  @override
  String transferErrorFileNotFound(String path) {
    return 'File not found: $path';
  }

  @override
  String get transferErrorInvalidPassword =>
      'Invalid password or tampered archive. Decryption failed.';

  @override
  String transferErrorCorrupted(String message) {
    return 'Archive is corrupted or unsupported: $message';
  }

  @override
  String transferErrorGeneric(String message) {
    return 'Transfer failed: $message';
  }

  @override
  String get errorBoundaryTitle => 'Something went wrong';

  @override
  String get errorBoundarySubtitle =>
      'An unexpected interface error occurred. You can copy diagnostic details or return to the home screen.';

  @override
  String get errorBoundaryCopyDetails => 'Copy details';

  @override
  String get errorBoundaryCopied => 'Copied';

  @override
  String get errorBoundaryBackToHome => 'Back to Home';

  @override
  String settingsUpdatesCheckFailed(String message) {
    return 'Failed to check for updates: $message';
  }

  @override
  String settingsUpdatesAvailableTitle(String version) {
    return 'Update available: v$version';
  }

  @override
  String settingsUpdatesReleaseDate(String date) {
    return 'Released $date';
  }

  @override
  String get settingsUpdatesMandatoryBadge => 'Mandatory';

  @override
  String get settingsUpdatesChangelogLabel => 'What\'s new';

  @override
  String settingsUpdatesDownloadButton(String size) {
    return 'Download & Verify ($size)';
  }

  @override
  String settingsUpdatesDownloading(int percent) {
    return 'Downloading update ($percent%)...';
  }

  @override
  String get settingsUpdatesVerifying => 'Verifying SHA-256 checksum...';

  @override
  String get settingsUpdatesCancelButton => 'Cancel';

  @override
  String get settingsUpdatesCancelled => 'Update download cancelled.';

  @override
  String settingsUpdatesDownloadError(String message) {
    return 'Update download failed: $message';
  }

  @override
  String settingsUpdatesReadyToInstall(String version) {
    return 'Update v$version verified (SHA-256) and ready to install.';
  }

  @override
  String get settingsUpdatesLaunchInstallerButton => 'Launch Installer';

  @override
  String get settingsUpdatesInstallerLaunched => 'Installer launched.';

  @override
  String get settingsUpdatesLaunchError =>
      'Could not launch the installer automatically.';

  @override
  String get settingsPrivacyPolicyButton => 'Privacy Policy';

  @override
  String get settingsPrivacyPolicyTitle => 'Privacy Policy';

  @override
  String get settingsPrivacyPolicyBody =>
      '1. Local-first architecture & data storage:\nPatent Search Desktop stores your profile, search history, bookmarks, collections, personal notes, saved searches, translation cache, and patent document cache exclusively on your local device (<appSupportDir>/patent_search_encrypted.sqlite). The developer operates no central database and does not store your workspace data on remote servers.\n\n2. Encryption at rest & key protection:\nThe local SQLite database (drift) is encrypted with SQLite3MultipleCiphers (sqlite3mc). A cryptographically secure 256-bit key is generated locally and stored in Windows Credential Manager (target: PatentSearch.DbEncryptionKey). Keys are never written to plaintext config files or transmitted over the network.\n\n3. Zero telemetry & local diagnostic logs:\nThe application collects and sends zero telemetry, analytics, crash reports, cookies, or tracking/advertising identifiers. Diagnostic logs (RotatingFileLogger) stay strictly local in <appSupportDir>/logs/patent_search.log (5 MB rotation, up to 3 backup files).\n\n4. Outbound network connections:\nAll external requests occur only when initiated by you and go directly to the target service:\n• Enabled patent/scientific registries (up to 25 sources, e.g., Google Patents, Rospatent/FIPS, OpenAlex, CrossRef, arXiv, Zenodo, EPO OPS, USPTO, PubMed, HAL, DataCite, CiNii, etc.) — receives your query terms and optional user-supplied registry API keys.\n• Built-in query translator (public translation endpoints with MyMemory fallback) — translates search queries across registry languages when you search without an AI key; no account data or API keys are sent.\n• Optional AI search (BYOK) — if you enable \"Own API key\" and enter your key, queries and top candidate snippets are sent directly to the configured AI API endpoint.\n• User-configured custom sites — requests go strictly to URLs you added.\n• Optional offline language packs and SHA-256-verified app update checks.\n\n5. Data portability, retention & deletion (GDPR / 152-FZ):\n• Export: Create a password-encrypted .patdata backup (AES-GCM) in Settings / Transfer Wizard; all API keys and secret tokens are strictly excluded from exports.\n• In-app cleanup: Clear search history or local caches at any time in Settings -> Data & Cache.\n• Full erasure: Delete <appSupportDir> (database, language packs, logs) and remove PatentSearch.DbEncryptionKey from Windows Credential Manager.\n\n6. Children\'s privacy & policy updates:\nThe app is intended for researchers, engineers, and IP professionals and does not knowingly collect personal data from children. Updates to this policy are distributed with new application releases.\n\nLast updated: 2026-12-21.';

  @override
  String get settingsLegalDisclaimerButton => 'Legal Disclaimer';

  @override
  String get settingsLegalDisclaimerDialogTitle => 'Legal Disclaimer';

  @override
  String get settingsLegalDisclaimerDialogBody =>
      '1. Informational purpose only: Patent Search provides search, machine translation, and preliminary patentability analysis tools solely for informational and research purposes.\n\n2. Not legal advice: Nothing in this application—including search results, relevance scores, overlap percentages, or risk assessments—constitutes legal advice, a formal patentability opinion, or a freedom-to-operate (FTO) clearance.\n\n3. Accuracy & verification: Offline translations and automated classifications may contain errors or omissions. Always verify bibliographic details, claims, and legal status directly in official patent office registers and consult a qualified patent attorney before making filing or commercial decisions.';

  @override
  String get settingsDialogClose => 'Close';

  @override
  String get settingsSourceRospatentApi => 'Rospatent / FIPS (Online)';

  @override
  String get settingsSourceRospatentApiDescription =>
      'Live search across Russian Federation and Eurasian patents (works in RF without an API key or VPN).';

  @override
  String get homeHistoryCurrentSession => 'Current session';

  @override
  String homeHistorySessionQueryCount(int count) {
    return '$count queries';
  }

  @override
  String get resultsFiltersButton => 'Filters';

  @override
  String get settingsLanguagePacksVpnHint =>
      'If language pack downloads fail or do not start, try enabling a VPN.';

  @override
  String get homeHistoryDeleteSessionTooltip => 'Delete session';

  @override
  String get settingsCustomSitesTitle => 'Custom search sites';

  @override
  String get settingsCustomSitesDescription =>
      'Add external patent or publication search URLs (for example, https://example.com/search?q=).';

  @override
  String get settingsCustomSitesEmpty => 'No custom search sites added yet.';

  @override
  String get settingsCustomSitesAddButton => 'Add site';

  @override
  String get settingsCustomSitesRemoveTooltip => 'Remove site';

  @override
  String get settingsCustomSitesDialogTitle => 'Add custom search site';

  @override
  String get settingsCustomSitesNameLabel => 'Site name';

  @override
  String get settingsCustomSitesNameHint => 'e.g. Google Patents';

  @override
  String get settingsCustomSitesUrlLabel => 'Search URL template';

  @override
  String get settingsCustomSitesUrlHint => 'https://example.com/search?q=';

  @override
  String get settingsCustomSitesSaveButton => 'Add';

  @override
  String get settingsCustomSitesValidationName => 'Enter a site name.';

  @override
  String get settingsCustomSitesValidationUrl =>
      'Enter a valid http:// or https:// URL.';

  @override
  String get settingsAccountSignInTitle => 'Cloud sign-in';

  @override
  String get settingsAccountSignInDescription =>
      'Sync your library and settings across devices in a future release.';

  @override
  String get copyrightStatusProtected => 'Subject to Copyright';

  @override
  String get copyrightStatusPublicDomain => 'Public Domain';

  @override
  String get copyrightStatusOpenLicense => 'Open License';

  @override
  String get copyrightStatusNoneFound => 'No Copyright Found';

  @override
  String get copyrightStatusMixed => 'Mixed Status';

  @override
  String copyrightStatusSummaryCounts(
      int total, int protected, int openLicense, int publicDomain) {
    return 'Works: $total · Protected: $protected · Open license: $openLicense · Public domain: $publicDomain';
  }

  @override
  String get copyrightStatusDisclaimer =>
      'Automated preliminary copyright status assessment based on license metadata and publication date. Not legal advice.';

  @override
  String get settingsShowVpnHintsTitle => 'VPN notifications';

  @override
  String get settingsShowVpnHintsDescription =>
      'Show a reminder to enable a VPN when some sources are unavailable (can be dismissed until the next day with ×).';

  @override
  String get vpnBannerDismissTooltip => 'Dismiss until tomorrow';

  @override
  String get settingsApiKeysGuideButton => 'How to get keys?';

  @override
  String get settingsApiKeysGuideTitle => 'How to get registry API keys';

  @override
  String get settingsApiKeysGuideBody =>
      'Most built-in sources work without API keys. Keys are only needed for official specialized registries and optional AI expansion:\n\n1. EPO OPS (European Patent Office — Consumer Key & Secret):\n• Sign up at developers.epo.org.\n• Open \"My Apps\" -> \"Add a new app\", enable OPS access.\n• Copy Consumer Key and Consumer Secret into the fields below.\n\n2. USPTO PatentsView:\n• Request a free API key at patentsview.org/apis/keyrequest.\n• Confirm your email and paste the issued key.\n\n3. USPTO ODP (Open Data Portal):\n• Register at data.uspto.gov (MyUSPTO account).\n• Generate an API key in your account developer/API settings.\n\n4. Rospatent / FIPS API:\n• Register on searchplatform.rospatent.gov.ru (or open API portal).\n• Copy your Bearer access token from your account cabinet.\n• Note: basic search also works without a token.\n\n5. AI search provider (optional):\n• Under Settings -> AI -> Own API key, enter the API endpoint URL of any compatible provider (e.g., OpenAI-compatible API, OpenRouter, DeepSeek, Anthropic, or local Ollama/LM Studio), your API key, and optionally a model name.\n\nAll keys are stored strictly locally and excluded from .patdata exports.';

  @override
  String get settingsTermsOfUseButton => 'Terms of Use';

  @override
  String get settingsTermsOfUseTitle => 'Terms of Use';

  @override
  String get settingsTermsOfUseBody =>
      '1. Acceptance & license:\nBy installing or using Patent Search Desktop, you agree to these Terms of Use. You are granted a non-exclusive, revocable license to use the application for lawful research, engineering, educational, and informational purposes.\n\n2. Acceptable use:\nYou must comply with all applicable laws and the terms of service and rate limits of every external patent, scientific, or translation service accessed through the application. Do not use the software for abusive scraping, automated denial-of-service, or circumventing access controls/CAPTCHAs.\n\n3. Third-party registries & custom sites:\nPatent Search Desktop aggregates publicly available and API-accessible data from independent third-party registries and any custom URLs you add. We do not control, endorse, or guarantee the availability, completeness, licensing, or accuracy of external content. You are solely responsible for securing and complying with the terms of your own API keys and custom sites.\n\n4. No legal advice & \"AS IS\" warranty disclaimer:\nThe application and all outputs (search results, translations, IPC/CPC predictions, relevance scores, copyright status hints, and patentability/PDF reports) are provided \"AS IS\" and \"AS AVAILABLE\" without warranties of any kind. Nothing constitutes legal advice, a formal patentability opinion, or Freedom-to-Operate (FTO) clearance.\n\n5. Limitation of liability:\nTo the maximum extent permitted by law, the developers shall not be liable for any indirect, incidental, special, consequential, or business losses (including missed filing deadlines, rejected applications, or infringement claims) arising from reliance on the software or external data.\n\nLast updated: 2026-12-21.';

  @override
  String get settingsOpenSourceLicensesButton => 'Open Source & Data Notices';

  @override
  String get settingsOpenSourceLicensesTitle => 'Open Source & Data Notices';

  @override
  String get settingsOpenSourceLicensesBody =>
      'Patent Search Desktop uses open-source software and acknowledges the following open patent and scientific data sources:\n\nCore Libraries:\n• Flutter SDK (BSD-3-Clause)\n• Riverpod, GoRouter, http, archive, pdf (MIT / BSD licenses)\n• Drift (MIT) & SQLite3MultipleCiphers / sqlite3mc (MIT / Public Domain)\n• CTranslate2 / OPUS-MT model format support (MIT / CC-BY-4.0 models)\n\nOpen Data & Registry Attribution:\n• OpenAlex (CC0 1.0 Public Domain Dedication)\n• CrossRef, DataCite, OpenAIRE, DOAJ (metadata per provider terms)\n• arXiv, Zenodo, HAL (France), PubMed / NCBI, Europe PMC, PLOS, NASA NTRS, OSTI.gov, ClinicalTrials.gov, EconBiz, UKRI Gateway to Research, CiNii (Japan), Open Government Canada, CSIRO (Australia), Internet Archive\n• Google Patents (public patent records)\n• Rospatent / FIPS open data (Russian Federation)\n\nAll third-party trademarks belong to their respective owners. See docs/OPEN_SOURCE_NOTICES.md for the full notice list.';
}
