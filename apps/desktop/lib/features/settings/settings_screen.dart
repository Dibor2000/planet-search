import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../app/auth_controller.dart';
import '../../app/search_providers.dart';
import '../../app/theme_controller.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import 'settings_controller.dart';
import 'update_controller.dart';
import 'widgets/language_packs_section.dart';

/// Viewport width threshold above which Settings displays a left section nav rail.
const double kSettingsNavRailBreakpoint = 720;

/// Current desktop application version displayed in the About section.
const String kSettingsAppVersion = kAppVersion;

enum _SettingsSection {
  general,
  searchSources,
  ai,
  dataCache,
  account,
  about,
}

/// Stage 6 desktop settings screen with 6 persisted preference sections.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final ScrollController _scrollController = ScrollController();
  final Map<_SettingsSection, GlobalKey> _sectionKeys = {
    for (final section in _SettingsSection.values) section: GlobalKey(),
  };

  _SettingsSection _activeSection = _SettingsSection.general;
  String? _dataStatusMessage;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToSection(_SettingsSection section) {
    setState(() => _activeSection = section);
    final keyContext = _sectionKeys[section]?.currentContext;
    if (keyContext != null) {
      Scrollable.ensureVisible(
        keyContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: 0.04,
      );
    }
  }

  Future<void> _confirmClearHistory(AppLocalizations l10n) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.settingsClearHistoryDialogTitle,
      content: Text(l10n.settingsClearHistoryDialogBody),
      primaryActionLabel: l10n.settingsDialogConfirmClear,
      secondaryActionLabel: l10n.settingsDialogCancel,
      isDanger: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }

    await ref.read(settingsControllerProvider.notifier).clearHistory();
    if (!mounted) {
      return;
    }
    setState(() {
      _dataStatusMessage = l10n.settingsClearHistorySuccess;
    });
  }

  Future<void> _confirmClearCache(AppLocalizations l10n) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      title: l10n.settingsClearCacheDialogTitle,
      content: Text(l10n.settingsClearCacheDialogBody),
      primaryActionLabel: l10n.settingsDialogConfirmClear,
      secondaryActionLabel: l10n.settingsDialogCancel,
      isDanger: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }

    await ref.read(settingsControllerProvider.notifier).clearCache();
    if (!mounted) {
      return;
    }
    setState(() {
      _dataStatusMessage = l10n.settingsClearCacheSuccess;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;

    final themeAsync = ref.watch(themeControllerProvider);
    final themeState = themeAsync.valueOrNull ?? const ThemeSettingsState();
    final themeController = ref.read(themeControllerProvider.notifier);

    final settingsAsync = ref.watch(settingsControllerProvider);
    final settings = settingsAsync.valueOrNull ?? const AppSettingsState();
    final settingsController = ref.read(settingsControllerProvider.notifier);

    final profile = ref.watch(authControllerProvider).valueOrNull?.profile;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _SettingsTopBar(
              title: l10n.settingsTitle,
              backLabel: l10n.settingsBackToHome,
              onBack: () => context.go('/'),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final showNavRail =
                      constraints.maxWidth >= kSettingsNavRailBreakpoint;

                  final contentScrollView = SingleChildScrollView(
                    controller: _scrollController,
                    padding: EdgeInsets.all(spacing.lg),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.general],
                              title: l10n.settingsSectionGeneral,
                              subtitle: l10n.settingsGeneralSubtitle,
                              icon: Icons.tune_rounded,
                              child: _GeneralSectionContent(
                                themeState: themeState,
                                settings: settings,
                                onThemeChanged: themeController.setThemeMode,
                                onLocaleChanged: (code) =>
                                    themeController.setLocale(Locale(code)),
                                onAutoTranslateChanged:
                                    settingsController.setAutoTranslate,
                                onShowVpnHintsChanged:
                                    settingsController.setShowVpnHints,
                              ),
                            ),
                            SizedBox(height: spacing.lg),
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.searchSources],
                              title: l10n.settingsSectionSearchSources,
                              subtitle: l10n.settingsSearchSourcesSubtitle,
                              icon: Icons.travel_explore_rounded,
                              child: _SearchSourcesSectionContent(
                                settings: settings,
                                onToggleLanguage:
                                    settingsController.toggleSearchLanguage,
                                onToggleCountry:
                                    settingsController.toggleSearchCountry,
                                onToggleSource:
                                    settingsController.toggleSource,
                                onAddCustomSite:
                                    settingsController.addCustomSite,
                                onToggleCustomSite:
                                    settingsController.toggleCustomSite,
                                onRemoveCustomSite:
                                    settingsController.removeCustomSite,
                                onSaveApiKeys: settingsController.saveApiKeys,
                              ),
                            ),
                            SizedBox(height: spacing.lg),
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.ai],
                              title: l10n.settingsSectionAi,
                              subtitle: l10n.settingsAiSubtitle,
                              icon: Icons.auto_awesome_outlined,
                              child: _AiSectionContent(
                                settings: settings,
                                onSelectMode: settingsController.setAiMode,
                                onSaveAiProviderConfig:
                                    settingsController.saveAiProviderConfig,
                                onFetchModels:
                                    ref.read(aiModelsFetcherProvider),
                                onTaskTranslationChanged:
                                    settingsController.setAiTaskTranslation,
                                onTaskSearchChanged:
                                    settingsController.setAiTaskSearch,
                              ),
                            ),
                            SizedBox(height: spacing.lg),
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.dataCache],
                              title: l10n.settingsSectionDataCache,
                              subtitle: l10n.settingsDataCacheSubtitle,
                              icon: Icons.storage_outlined,
                              child: _DataCacheSectionContent(
                                statusMessage: _dataStatusMessage,
                                onClearHistory: () =>
                                    _confirmClearHistory(l10n),
                                onClearCache: () => _confirmClearCache(l10n),
                              ),
                            ),
                            SizedBox(height: spacing.lg),
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.account],
                              title: l10n.settingsSectionAccount,
                              subtitle: l10n.settingsAccountSubtitle,
                              icon: Icons.person_outline_rounded,
                              child: _AccountSectionContent(profile: profile),
                            ),
                            SizedBox(height: spacing.lg),
                            _SettingsSectionCard(
                              key: _sectionKeys[_SettingsSection.about],
                              title: l10n.settingsSectionAbout,
                              subtitle: l10n.settingsAboutSubtitle,
                              icon: Icons.info_outline_rounded,
                              child: const _AboutSectionContent(),
                            ),
                            SizedBox(height: spacing.xl),
                          ],
                        ),
                      ),
                    ),
                  );

                  if (!showNavRail) {
                    return contentScrollView;
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 232,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.surface,
                            border: Border(
                              right: BorderSide(color: colors.border),
                            ),
                          ),
                          child: _SettingsNavRail(
                            activeSection: _activeSection,
                            onSelectSection: _scrollToSection,
                          ),
                        ),
                      ),
                      Expanded(child: contentScrollView),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTopBar extends StatelessWidget {
  const _SettingsTopBar({
    required this.title,
    required this.backLabel,
    required this.onBack,
  });

  final String title;
  final String backLabel;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 56),
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          AppButton(
            key: const Key('settings_back_button'),
            label: backLabel,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.sm,
            icon: Icons.arrow_back_rounded,
            onPressed: onBack,
          ),
          SizedBox(width: spacing.sm),
          Icon(
            Icons.settings_outlined,
            size: 19,
            color: colors.accent,
          ),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsNavRail extends StatelessWidget {
  const _SettingsNavRail({
    required this.activeSection,
    required this.onSelectSection,
  });

  final _SettingsSection activeSection;
  final ValueChanged<_SettingsSection> onSelectSection;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final entries = <(_SettingsSection, IconData, String)>[
      (_SettingsSection.general, Icons.tune_rounded, l10n.settingsSectionGeneral),
      (
        _SettingsSection.searchSources,
        Icons.travel_explore_rounded,
        l10n.settingsSectionSearchSources,
      ),
      (_SettingsSection.ai, Icons.auto_awesome_outlined, l10n.settingsSectionAi),
      (
        _SettingsSection.dataCache,
        Icons.storage_outlined,
        l10n.settingsSectionDataCache,
      ),
      (
        _SettingsSection.account,
        Icons.person_outline_rounded,
        l10n.settingsSectionAccount,
      ),
      (_SettingsSection.about, Icons.info_outline_rounded, l10n.settingsSectionAbout),
    ];

    return ListView(
      padding: EdgeInsets.all(spacing.sm + 2),
      children: [
        for (final (section, icon, label) in entries) ...[
          Material(
            color: activeSection == section
                ? colors.accentSubtle
                : Colors.transparent,
            borderRadius: BorderRadius.circular(radii.md),
            child: InkWell(
              key: Key('settings_nav_${section.name}'),
              borderRadius: BorderRadius.circular(radii.md),
              onTap: () => onSelectSection(section),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.sm + 4,
                  vertical: spacing.sm + 2,
                ),
                child: Row(
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: activeSection == section
                          ? colors.accent
                          : colors.textSecondary,
                    ),
                    SizedBox(width: spacing.sm + 2),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelLarge?.copyWith(
                          color: activeSection == section
                              ? colors.accent
                              : colors.textPrimary,
                          fontWeight: activeSection == section
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
        ],
      ],
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
    super.key,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.accentSubtle,
                    borderRadius: BorderRadius.circular(radii.sm),
                  ),
                  child: Icon(icon, size: 18, color: colors.accent),
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: spacing.md),
            Divider(color: colors.border),
            SizedBox(height: spacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

class _SettingsControlRow extends StatelessWidget {
  const _SettingsControlRow({
    required this.title,
    this.description,
    required this.trailing,
  });

  final String title;
  final String? description;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;
    final desc = description?.trim();
    final hasDescription = desc != null && desc.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackVertically = constraints.maxWidth < 500;
        final textBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
            ),
            if (hasDescription) ...[
              const SizedBox(height: 2),
              Text(
                desc,
                style:
                    textTheme.bodySmall?.copyWith(color: colors.textSecondary),
              ),
            ],
          ],
        );

        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              textBlock,
              SizedBox(height: spacing.sm),
              trailing,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: textBlock),
            SizedBox(width: spacing.md),
            trailing,
          ],
        );
      },
    );
  }
}

