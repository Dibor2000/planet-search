import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app/database_provider.dart';
import '../../app/theme_controller.dart';
import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';
import '../settings/settings_controller.dart';

/// Encrypted `.patdata` Export & Import Device Transfer Wizard screen.
class TransferWizardScreen extends ConsumerStatefulWidget {
  const TransferWizardScreen({
    this.initialTabIndex = 0,
    super.key,
  });

  final int initialTabIndex;

  @override
  ConsumerState<TransferWizardScreen> createState() =>
      _TransferWizardScreenState();
}

class _TransferWizardScreenState extends ConsumerState<TransferWizardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Export state
  bool _includeHistory = true;
  bool _includeFavorites = true;
  bool _includeCollections = true;
  bool _includeNotes = true;
  bool _includeSavedSearches = true;
  bool _includeSettings = true;
  bool _includeTranslationCache = true;
  final TextEditingController _exportPasswordController =
      TextEditingController();
  final TextEditingController _exportConfirmPasswordController =
      TextEditingController();
  final TextEditingController _exportPathController = TextEditingController();
  bool _isExporting = false;
  String? _exportSuccessMessage;
  String? _exportErrorMessage;

  // Import state
  final TextEditingController _importPathController = TextEditingController();
  final TextEditingController _importPasswordController =
      TextEditingController();
  ConflictResolutionStrategy _strategy =
      ConflictResolutionStrategy.lastWriteWins;
  bool _isImporting = false;
  PatdataImportSummary? _importSummary;
  String? _importErrorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _initDefaultPath();
  }

  Future<void> _initDefaultPath() async {
    Directory baseDir;
    try {
      baseDir = await getApplicationDocumentsDirectory();
    } on MissingPluginException {
      baseDir = Directory.systemTemp;
    } catch (_) {
      baseDir = Directory.systemTemp;
    }
    if (!mounted) return;
    final defaultPath = p.join(baseDir.path, 'patent_search_backup.patdata');
    if (_exportPathController.text.isEmpty) {
      _exportPathController.text = defaultPath;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _exportPasswordController.dispose();
    _exportConfirmPasswordController.dispose();
    _exportPathController.dispose();
    _importPathController.dispose();
    _importPasswordController.dispose();
    super.dispose();
  }

  Future<void> _runExport() async {
    final l10n = AppLocalizations.of(context)!;
    final hasAnyCategory = _includeHistory ||
        _includeFavorites ||
        _includeCollections ||
        _includeNotes ||
        _includeSavedSearches ||
        _includeSettings ||
        _includeTranslationCache;

    if (!hasAnyCategory) {
      setState(() {
        _exportErrorMessage = l10n.transferErrorNoCategory;
        _exportSuccessMessage = null;
      });
      return;
    }

    final password = _exportPasswordController.text;
    final confirmPassword = _exportConfirmPasswordController.text;
    if (password.isEmpty) {
      setState(() {
        _exportErrorMessage = l10n.transferErrorEmptyPassword;
        _exportSuccessMessage = null;
      });
      return;
    }
    if (password != confirmPassword) {
      setState(() {
        _exportErrorMessage = l10n.transferErrorPasswordMismatch;
        _exportSuccessMessage = null;
      });
      return;
    }

    final rawPath = _exportPathController.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _exportErrorMessage = l10n.transferErrorEmptyPath;
        _exportSuccessMessage = null;
      });
      return;
    }

    setState(() {
      _isExporting = true;
      _exportErrorMessage = null;
      _exportSuccessMessage = null;
    });

    try {
      final db = ref.read(appDatabaseProvider);
      final service = PatdataService(db);
      final options = PatdataExportOptions(
        includeHistory: _includeHistory,
        includeFavorites: _includeFavorites,
        includeCollections: _includeCollections,
        includeNotes: _includeNotes,
        includeSavedSearches: _includeSavedSearches,
        includeSettings: _includeSettings,
        includeTranslationCache: _includeTranslationCache,
      );

      final bytes = await service.exportArchive(
        password: password,
        options: options,
      );

      final targetFile = File(rawPath);
      await targetFile.parent.create(recursive: true);
      await targetFile.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _exportSuccessMessage = l10n.transferExportSuccess(
          bytes.length,
          targetFile.path,
        );
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _exportErrorMessage = l10n.transferErrorGeneric(error.toString());
      });
    }
  }

  Future<void> _runImport() async {
    final l10n = AppLocalizations.of(context)!;
    final rawPath = _importPathController.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _importErrorMessage = l10n.transferErrorEmptyPath;
        _importSummary = null;
      });
      return;
    }

    final password = _importPasswordController.text;
    if (password.isEmpty) {
      setState(() {
        _importErrorMessage = l10n.transferErrorEmptyPassword;
        _importSummary = null;
      });
      return;
    }

    setState(() {
      _isImporting = true;
      _importErrorMessage = null;
      _importSummary = null;
    });

    final sourceFile = File(rawPath);
    if (!await sourceFile.exists()) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importErrorMessage = l10n.transferErrorFileNotFound(rawPath);
        _importSummary = null;
      });
      return;
    }

    try {
      final bytes = await sourceFile.readAsBytes();
      final db = ref.read(appDatabaseProvider);
      final service = PatdataService(db);
      final summary = await service.importArchive(
        bytes: bytes,
        password: password,
        strategy: _strategy,
      );

      ref.invalidate(themeControllerProvider);
      ref.invalidate(settingsControllerProvider);

      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importSummary = summary;
      });
    } on PatdataInvalidPasswordException {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importErrorMessage = l10n.transferErrorInvalidPassword;
      });
    } on PatdataUnsupportedVersionException catch (error) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importErrorMessage = l10n.transferErrorCorrupted(error.message);
      });
    } on PatdataCorruptedException catch (error) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importErrorMessage = l10n.transferErrorCorrupted(error.message);
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isImporting = false;
        _importErrorMessage = l10n.transferErrorGeneric(error.toString());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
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
                    key: const Key('transfer_back_button'),
                    label: l10n.transferBackButton,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    icon: Icons.arrow_back_rounded,
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/settings');
                      }
                    },
                  ),
                  SizedBox(width: spacing.sm),
                  Icon(
                    Icons.sync_lock_rounded,
                    size: 19,
                    color: colors.accent,
                  ),
                  SizedBox(width: spacing.sm),
                  Expanded(
                    child: Text(
                      l10n.transferTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: colors.surface,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                child: TabBar(
                  controller: _tabController,
                  labelColor: colors.accent,
                  unselectedLabelColor: colors.textSecondary,
                  indicatorColor: colors.accent,
                  tabs: [
                    Tab(
                      key: const Key('transfer_tab_export'),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      text: l10n.transferTabExport,
                    ),
                    Tab(
                      key: const Key('transfer_tab_import'),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      text: l10n.transferTabImport,
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildExportTab(context),
                  _buildImportTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExportTab(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: EdgeInsets.all(spacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.transferExportSubtitle,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(height: spacing.lg),
                  Text(
                    l10n.transferExportCategoriesTitle,
                    style: textTheme.titleSmall,
                  ),
                  SizedBox(height: spacing.xs),
                  CheckboxListTile(
                    key: const Key('transfer_export_history'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeHistory,
                    title: Text(l10n.transferCategoryHistory),
                    onChanged: (v) =>
                        setState(() => _includeHistory = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_favorites'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeFavorites,
                    title: Text(l10n.transferCategoryFavorites),
                    onChanged: (v) =>
                        setState(() => _includeFavorites = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_collections'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeCollections,
                    title: Text(l10n.transferCategoryCollections),
                    onChanged: (v) =>
                        setState(() => _includeCollections = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_notes'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeNotes,
                    title: Text(l10n.transferCategoryNotes),
                    onChanged: (v) =>
                        setState(() => _includeNotes = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_saved_searches'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeSavedSearches,
                    title: Text(l10n.transferCategorySavedSearches),
                    onChanged: (v) =>
                        setState(() => _includeSavedSearches = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_settings'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeSettings,
                    title: Text(l10n.transferCategorySettings),
                    onChanged: (v) =>
                        setState(() => _includeSettings = v ?? false),
                  ),
                  CheckboxListTile(
                    key: const Key('transfer_export_translation_cache'),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: _includeTranslationCache,
                    title: Text(l10n.transferCategoryTranslationCache),
                    onChanged: (v) =>
                        setState(() => _includeTranslationCache = v ?? false),
                  ),
                  SizedBox(height: spacing.md),
                  TextField(
                    key: const Key('transfer_export_password_input'),
                    controller: _exportPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.transferExportPasswordLabel,
                      hintText: l10n.transferExportPasswordHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  TextField(
                    key: const Key('transfer_export_confirm_password_input'),
                    controller: _exportConfirmPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.transferExportConfirmPasswordLabel,
                      hintText: l10n.transferExportConfirmPasswordHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  TextField(
                    key: const Key('transfer_export_path_input'),
                    controller: _exportPathController,
                    decoration: InputDecoration(
                      labelText: l10n.transferExportPathLabel,
                      hintText: l10n.transferExportPathHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: spacing.lg),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppButton(
                      key: const Key('transfer_export_button'),
                      label: l10n.transferExportAction,
                      icon: Icons.lock_outline_rounded,
                      isLoading: _isExporting,
                      onPressed: _isExporting ? null : _runExport,
                    ),
                  ),
                  if (_exportErrorMessage != null) ...[
                    SizedBox(height: spacing.md),
                    _StatusBanner(
                      key: const Key('transfer_export_error_banner'),
                      icon: Icons.error_outline_rounded,
                      message: _exportErrorMessage!,
                      color: colors.statusRevoked,
                      backgroundColor: colors.statusRevokedSubtle,
                      radii: radii,
                      spacing: spacing,
                    ),
                  ],
                  if (_exportSuccessMessage != null) ...[
                    SizedBox(height: spacing.md),
                    _StatusBanner(
                      key: const Key('transfer_export_success_banner'),
                      icon: Icons.check_circle_outline_rounded,
                      message: _exportSuccessMessage!,
                      color: colors.statusActive,
                      backgroundColor: colors.statusActiveSubtle,
                      radii: radii,
                      spacing: spacing,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImportTab(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: EdgeInsets.all(spacing.lg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(spacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.transferImportSubtitle,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(height: spacing.lg),
                  TextField(
                    key: const Key('transfer_import_path_input'),
                    controller: _importPathController,
                    decoration: InputDecoration(
                      labelText: l10n.transferImportPathLabel,
                      hintText: l10n.transferImportPathHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  TextField(
                    key: const Key('transfer_import_password_input'),
                    controller: _importPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: l10n.transferImportPasswordLabel,
                      hintText: l10n.transferImportPasswordHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SizedBox(height: spacing.md),
                  Text(
                    l10n.transferImportStrategyTitle,
                    style: textTheme.titleSmall,
                  ),
                  SizedBox(height: spacing.sm),
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.sm,
                    children: [
                      ModeChip(
                        key: const Key('transfer_strategy_lastWriteWins'),
                        label: l10n.transferStrategyLastWriteWins,
                        selected:
                            _strategy == ConflictResolutionStrategy.lastWriteWins,
                        onSelected: (_) => setState(
                          () => _strategy =
                              ConflictResolutionStrategy.lastWriteWins,
                        ),
                      ),
                      ModeChip(
                        key: const Key('transfer_strategy_preferIncoming'),
                        label: l10n.transferStrategyPreferIncoming,
                        selected: _strategy ==
                            ConflictResolutionStrategy.preferIncoming,
                        onSelected: (_) => setState(
                          () => _strategy =
                              ConflictResolutionStrategy.preferIncoming,
                        ),
                      ),
                      ModeChip(
                        key: const Key('transfer_strategy_preferLocal'),
                        label: l10n.transferStrategyPreferLocal,
                        selected:
                            _strategy == ConflictResolutionStrategy.preferLocal,
                        onSelected: (_) => setState(
                          () =>
                              _strategy = ConflictResolutionStrategy.preferLocal,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.lg),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AppButton(
                      key: const Key('transfer_import_button'),
                      label: l10n.transferImportAction,
                      icon: Icons.download_done_rounded,
                      isLoading: _isImporting,
                      onPressed: _isImporting ? null : _runImport,
                    ),
                  ),
                  if (_importErrorMessage != null) ...[
                    SizedBox(height: spacing.md),
                    _StatusBanner(
                      key: const Key('transfer_import_error_banner'),
                      icon: Icons.error_outline_rounded,
                      message: _importErrorMessage!,
                      color: colors.statusRevoked,
                      backgroundColor: colors.statusRevokedSubtle,
                      radii: radii,
                      spacing: spacing,
                    ),
                  ],
                  if (_importSummary != null) ...[
                    SizedBox(height: spacing.md),
                    _ImportSummaryCard(summary: _importSummary!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.icon,
    required this.message,
    required this.color,
    required this.backgroundColor,
    required this.radii,
    required this.spacing,
    super.key,
  });

  final IconData icon;
  final String message;
  final Color color;
  final Color backgroundColor;
  final AppRadiiTokens radii;
  final AppSpacingTokens spacing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.md,
        vertical: spacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          SizedBox(width: spacing.sm),
          Expanded(
            child: Text(
              message,
              style: textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportSummaryCard extends StatelessWidget {
  const _ImportSummaryCard({required this.summary});

  final PatdataImportSummary summary;

  String _entityLabel(AppLocalizations l10n, String entity) {
    return switch (entity) {
      PatdataService.entityCollections => l10n.transferCategoryCollections,
      PatdataService.entityFavorites => l10n.transferCategoryFavorites,
      PatdataService.entityNotes => l10n.transferCategoryNotes,
      PatdataService.entitySearchHistory => l10n.transferCategoryHistory,
      PatdataService.entitySavedSearches => l10n.transferCategorySavedSearches,
      PatdataService.entitySettings => l10n.transferCategorySettings,
      PatdataService.entityTranslationCache =>
        l10n.transferCategoryTranslationCache,
      _ => entity,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    final entityKeys = <String>{
      ...summary.importedCounts.keys,
      ...summary.updatedCounts.keys,
      ...summary.skippedCounts.keys,
    }.toList(growable: false);

    return Container(
      key: const Key('transfer_import_summary_card'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.statusActiveSubtle,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: colors.statusActive.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle_outline_rounded,
                size: 18,
                color: colors.statusActive,
              ),
              SizedBox(width: spacing.sm),
              Text(
                l10n.transferImportSummaryTitle,
                style: textTheme.titleSmall?.copyWith(
                  color: colors.statusActive,
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            l10n.transferImportSummaryTotals(
              summary.totalImported,
              summary.totalUpdated,
              summary.totalSkipped,
              summary.conflicts.length,
            ),
            style: textTheme.bodyMedium?.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (entityKeys.isNotEmpty) ...[
            SizedBox(height: spacing.sm),
            for (final entity in entityKeys)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '${_entityLabel(l10n, entity)}: '
                  '+${summary.importedCounts[entity] ?? 0} / '
                  '~${summary.updatedCounts[entity] ?? 0} / '
                  '=${summary.skippedCounts[entity] ?? 0}',
                  style: AppTypography.mono(colors, fontSize: 12),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