class _GeneralSectionContent extends StatelessWidget {
  const _GeneralSectionContent({
    required this.themeState,
    required this.settings,
    required this.onThemeChanged,
    required this.onLocaleChanged,
    required this.onAutoTranslateChanged,
    required this.onShowVpnHintsChanged,
  });

  final ThemeSettingsState themeState;
  final AppSettingsState settings;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<String> onLocaleChanged;
  final ValueChanged<bool> onAutoTranslateChanged;
  final ValueChanged<bool> onShowVpnHintsChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final spacing = context.spacing;
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsControlRow(
          title: l10n.themeLabel,
          description: l10n.settingsThemeDescription,
          trailing: SegmentedButton<ThemeMode>(
            key: const Key('settings_theme_selector'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text(l10n.themeLight),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text(l10n.themeDark),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text(l10n.themeSystem),
              ),
            ],
            selected: {themeState.themeMode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onThemeChanged(selection.first);
              }
            },
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SettingsControlRow(
          title: l10n.languageLabel,
          description: l10n.settingsLanguageDescription,
          trailing: SegmentedButton<String>(
            key: const Key('settings_locale_selector'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment<String>(
                value: 'ru',
                label: Text(l10n.languageRu),
              ),
              ButtonSegment<String>(
                value: 'en',
                label: Text(l10n.languageEn),
              ),
            ],
            selected: {themeState.locale.languageCode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                onLocaleChanged(selection.first);
              }
            },
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SettingsControlRow(
          title: l10n.settingsAutoTranslateTitle,
          description: l10n.settingsAutoTranslateDescription,
          trailing: Switch(
            key: const Key('settings_auto_translate_switch'),
            value: settings.autoTranslate,
            onChanged: onAutoTranslateChanged,
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SettingsControlRow(
          title: l10n.settingsShowVpnHintsTitle,
          description: l10n.settingsShowVpnHintsDescription,
          trailing: Switch(
            key: const Key('settings_show_vpn_hints_switch'),
            value: settings.showVpnHints,
            onChanged: onShowVpnHintsChanged,
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        const LanguagePacksSection(),
      ],
    );
  }
}

typedef _SaveApiKeysCallback = Future<void> Function({
  required String epoConsumerKey,
  required String epoConsumerSecret,
  required String usptoPatentsViewApiKey,
  required String usptoOdpApiKey,
  required String rospatentApiToken,
});

typedef _AddCustomSiteCallback = Future<void> Function({
  required String name,
  required String urlTemplate,
});

class _SearchSourcesSectionContent extends StatelessWidget {
  const _SearchSourcesSectionContent({
    required this.settings,
    required this.onToggleLanguage,
    required this.onToggleCountry,
    required this.onToggleSource,
    required this.onAddCustomSite,
    required this.onToggleCustomSite,
    required this.onRemoveCustomSite,
    required this.onSaveApiKeys,
  });

  final AppSettingsState settings;
  final ValueChanged<String> onToggleLanguage;
  final ValueChanged<String> onToggleCountry;
  final ValueChanged<String> onToggleSource;
  final _AddCustomSiteCallback onAddCustomSite;
  final ValueChanged<String> onToggleCustomSite;
  final ValueChanged<String> onRemoveCustomSite;
  final _SaveApiKeysCallback onSaveApiKeys;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.settingsSearchLanguagesTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsSearchLanguagesDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            for (final lang in kAvailableSearchLanguages)
              ModeChip(
                key: Key('settings_search_lang_$lang'),
                label: _searchLangLabel(l10n, lang),
                selected: settings.searchLanguages.contains(lang),
                onSelected: (_) => onToggleLanguage(lang),
              ),
          ],
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsSearchCountriesTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsSearchCountriesDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            for (final country in kAvailableSearchCountries)
              ModeChip(
                key: Key('settings_search_country_$country'),
                label: _countryLabel(l10n, country),
                selected: settings.searchCountries.contains(country),
                onSelected: (_) => onToggleCountry(country),
              ),
          ],
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsEnabledSourcesTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsEnabledSourcesDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        for (var i = 0; i < kAvailablePatentSources.length; i++) ...[
          _SettingsControlRow(
            title: _sourceTitle(l10n, kAvailablePatentSources[i]),
            trailing: Switch(
              key: Key('settings_source_${kAvailablePatentSources[i]}'),
              value:
                  settings.enabledSources.contains(kAvailablePatentSources[i]),
              onChanged: (_) => onToggleSource(kAvailablePatentSources[i]),
            ),
          ),
          if (i < kAvailablePatentSources.length - 1) ...[
            SizedBox(height: spacing.xs),
            Divider(color: colors.border),
            SizedBox(height: spacing.xs),
          ],
        ],
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _CustomSitesSection(
          sites: settings.customSites,
          onAddCustomSite: onAddCustomSite,
          onToggleCustomSite: onToggleCustomSite,
          onRemoveCustomSite: onRemoveCustomSite,
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SourceApiKeysSection(
          settings: settings,
          onSaveApiKeys: onSaveApiKeys,
        ),
      ],
    );
  }

  static String _searchLangLabel(AppLocalizations l10n, String code) {
    return switch (code) {
      'en' => l10n.settingsSearchLangEn,
      'ru' => l10n.settingsSearchLangRu,
      'zh' => l10n.settingsSearchLangZh,
      'ja' => l10n.settingsSearchLangJa,
      'ko' => l10n.settingsSearchLangKo,
      'de' => l10n.settingsSearchLangDe,
      'fr' => l10n.settingsSearchLangFr,
      'es' => l10n.settingsSearchLangEs,
      _ => code.toUpperCase(),
    };
  }

  static String _countryLabel(AppLocalizations l10n, String code) {
    return switch (code) {
      'WO' => l10n.settingsCountryWo,
      'EP' => l10n.settingsCountryEp,
      'US' => l10n.settingsCountryUs,
      'RU' => l10n.settingsCountryRu,
      'CN' => l10n.settingsCountryCn,
      'JP' => l10n.settingsCountryJp,
      'KR' => l10n.settingsCountryKr,
      'DE' => l10n.settingsCountryDe,
      'FR' => l10n.settingsCountryFr,
      'GB' => l10n.settingsCountryGb,
      'CA' => l10n.settingsCountryCa,
      'AU' => l10n.settingsCountryAu,
      _ => code,
    };
  }

  static String _sourceTitle(AppLocalizations l10n, String sourceId) {
    return switch (sourceId) {
      'google_patents' => l10n.settingsSourceGooglePatents,
      'rospatent_api' => l10n.settingsSourceRospatentApi,
      'rospatent_opendata' => l10n.settingsSourceRospatent,
      'epo_ops' => l10n.settingsSourceEpoOps,
      'uspto' => l10n.settingsSourceUspto,
      'openalex' => l10n.settingsSourceOpenAlex,
      'crossref' => l10n.settingsSourceCrossRef,
      'arxiv' => l10n.settingsSourceArxiv,
      'zenodo' => l10n.settingsSourceZenodo,
      'osti_us' => l10n.settingsSourceOstiUs,
      'nasa_ntrs' => l10n.settingsSourceNasaNtrs,
      'pubmed_us' => l10n.settingsSourcePubmedUs,
      'clinicaltrials_us' => l10n.settingsSourceClinicalTrialsUs,
      'hal_fr' => l10n.settingsSourceHalFr,
      'econbiz_de' => l10n.settingsSourceEconbizDe,
      'datacite_de' => l10n.settingsSourceDataciteDe,
      'europe_pmc' => l10n.settingsSourceEuropePmc,
      'ukri_uk' => l10n.settingsSourceUkriUk,
      'openaire_eu' => l10n.settingsSourceOpenaireEu,
      'doaj' => l10n.settingsSourceDoaj,
      'cinii_jp' => l10n.settingsSourceCiniiJp,
      'open_canada' => l10n.settingsSourceOpenCanada,
      'csiro_au' => l10n.settingsSourceCsiroAu,
      'internet_archive' => l10n.settingsSourceInternetArchive,
      'plos' => l10n.settingsSourcePlos,
      _ => sourceId,
    };
  }
}

class _CustomSitesSection extends StatelessWidget {
  const _CustomSitesSection({
    required this.sites,
    required this.onAddCustomSite,
    required this.onToggleCustomSite,
    required this.onRemoveCustomSite,
  });

  final List<CustomSiteSource> sites;
  final _AddCustomSiteCallback onAddCustomSite;
  final ValueChanged<String> onToggleCustomSite;
  final ValueChanged<String> onRemoveCustomSite;

  Future<void> _openAddDialog(BuildContext context) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _AddCustomSiteDialog(),
    );
    if (result != null) {
      await onAddCustomSite(name: result.$1, urlTemplate: result.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      key: const Key('settings_custom_sites_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsCustomSitesTitle,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.settingsCustomSitesDescription,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: spacing.md),
            AppButton(
              key: const Key('settings_add_custom_site_button'),
              label: l10n.settingsCustomSitesAddButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.add_rounded,
              onPressed: () => unawaited(_openAddDialog(context)),
            ),
          ],
        ),
        SizedBox(height: spacing.sm),
        if (sites.isEmpty)
          Container(
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(color: colors.border),
            ),
            child: Text(
              l10n.settingsCustomSitesEmpty,
              style: textTheme.bodySmall?.copyWith(color: colors.textMuted),
            ),
          )
        else
          for (var i = 0; i < sites.length; i++) ...[
            Container(
              key: Key('settings_custom_site_row_${sites[i].id}'),
              padding: EdgeInsets.symmetric(
                horizontal: spacing.md,
                vertical: spacing.sm,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceElevated,
                borderRadius: BorderRadius.circular(radii.md),
                border: Border.all(color: colors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sites[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          sites[i].urlTemplate,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.mono(colors, fontSize: 12)
                              .copyWith(color: colors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(width: spacing.sm),
                  Switch(
                    key: Key('settings_custom_site_switch_${sites[i].id}'),
                    value: sites[i].enabled,
                    onChanged: (_) => onToggleCustomSite(sites[i].id),
                  ),
                  SizedBox(width: spacing.xs),
                  AppTooltip(
                    message: l10n.settingsCustomSitesRemoveTooltip,
                    child: IconButton(
                      key: Key('settings_custom_site_remove_${sites[i].id}'),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: colors.textMuted,
                      ),
                      tooltip: l10n.settingsCustomSitesRemoveTooltip,
                      onPressed: () => onRemoveCustomSite(sites[i].id),
                    ),
                  ),
                ],
              ),
            ),
            if (i < sites.length - 1) SizedBox(height: spacing.sm),
          ],
      ],
    );
  }
}

class _AddCustomSiteDialog extends StatefulWidget {
  const _AddCustomSiteDialog();

  @override
  State<_AddCustomSiteDialog> createState() => _AddCustomSiteDialogState();
}

class _AddCustomSiteDialogState extends State<_AddCustomSiteDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _urlController = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _submit(AppLocalizations l10n) {
    final name = _nameController.text.trim();
    final url = _urlController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = l10n.settingsCustomSitesValidationName);
      return;
    }
    final uri = Uri.tryParse(url);
    final isValidHttp = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.trim().isNotEmpty;
    if (!isValidHttp) {
      setState(() => _errorText = l10n.settingsCustomSitesValidationUrl);
      return;
    }
    Navigator.of(context).pop((name, url));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return AppDialog(
      key: const Key('settings_add_custom_site_dialog'),
      title: l10n.settingsCustomSitesDialogTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('settings_custom_site_name_input'),
            controller: _nameController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.settingsCustomSitesNameLabel,
              hintText: l10n.settingsCustomSitesNameHint,
              isDense: true,
            ),
          ),
          SizedBox(height: spacing.md),
          TextField(
            key: const Key('settings_custom_site_url_input'),
            controller: _urlController,
            decoration: InputDecoration(
              labelText: l10n.settingsCustomSitesUrlLabel,
              hintText: l10n.settingsCustomSitesUrlHint,
              isDense: true,
            ),
            onSubmitted: (_) => _submit(l10n),
          ),
          if (_errorText != null) ...[
            SizedBox(height: spacing.sm),
            Text(
              _errorText!,
              key: const Key('settings_custom_site_error'),
              style: textTheme.bodySmall?.copyWith(color: colors.statusRevoked),
            ),
          ],
        ],
      ),
      secondaryActionKey: const Key('settings_custom_site_cancel_button'),
      secondaryActionLabel: l10n.settingsDialogCancel,
      onSecondaryAction: () => Navigator.of(context).pop(),
      primaryActionKey: const Key('settings_custom_site_save_button'),
      primaryActionLabel: l10n.settingsCustomSitesSaveButton,
      onPrimaryAction: () => _submit(l10n),
    );
  }
}

class _SourceApiKeysSection extends StatefulWidget {
  const _SourceApiKeysSection({
    required this.settings,
    required this.onSaveApiKeys,
  });

  final AppSettingsState settings;
  final _SaveApiKeysCallback onSaveApiKeys;

  @override
  State<_SourceApiKeysSection> createState() => _SourceApiKeysSectionState();
}

class _SourceApiKeysSectionState extends State<_SourceApiKeysSection> {
  late final TextEditingController _epoKeyController;
  late final TextEditingController _epoSecretController;
  late final TextEditingController _usptoPvController;
  late final TextEditingController _usptoOdpController;
  late final TextEditingController _rospatentTokenController;

  bool _isSaving = false;
  bool _showSavedBanner = false;

  @override
  void initState() {
    super.initState();
    _epoKeyController = TextEditingController(
      text: widget.settings.epoConsumerKey,
    );
    _epoSecretController = TextEditingController(
      text: widget.settings.epoConsumerSecret,
    );
    _usptoPvController = TextEditingController(
      text: widget.settings.usptoPatentsViewApiKey,
    );
    _usptoOdpController = TextEditingController(
      text: widget.settings.usptoOdpApiKey,
    );
    _rospatentTokenController = TextEditingController(
      text: widget.settings.rospatentApiToken,
    );
  }

  @override
  void didUpdateWidget(covariant _SourceApiKeysSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController(
      _epoKeyController,
      oldWidget.settings.epoConsumerKey,
      widget.settings.epoConsumerKey,
    );
    _syncController(
      _epoSecretController,
      oldWidget.settings.epoConsumerSecret,
      widget.settings.epoConsumerSecret,
    );
    _syncController(
      _usptoPvController,
      oldWidget.settings.usptoPatentsViewApiKey,
      widget.settings.usptoPatentsViewApiKey,
    );
    _syncController(
      _usptoOdpController,
      oldWidget.settings.usptoOdpApiKey,
      widget.settings.usptoOdpApiKey,
    );
    _syncController(
      _rospatentTokenController,
      oldWidget.settings.rospatentApiToken,
      widget.settings.rospatentApiToken,
    );
  }

  void _syncController(
    TextEditingController controller,
    String oldVal,
    String newVal,
  ) {
    if (oldVal != newVal && controller.text != newVal) {
      controller.text = newVal;
    }
  }

  @override
  void dispose() {
    _epoKeyController.dispose();
    _epoSecretController.dispose();
    _usptoPvController.dispose();
    _usptoOdpController.dispose();
    _rospatentTokenController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _showSavedBanner = false;
    });
    try {
      await widget.onSaveApiKeys(
        epoConsumerKey: _epoKeyController.text,
        epoConsumerSecret: _epoSecretController.text,
        usptoPatentsViewApiKey: _usptoPvController.text,
        usptoOdpApiKey: _usptoOdpController.text,
        rospatentApiToken: _rospatentTokenController.text,
      );
      if (!mounted) return;
      setState(() {
        _showSavedBanner = true;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildKeyField({
    required Key fieldKey,
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      key: fieldKey,
      controller: controller,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
      ),
    );
  }

  Future<void> _showApiKeysGuideDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AppDialog(
        key: const Key('settings_api_keys_guide_dialog'),
        title: l10n.settingsApiKeysGuideTitle,
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: SingleChildScrollView(
            child: SelectableText(
              l10n.settingsApiKeysGuideBody,
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    height: 1.55,
                    color: dialogContext.colors.textSecondary,
                  ),
            ),
          ),
        ),
        primaryActionKey: const Key('settings_api_keys_guide_close_button'),
        primaryActionLabel: l10n.settingsDialogClose,
        onPrimaryAction: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      key: const Key('settings_api_keys_section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsApiKeysTitle,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.settingsApiKeysDescription,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: spacing.md),
            AppButton(
              key: const Key('settings_api_keys_guide_button'),
              label: l10n.settingsApiKeysGuideButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.help_outline_rounded,
              onPressed: () => unawaited(_showApiKeysGuideDialog(context, l10n)),
            ),
          ],
        ),
        SizedBox(height: spacing.md),
        _buildKeyField(
          fieldKey: const Key('settings_api_key_epo_consumer_key'),
          controller: _epoKeyController,
          label: l10n.settingsApiKeyEpoConsumerKeyLabel,
        ),
        SizedBox(height: spacing.sm),
        _buildKeyField(
          fieldKey: const Key('settings_api_key_epo_consumer_secret'),
          controller: _epoSecretController,
          label: l10n.settingsApiKeyEpoConsumerSecretLabel,
        ),
        SizedBox(height: spacing.sm),
        _buildKeyField(
          fieldKey: const Key('settings_api_key_uspto_patentsview'),
          controller: _usptoPvController,
          label: l10n.settingsApiKeyUsptoPatentsViewLabel,
        ),
        SizedBox(height: spacing.sm),
        _buildKeyField(
          fieldKey: const Key('settings_api_key_uspto_odp'),
          controller: _usptoOdpController,
          label: l10n.settingsApiKeyUsptoOdpLabel,
        ),
        SizedBox(height: spacing.sm),
        _buildKeyField(
          fieldKey: const Key('settings_api_key_rospatent_token'),
          controller: _rospatentTokenController,
          label: l10n.settingsApiKeyRospatentTokenLabel,
        ),
        SizedBox(height: spacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            key: const Key('settings_save_api_keys_button'),
            label: l10n.settingsApiKeysSaveButton,
            variant: AppButtonVariant.primary,
            size: AppButtonSize.sm,
            icon: Icons.key_rounded,
            isLoading: _isSaving,
            onPressed: _isSaving ? null : _handleSave,
          ),
        ),
        if (_showSavedBanner) ...[
          SizedBox(height: spacing.sm),
          Container(
            key: const Key('settings_api_keys_saved_banner'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm,
            ),
            decoration: BoxDecoration(
              color: colors.statusActiveSubtle,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(
                color: colors.statusActive.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: colors.statusActive,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    l10n.settingsApiKeysSavedMessage,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.statusActive,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AiSectionContent extends StatefulWidget {
  const _AiSectionContent({
    required this.settings,
    required this.onSelectMode,
    required this.onSaveAiProviderConfig,
    required this.onFetchModels,
    required this.onTaskTranslationChanged,
    required this.onTaskSearchChanged,
  });

  final AppSettingsState settings;
  final ValueChanged<AiMode> onSelectMode;
  final Future<void> Function({
    required String providerUrl,
    required String apiKey,
    String model,
  }) onSaveAiProviderConfig;
  final AiModelsFetcher onFetchModels;
  final ValueChanged<bool> onTaskTranslationChanged;
  final ValueChanged<bool> onTaskSearchChanged;

  @override
  State<_AiSectionContent> createState() => _AiSectionContentState();
}

class _AiSectionContentState extends State<_AiSectionContent> {
  late final TextEditingController _providerUrlController;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _modelController;
  String? _urlError;
  bool _isSaving = false;
  bool _showSavedBanner = false;
  List<AiProviderModelInfo> _discoveredModels = const <AiProviderModelInfo>[];
  bool _isFetchingModels = false;
  String? _modelsError;
  bool _modelsFetchedOnce = false;

  @override
  void initState() {
    super.initState();
    _providerUrlController = TextEditingController(
      text: widget.settings.aiProviderUrl,
    );
    _apiKeyController = TextEditingController(
      text: widget.settings.aiProviderApiKey,
    );
    _modelController = TextEditingController(
      text: widget.settings.aiProviderModel,
    );
  }

  @override
  void didUpdateWidget(covariant _AiSectionContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.aiProviderUrl != widget.settings.aiProviderUrl &&
        _providerUrlController.text != widget.settings.aiProviderUrl) {
      _providerUrlController.text = widget.settings.aiProviderUrl;
    }
    if (oldWidget.settings.aiProviderApiKey !=
            widget.settings.aiProviderApiKey &&
        _apiKeyController.text != widget.settings.aiProviderApiKey) {
      _apiKeyController.text = widget.settings.aiProviderApiKey;
    }
    if (oldWidget.settings.aiProviderModel != widget.settings.aiProviderModel &&
        _modelController.text != widget.settings.aiProviderModel) {
      _modelController.text = widget.settings.aiProviderModel;
    }
  }

  @override
  void dispose() {
    _providerUrlController.dispose();
    _apiKeyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  Future<void> _handleSaveProviderConfig(AppLocalizations l10n) async {
    if (_isSaving) return;
    final trimmedUrl = _providerUrlController.text.trim();
    if (trimmedUrl.isNotEmpty &&
        !CustomAiProvider.isValidProviderUrl(trimmedUrl)) {
      setState(() {
        _urlError = l10n.settingsAiProviderUrlInvalid;
        _showSavedBanner = false;
      });
      return;
    }
    setState(() {
      _urlError = null;
      _isSaving = true;
      _showSavedBanner = false;
    });
    try {
      await widget.onSaveAiProviderConfig(
        providerUrl: trimmedUrl,
        apiKey: _apiKeyController.text,
        model: _modelController.text,
      );
      if (!mounted) return;
      setState(() {
        _showSavedBanner = true;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _handleFetchModels(AppLocalizations l10n) async {
    if (_isFetchingModels) return;
    final trimmedUrl = _providerUrlController.text.trim();
    final trimmedKey = _apiKeyController.text.trim();
    if (!CustomAiProvider.isValidProviderUrl(trimmedUrl)) {
      setState(() {
        _urlError = l10n.settingsAiProviderUrlInvalid;
        _modelsError = null;
        _modelsFetchedOnce = false;
      });
      return;
    }
    if (trimmedKey.isEmpty) {
      setState(() {
        _urlError = null;
        _modelsError = l10n.settingsAiModelsNeedCredentials;
        _modelsFetchedOnce = false;
      });
      return;
    }

    setState(() {
      _urlError = null;
      _modelsError = null;
      _isFetchingModels = true;
      _showSavedBanner = false;
    });

    try {
      final models = await widget.onFetchModels(
        providerUrl: trimmedUrl,
        apiKey: trimmedKey,
      );
      if (!mounted) return;
      final currentModel = _modelController.text.trim();
      if (models.isNotEmpty && currentModel.isEmpty) {
        final preferred = CustomAiProvider.resolveDefaultModel(
          Uri.parse(trimmedUrl),
        );
        final match = models.where((m) => m.id == preferred);
        _modelController.text =
            match.isNotEmpty ? match.first.id : models.first.id;
      }
      setState(() {
        _discoveredModels = models;
        _modelsFetchedOnce = true;
        _modelsError = models.isEmpty ? l10n.settingsAiModelsEmpty : null;
      });
    } catch (error) {
      if (!mounted) return;
      final details = error is ProviderException
          ? error.message
          : error.toString().replaceFirst('Exception: ', '');
      setState(() {
        _discoveredModels = const <AiProviderModelInfo>[];
        _modelsFetchedOnce = true;
        _modelsError = l10n.settingsAiModelsError(details);
      });
    } finally {
      if (mounted) {
        setState(() => _isFetchingModels = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final settings = widget.settings;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final sizeDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 220);
    final switchDuration =
        disableAnimations ? Duration.zero : const Duration(milliseconds: 180);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.settingsAiModeTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsAiModeDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            ModeChip(
              key: const Key('settings_ai_mode_local'),
              label: l10n.settingsAiModeLocal,
              icon: Icons.memory_rounded,
              selected: settings.aiMode == AiMode.local,
              enabled: true,
              onSelected: (_) => widget.onSelectMode(AiMode.local),
            ),
            ModeChip(
              key: const Key('settings_ai_mode_byok'),
              label: l10n.settingsAiModeByok,
              icon: Icons.key_outlined,
              selected: settings.aiMode == AiMode.byok,
              enabled: true,
              onSelected: (_) => widget.onSelectMode(AiMode.byok),
            ),
            ModeChip(
              key: const Key('settings_ai_mode_subscription'),
              label: l10n.settingsAiModeSubscription,
              icon: Icons.cloud_outlined,
              selected: settings.aiMode == AiMode.subscription,
              enabled: false,
              soonLabel: l10n.modeSoonLabel,
              tooltip: l10n.settingsAiModeSoonTooltip,
            ),
          ],
        ),
        AnimatedSize(
          duration: sizeDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: switchDuration,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            child: settings.aiMode == AiMode.byok
                ? Padding(
                    key: const ValueKey<String>('settings_ai_byok_card'),
                    padding: EdgeInsets.only(top: spacing.md),
                    child: Container(
                      padding: EdgeInsets.all(spacing.md),
                      decoration: BoxDecoration(
                        color: colors.surfaceElevated,
                        borderRadius: BorderRadius.circular(radii.md),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.settingsAiProviderTitle,
                            style: textTheme.labelLarge?.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.settingsAiProviderHint,
                            style: textTheme.bodySmall?.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          SizedBox(height: spacing.sm),
                          TextField(
                            key: const Key('settings_ai_provider_url_field'),
                            controller: _providerUrlController,
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            enableSuggestions: false,
                            onChanged: (_) {
                              if (_urlError != null ||
                                  _discoveredModels.isNotEmpty ||
                                  _modelsFetchedOnce ||
                                  _modelsError != null) {
                                setState(() {
                                  _urlError = null;
                                  _discoveredModels =
                                      const <AiProviderModelInfo>[];
                                  _modelsFetchedOnce = false;
                                  _modelsError = null;
                                });
                              }
                            },
                            decoration: InputDecoration(
                              labelText: l10n.settingsAiProviderUrlLabel,
                              hintText: l10n.settingsAiProviderUrlPlaceholder,
                              errorText: _urlError,
                              isDense: true,
                            ),
                          ),
                          SizedBox(height: spacing.sm),
                          TextField(
                            key: const Key('settings_ai_api_key_field'),
                            controller: _apiKeyController,
                            obscureText: true,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: l10n.settingsAiApiKeyLabel,
                              isDense: true,
                            ),
                          ),
                          SizedBox(height: spacing.sm),
                          Wrap(
                            spacing: spacing.sm,
                            runSpacing: spacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AppButton(
                                key: const Key(
                                  'settings_fetch_ai_models_button',
                                ),
                                label: _isFetchingModels
                                    ? l10n.settingsAiFetchingModels
                                    : l10n.settingsAiFetchModelsButton,
                                variant: AppButtonVariant.secondary,
                                size: AppButtonSize.sm,
                                icon: Icons.manage_search_rounded,
                                isLoading: _isFetchingModels,
                                onPressed: _isFetchingModels
                                    ? null
                                    : () => _handleFetchModels(l10n),
                              ),
                              if (_modelsFetchedOnce &&
                                  _discoveredModels.isNotEmpty)
                                Text(
                                  l10n.settingsAiModelsFound(
                                    _discoveredModels.length,
                                  ),
                                  key: const Key(
                                    'settings_ai_models_count_text',
                                  ),
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.statusActive,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                            ],
                          ),
                          if (_modelsError != null) ...[
                            SizedBox(height: spacing.sm),
                            Container(
                              key: const Key(
                                'settings_ai_models_error_banner',
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: spacing.md,
                                vertical: spacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(radii.md),
                                border: Border.all(color: colors.border),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: colors.textSecondary,
                                  ),
                                  SizedBox(width: spacing.sm),
                                  Expanded(
                                    child: Text(
                                      _modelsError!,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_discoveredModels.isNotEmpty) ...[
                            SizedBox(height: spacing.sm),
                            Builder(
                              builder: (context) {
                                final currentModel =
                                    _modelController.text.trim();
                                final selectedValue = _discoveredModels
                                        .any((m) => m.id == currentModel)
                                    ? currentModel
                                    : null;
                                return DropdownButtonFormField<String>(
                                  key: ValueKey<String>(
                                    'settings_ai_model_dropdown_${selectedValue ?? ''}_${_discoveredModels.length}',
                                  ),
                                  initialValue: selectedValue,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: l10n.settingsAiModelsSelectLabel,
                                    isDense: true,
                                  ),
                                  items: _discoveredModels
                                      .map(
                                        (m) => DropdownMenuItem<String>(
                                          value: m.id,
                                          child: Text(
                                            m.label,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(growable: false),
                                  onChanged: (value) {
                                    if (value == null) return;
                                    setState(() {
                                      _modelController.text = value;
                                      _showSavedBanner = false;
                                    });
                                  },
                                );
                              },
                            ),
                          ],
                          SizedBox(height: spacing.sm),
                          TextField(
                            key: const Key('settings_ai_model_field'),
                            controller: _modelController,
                            autocorrect: false,
                            enableSuggestions: false,
                            onChanged: (_) => setState(() {
                              _showSavedBanner = false;
                            }),
                            decoration: InputDecoration(
                              labelText: l10n.settingsAiModelLabel,
                              hintText: l10n.settingsAiModelPlaceholder,
                              isDense: true,
                            ),
                          ),
                          SizedBox(height: spacing.sm),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: AppButton(
                              key: const Key(
                                'settings_save_ai_provider_button',
                              ),
                              label: l10n.settingsAiProviderSaveButton,
                              variant: AppButtonVariant.primary,
                              size: AppButtonSize.sm,
                              icon: Icons.key_rounded,
                              isLoading: _isSaving,
                              onPressed: _isSaving
                                  ? null
                                  : () => _handleSaveProviderConfig(l10n),
                            ),
                          ),
                          if (_showSavedBanner) ...[
                            SizedBox(height: spacing.sm),
                            Container(
                              key: const Key(
                                'settings_ai_provider_saved_banner',
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: spacing.md,
                                vertical: spacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: colors.statusActiveSubtle,
                                borderRadius: BorderRadius.circular(radii.md),
                                border: Border.all(
                                  color: colors.statusActive
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 16,
                                    color: colors.statusActive,
                                  ),
                                  SizedBox(width: spacing.sm),
                                  Expanded(
                                    child: Text(
                                      l10n.settingsAiProviderSavedMessage,
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colors.statusActive,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(
                    key: ValueKey<String>('settings_ai_byok_hidden'),
                  ),
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsAiTasksTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.sm),
        _SettingsControlRow(
          title: l10n.settingsAiTaskTranslationTitle,
          description: l10n.settingsAiTaskTranslationDescription,
          trailing: Switch(
            key: const Key('settings_ai_task_translation_switch'),
            value: settings.aiTaskTranslation,
            onChanged: widget.onTaskTranslationChanged,
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SettingsControlRow(
          title: l10n.settingsAiTaskSearchTitle,
          description: l10n.settingsAiTaskSearchDescription,
          trailing: Switch(
            key: const Key('settings_ai_task_search_switch'),
            value: settings.aiTaskSearch,
            onChanged: widget.onTaskSearchChanged,
          ),
        ),
      ],
    );
  }
}

class _DataCacheSectionContent extends StatelessWidget {
  const _DataCacheSectionContent({
    required this.statusMessage,
    required this.onClearHistory,
    required this.onClearCache,
  });

  final String? statusMessage;
  final VoidCallback onClearHistory;
  final VoidCallback onClearCache;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsControlRow(
          title: l10n.settingsClearHistoryTitle,
          description: l10n.settingsClearHistoryDescription,
          trailing: AppButton(
            key: const Key('settings_clear_history_button'),
            label: l10n.settingsClearHistoryButton,
            variant: AppButtonVariant.danger,
            size: AppButtonSize.sm,
            icon: Icons.delete_sweep_outlined,
            onPressed: onClearHistory,
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        _SettingsControlRow(
          title: l10n.settingsClearCacheTitle,
          description: l10n.settingsClearCacheDescription,
          trailing: AppButton(
            key: const Key('settings_clear_cache_button'),
            label: l10n.settingsClearCacheButton,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.sm,
            icon: Icons.cleaning_services_outlined,
            onPressed: onClearCache,
          ),
        ),
        if (statusMessage != null) ...[
          SizedBox(height: spacing.md),
          Container(
            key: const Key('settings_data_status_banner'),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm,
            ),
            decoration: BoxDecoration(
              color: colors.statusActiveSubtle,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(
                color: colors.statusActive.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: colors.statusActive,
                ),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    statusMessage!,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.statusActive,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AccountSectionContent extends StatelessWidget {
  const _AccountSectionContent({
    required this.profile,
  });

  final UserProfile? profile;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final displayName = profile?.displayName ?? 'Guest';
    final isGuest = profile?.isGuest ?? true;
    final uuid = profile?.id ?? '—';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('settings_account_profile_card'),
          padding: EdgeInsets.all(spacing.md),
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(radii.md),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.accentSubtle,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 20,
                  color: colors.accent,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: spacing.sm,
                      runSpacing: spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          displayName,
                          style: textTheme.titleSmall?.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (isGuest)
                          Container(
                            key: const Key('settings_account_guest_badge'),
                            padding: EdgeInsets.symmetric(
                              horizontal: spacing.sm,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.accentSubtle,
                              borderRadius: BorderRadius.circular(radii.pill),
                              border: Border.all(
                                color: colors.accent.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              l10n.homeGuestProfileLabel,
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: spacing.xs),
                    Text(
                      '${l10n.settingsAccountProfileIdLabel}: $uuid',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsAccountSignInTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsAccountSignInDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        _DisabledCloudSignInButton(
          key: const Key('settings_yandex_signin_button'),
          icon: Icons.account_circle_outlined,
          label: l10n.welcomeAuthYandex,
          soonLabel: l10n.modeSoonLabel,
          tooltipMessage: l10n.welcomeRemoteAuthSoonTooltip,
        ),
        SizedBox(height: spacing.sm),
        _DisabledCloudSignInButton(
          key: const Key('settings_email_signin_button'),
          icon: Icons.mail_outline_rounded,
          label: l10n.welcomeAuthEmail,
          soonLabel: l10n.modeSoonLabel,
          tooltipMessage: l10n.welcomeRemoteAuthSoonTooltip,
        ),
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsAccountBackupTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsAccountBackupDescription,
          style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
        ),
        SizedBox(height: spacing.sm),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            AppButton(
              key: const Key('settings_export_patdata_button'),
              label: l10n.settingsAccountExportButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.upload_file_outlined,
              onPressed: () => context.push('/transfer?tab=export'),
            ),
            AppButton(
              key: const Key('settings_import_patdata_button'),
              label: l10n.settingsAccountImportButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.download_outlined,
              onPressed: () => context.push('/transfer?tab=import'),
            ),
          ],
        ),
      ],
    );
  }
}

class _DisabledCloudSignInButton extends StatelessWidget {
  const _DisabledCloudSignInButton({
    required this.icon,
    required this.label,
    required this.soonLabel,
    required this.tooltipMessage,
    super.key,
  });

  final IconData icon;
  final String label;
  final String soonLabel;
  final String tooltipMessage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return AppTooltip(
      message: tooltipMessage,
      child: Semantics(
        button: true,
        enabled: false,
        label: '$label ($soonLabel)',
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: EdgeInsets.symmetric(
              horizontal: spacing.md,
              vertical: spacing.sm,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: colors.textMuted),
                SizedBox(width: spacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelLarge?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                ),
                SizedBox(width: spacing.sm),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: spacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(radii.pill),
                    border: Border.all(color: colors.border),
                  ),
                  child: Text(
                    soonLabel,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      height: 1.2,
                      color: colors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AboutSectionContent extends ConsumerWidget {
  const _AboutSectionContent();

  Future<void> _showDocumentDialog(
    BuildContext context, {
    required Key dialogKey,
    required String title,
    required String body,
    required String closeLabel,
  }) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AppDialog(
        key: dialogKey,
        title: title,
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: SingleChildScrollView(
            child: SelectableText(
              body,
              style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    height: 1.55,
                    color: dialogContext.colors.textSecondary,
                  ),
            ),
          ),
        ),
        primaryActionKey: const Key('settings_legal_dialog_close_button'),
        primaryActionLabel: closeLabel,
        onPrimaryAction: () => Navigator.of(dialogContext).pop(),
      ),
    );
  }

  static String _formatReleaseDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _formatSizeMb(AppLocalizations l10n, int sizeBytes) {
    if (sizeBytes <= 0) {
      return l10n.settingsLanguagePackSizeMb('0');
    }
    final mb = sizeBytes / (1024 * 1024);
    final formatted = mb >= 10
        ? mb.round().toString()
        : (mb >= 0.1 ? mb.toStringAsFixed(1) : '< 0.1');
    return l10n.settingsLanguagePackSizeMb(formatted);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;
    final isRu = Localizations.localeOf(context).languageCode == 'ru';

    final updateState = ref.watch(updateControllerProvider);
    final updateController = ref.read(updateControllerProvider.notifier);
    final currentVersion = ref.watch(updateCurrentVersionProvider);
    final availableManifest = updateState.availableManifest;

    final changelog = availableManifest == null
        ? ''
        : (isRu
            ? (availableManifest.changelogRu.trim().isNotEmpty
                ? availableManifest.changelogRu.trim()
                : availableManifest.changelogEn.trim())
            : (availableManifest.changelogEn.trim().isNotEmpty
                ? availableManifest.changelogEn.trim()
                : availableManifest.changelogRu.trim()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsControlRow(
          title: l10n.settingsAboutVersionLabel,
          description: currentVersion,
          trailing: AppButton(
            key: const Key('settings_check_updates_button'),
            label: l10n.settingsCheckUpdatesButton,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.sm,
            icon: Icons.system_update_alt_rounded,
            isLoading: updateState.isChecking,
            onPressed: updateState.isChecking
                ? null
                : () => unawaited(updateController.checkForUpdates()),
          ),
        ),
        if (updateState.isUpToDate) ...[
          SizedBox(height: spacing.sm),
          _AboutStatusBanner(
            key: const Key('settings_updates_status_banner'),
            icon: Icons.verified_outlined,
            message: l10n.settingsUpdatesUpToDate(currentVersion),
            foregroundColor: colors.statusActive,
            backgroundColor: colors.statusActiveSubtle,
          ),
        ] else if (updateState.checkError != null) ...[
          SizedBox(height: spacing.sm),
          _AboutStatusBanner(
            key: const Key('settings_updates_error_banner'),
            icon: Icons.error_outline_rounded,
            message: l10n.settingsUpdatesCheckFailed(updateState.checkError!),
            foregroundColor: colors.statusRevoked,
            backgroundColor: colors.statusRevokedSubtle,
          ),
        ] else if (availableManifest != null) ...[
          SizedBox(height: spacing.sm),
          Container(
            key: const Key('settings_update_available_card'),
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceElevated,
              borderRadius: BorderRadius.circular(radii.md),
              border: Border.all(
                color: colors.accent.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: spacing.sm,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.new_releases_outlined,
                      size: 18,
                      color: colors.accent,
                    ),
                    Text(
                      l10n.settingsUpdatesAvailableTitle(
                        availableManifest.version,
                      ),
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      l10n.settingsUpdatesReleaseDate(
                        _formatReleaseDate(availableManifest.releaseDate),
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                    if (updateState.requiresForcedUpdate)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: spacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.statusPendingSubtle,
                          borderRadius: BorderRadius.circular(radii.pill),
                          border: Border.all(
                            color: colors.statusPending.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          l10n.settingsUpdatesMandatoryBadge,
                          style: textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                            color: colors.statusPending,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                if (changelog.isNotEmpty) ...[
                  SizedBox(height: spacing.sm),
                  Text(
                    l10n.settingsUpdatesChangelogLabel,
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    changelog,
                    key: const Key('settings_update_changelog_text'),
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
                SizedBox(height: spacing.md),
                if (updateState.downloadedInstaller != null) ...[
                  _AboutStatusBanner(
                    key: const Key('settings_update_ready_banner'),
                    icon: Icons.verified_user_outlined,
                    message: l10n.settingsUpdatesReadyToInstall(
                      availableManifest.version,
                    ),
                    foregroundColor: colors.statusActive,
                    backgroundColor: colors.statusActiveSubtle,
                  ),
                  SizedBox(height: spacing.sm),
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppButton(
                        key: const Key('settings_launch_installer_button'),
                        label: l10n.settingsUpdatesLaunchInstallerButton,
                        icon: Icons.install_desktop_rounded,
                        size: AppButtonSize.sm,
                        isLoading: updateState.isLaunchingInstaller,
                        onPressed: updateState.isLaunchingInstaller
                            ? null
                            : () =>
                                unawaited(updateController.launchInstaller()),
                      ),
                      if (updateState.installerLaunched)
                        Text(
                          l10n.settingsUpdatesInstallerLaunched,
                          key: const Key('settings_update_launched_text'),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.statusActive,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  if (updateState.launchError != null) ...[
                    SizedBox(height: spacing.sm),
                    _AboutStatusBanner(
                      key: const Key('settings_update_launch_error_banner'),
                      icon: Icons.error_outline_rounded,
                      message: l10n.settingsUpdatesLaunchError,
                      foregroundColor: colors.statusRevoked,
                      backgroundColor: colors.statusRevokedSubtle,
                    ),
                  ],
                ] else if (updateState.isDownloading) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(radii.pill),
                    child: LinearProgressIndicator(
                      key: const Key('settings_update_progress_bar'),
                      value: (updateState.downloadProgress?.progress ?? 0.0)
                          .clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: colors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(colors.accent),
                    ),
                  ),
                  SizedBox(height: spacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          updateState.isVerifying
                              ? l10n.settingsUpdatesVerifying
                              : l10n.settingsUpdatesDownloading(
                                  ((updateState.downloadProgress?.progress ??
                                              0.0)
                                          .clamp(0.0, 1.0) *
                                      100)
                                      .round(),
                                ),
                          style: textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      SizedBox(width: spacing.sm),
                      AppButton(
                        key: const Key('settings_update_cancel_button'),
                        label: l10n.settingsUpdatesCancelButton,
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.sm,
                        icon: Icons.close_rounded,
                        onPressed: updateController.cancelDownload,
                      ),
                    ],
                  ),
                ] else ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton(
                      key: const Key('settings_update_download_button'),
                      label: l10n.settingsUpdatesDownloadButton(
                        _formatSizeMb(l10n, availableManifest.sizeBytes),
                      ),
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.sm,
                      icon: Icons.download_rounded,
                      onPressed: () =>
                          unawaited(updateController.downloadAndVerifyUpdate()),
                    ),
                  ),
                  if (updateState.downloadError != null) ...[
                    SizedBox(height: spacing.sm),
                    _AboutStatusBanner(
                      key: const Key('settings_update_download_error_banner'),
                      icon: Icons.error_outline_rounded,
                      message: l10n.settingsUpdatesDownloadError(
                        updateState.downloadError!,
                      ),
                      foregroundColor: colors.statusRevoked,
                      backgroundColor: colors.statusRevokedSubtle,
                    ),
                  ] else if (updateState.wasDownloadCancelled) ...[
                    SizedBox(height: spacing.sm),
                    Text(
                      l10n.settingsUpdatesCancelled,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.statusPending,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
        SizedBox(height: spacing.md),
        Divider(color: colors.border),
        SizedBox(height: spacing.md),
        Text(
          l10n.settingsAboutDisclaimerTitle,
          style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
        ),
        SizedBox(height: spacing.xs),
        Container(
          padding: EdgeInsets.all(spacing.md),
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(radii.md),
            border: Border.all(color: colors.border),
          ),
          child: Text(
            l10n.settingsAboutDisclaimerBody,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ),
        SizedBox(height: spacing.md),
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.sm,
          children: [
            AppButton(
              key: const Key('settings_privacy_policy_button'),
              label: l10n.settingsPrivacyPolicyButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.privacy_tip_outlined,
              onPressed: () => _showDocumentDialog(
                context,
                dialogKey: const Key('settings_privacy_policy_dialog'),
                title: l10n.settingsPrivacyPolicyTitle,
                body: l10n.settingsPrivacyPolicyBody,
                closeLabel: l10n.settingsDialogClose,
              ),
            ),
            AppButton(
              key: const Key('settings_terms_of_use_button'),
              label: l10n.settingsTermsOfUseButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.description_outlined,
              onPressed: () => _showDocumentDialog(
                context,
                dialogKey: const Key('settings_terms_of_use_dialog'),
                title: l10n.settingsTermsOfUseTitle,
                body: l10n.settingsTermsOfUseBody,
                closeLabel: l10n.settingsDialogClose,
              ),
            ),
            AppButton(
              key: const Key('settings_legal_disclaimer_button'),
              label: l10n.settingsLegalDisclaimerButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.gavel_outlined,
              onPressed: () => _showDocumentDialog(
                context,
                dialogKey: const Key('settings_legal_disclaimer_dialog'),
                title: l10n.settingsLegalDisclaimerDialogTitle,
                body: l10n.settingsLegalDisclaimerDialogBody,
                closeLabel: l10n.settingsDialogClose,
              ),
            ),
            AppButton(
              key: const Key('settings_open_source_licenses_button'),
              label: l10n.settingsOpenSourceLicensesButton,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              icon: Icons.code_rounded,
              onPressed: () => _showDocumentDialog(
                context,
                dialogKey: const Key('settings_open_source_licenses_dialog'),
                title: l10n.settingsOpenSourceLicensesTitle,
                body: l10n.settingsOpenSourceLicensesBody,
                closeLabel: l10n.settingsDialogClose,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AboutStatusBanner extends StatelessWidget {
  const _AboutStatusBanner({
    required this.icon,
    required this.message,
    required this.foregroundColor,
    required this.backgroundColor,
    super.key,
  });

  final IconData icon;
  final String message;
  final Color foregroundColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.sm,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: foregroundColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: foregroundColor),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
