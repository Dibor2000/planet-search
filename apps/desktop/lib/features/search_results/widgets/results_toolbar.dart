import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/app_localizations.dart';
import '../results_filter_sort.dart';
import 'patent_result_card.dart';

/// Compact toolbar for result counts, sorting, and live faceted filtering.
class ResultsToolbar extends StatefulWidget {
  const ResultsToolbar({
    required this.shownCount,
    required this.filteredCount,
    required this.totalCount,
    required this.filterState,
    required this.facets,
    required this.onSortFieldChanged,
    required this.onToggleSortDirection,
    required this.onToggleCountry,
    required this.onToggleStatus,
    required this.onYearFromChanged,
    required this.onYearToChanged,
    required this.onIpcPrefixChanged,
    required this.onResetFilters,
    super.key,
  });

  final int shownCount;
  final int filteredCount;
  final int totalCount;
  final ResultsFilterState filterState;
  final ResultFacets facets;
  final ValueChanged<PatentSortField> onSortFieldChanged;
  final VoidCallback onToggleSortDirection;
  final ValueChanged<String> onToggleCountry;
  final ValueChanged<PatentStatus> onToggleStatus;
  final ValueChanged<int?> onYearFromChanged;
  final ValueChanged<int?> onYearToChanged;
  final ValueChanged<String> onIpcPrefixChanged;
  final VoidCallback onResetFilters;

  @override
  State<ResultsToolbar> createState() => _ResultsToolbarState();
}

class _ResultsToolbarState extends State<ResultsToolbar> {
  late final TextEditingController _yearFromController;
  late final TextEditingController _yearToController;
  late final TextEditingController _ipcController;
  bool _filtersExpanded = false;

  @override
  void initState() {
    super.initState();
    _yearFromController = TextEditingController(
      text: widget.filterState.yearFrom?.toString() ?? '',
    );
    _yearToController = TextEditingController(
      text: widget.filterState.yearTo?.toString() ?? '',
    );
    _ipcController = TextEditingController(
      text: widget.filterState.ipcPrefix,
    );
  }

  @override
  void didUpdateWidget(covariant ResultsToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncYearController(
      controller: _yearFromController,
      oldValue: oldWidget.filterState.yearFrom,
      newValue: widget.filterState.yearFrom,
    );
    _syncYearController(
      controller: _yearToController,
      oldValue: oldWidget.filterState.yearTo,
      newValue: widget.filterState.yearTo,
    );
    if (widget.filterState.ipcPrefix != _ipcController.text) {
      _ipcController.value = TextEditingValue(
        text: widget.filterState.ipcPrefix,
        selection: TextSelection.collapsed(
          offset: widget.filterState.ipcPrefix.length,
        ),
      );
    }
  }

  void _syncYearController({
    required TextEditingController controller,
    required int? oldValue,
    required int? newValue,
  }) {
    if (newValue == null && oldValue != null) {
      if (controller.text.trim().length == 4) {
        controller.clear();
      }
      return;
    }
    if (newValue != null && controller.text.trim() != '$newValue') {
      final next = '$newValue';
      controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  @override
  void dispose() {
    _yearFromController.dispose();
    _yearToController.dispose();
    _ipcController.dispose();
    super.dispose();
  }

  void _handleYearInput(String raw, ValueChanged<int?> onChanged) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      onChanged(null);
      return;
    }
    if (trimmed.length == 4) {
      final parsed = int.tryParse(trimmed);
      if (parsed != null) {
        onChanged(parsed);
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

    final counterLabel = widget.filteredCount == widget.totalCount
        ? l10n.resultsShowingCount(widget.shownCount, widget.filteredCount)
        : l10n.resultsShowingFilteredCount(
            widget.shownCount,
            widget.filteredCount,
            widget.totalCount,
          );

    final availableCountries = <String>{
      ...widget.facets.countries,
      ...widget.filterState.countries.map((c) => c.trim().toUpperCase()),
    }.toList(growable: false);

    final availableStatuses = <PatentStatus>{
      ...widget.facets.statuses,
      ...widget.filterState.statuses,
    }.toList(growable: false);

    final showFiltersPanel =
        _filtersExpanded || widget.filterState.hasActiveFilters;

    return Container(
      key: const Key('results_toolbar'),
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm + 4,
        vertical: spacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            children: <Widget>[
              Text(
                counterLabel,
                key: const Key('results_counter_text'),
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: spacing.xs + 2,
                runSpacing: spacing.xs,
                children: <Widget>[
                  Text(
                    l10n.resultsSortLabel,
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                  Container(
                    height: 30,
                    padding: EdgeInsets.symmetric(horizontal: spacing.sm),
                    decoration: BoxDecoration(
                      color: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(radii.sm),
                      border: Border.all(color: colors.border),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<PatentSortField>(
                        key: const Key('results_sort_dropdown'),
                        value: widget.filterState.sortField,
                        isDense: true,
                        dropdownColor: colors.surface,
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textPrimary,
                        ),
                        icon: Icon(
                          Icons.expand_more_rounded,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                        items: PatentSortField.values
                            .map(
                              (field) => DropdownMenuItem<PatentSortField>(
                                value: field,
                                child: Text(_sortLabel(l10n, field)),
                              ),
                            )
                            .toList(growable: false),
                        onChanged: (field) {
                          if (field != null) {
                            widget.onSortFieldChanged(field);
                          }
                        },
                      ),
                    ),
                  ),
                  AppTooltip(
                    message: widget.filterState.sortAscending
                        ? l10n.resultsSortAscendingTooltip
                        : l10n.resultsSortDescendingTooltip,
                    child: SizedBox(
                      height: 30,
                      width: 30,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceElevated,
                          borderRadius: BorderRadius.circular(radii.sm),
                          border: Border.all(color: colors.border),
                        ),
                        child: IconButton(
                          key: const Key('results_sort_direction'),
                          padding: EdgeInsets.zero,
                          iconSize: 16,
                          color: colors.textPrimary,
                          tooltip: widget.filterState.sortAscending
                              ? l10n.resultsSortAscendingTooltip
                              : l10n.resultsSortDescendingTooltip,
                          icon: Icon(
                            widget.filterState.sortAscending
                                ? Icons.arrow_upward_rounded
                                : Icons.arrow_downward_rounded,
                          ),
                          onPressed: widget.onToggleSortDirection,
                        ),
                      ),
                    ),
                  ),
                  AppButton(
                    key: const Key('results_toggle_filters_button'),
                    label: l10n.resultsFiltersButton,
                    variant: showFiltersPanel
                        ? AppButtonVariant.primary
                        : AppButtonVariant.secondary,
                    size: AppButtonSize.sm,
                    icon: Icons.tune_rounded,
                    onPressed: () {
                      setState(() {
                        _filtersExpanded = !_filtersExpanded;
                      });
                    },
                  ),
                  if (widget.filterState.hasActiveFilters)
                    AppButton(
                      key: const Key('results_reset_filters_button'),
                      label: l10n.resultsResetFiltersButton,
                      variant: AppButtonVariant.ghost,
                      size: AppButtonSize.sm,
                      icon: Icons.filter_alt_off_outlined,
                      onPressed: widget.onResetFilters,
                    ),
                ],
              ),
            ],
          ),
          if (showFiltersPanel) ...<Widget>[
            SizedBox(height: spacing.xs + 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: spacing.sm,
              runSpacing: spacing.xs + 2,
              children: <Widget>[
                if (availableCountries.isNotEmpty) ...<Widget>[
                  Text(
                    '${l10n.resultsFilterCountryLabel}:',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                  for (final country in availableCountries)
                    _ToolbarFilterChip(
                      key: Key('filter_country_$country'),
                      label: countryFlagGlyph(country) != null
                          ? '${countryFlagGlyph(country)} $country'
                          : country,
                      selected: widget.filterState.countries
                          .map((c) => c.trim().toUpperCase())
                          .contains(country),
                      onTap: () => widget.onToggleCountry(country),
                    ),
                ],
                if (availableStatuses.isNotEmpty) ...<Widget>[
                  Text(
                    '${l10n.resultsFilterStatusLabel}:',
                    style: textTheme.labelSmall?.copyWith(
                      color: colors.textMuted,
                    ),
                  ),
                  for (final status in availableStatuses)
                    _ToolbarFilterChip(
                      key: Key('filter_status_${status.name}'),
                      label: _statusLabel(l10n, status),
                      selected: widget.filterState.statuses.contains(status),
                      onTap: () => widget.onToggleStatus(status),
                    ),
                ],
                SizedBox(
                  width: 84,
                  child: _CompactFilterInput(
                    fieldKey: const Key('filter_year_from'),
                    controller: _yearFromController,
                    hintText: l10n.resultsFilterYearFromHint,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    onChanged: (value) =>
                        _handleYearInput(value, widget.onYearFromChanged),
                  ),
                ),
                SizedBox(
                  width: 84,
                  child: _CompactFilterInput(
                    fieldKey: const Key('filter_year_to'),
                    controller: _yearToController,
                    hintText: l10n.resultsFilterYearToHint,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    onChanged: (value) =>
                        _handleYearInput(value, widget.onYearToChanged),
                  ),
                ),
                SizedBox(
                  width: 148,
                  child: _CompactFilterInput(
                    fieldKey: const Key('filter_ipc_prefix'),
                    controller: _ipcController,
                    hintText: l10n.resultsFilterIpcHint,
                    onChanged: widget.onIpcPrefixChanged,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _sortLabel(AppLocalizations l10n, PatentSortField field) {
    return switch (field) {
      PatentSortField.relevance => l10n.resultsSortRelevance,
      PatentSortField.filingDate => l10n.resultsSortFilingDate,
      PatentSortField.pubDate => l10n.resultsSortPubDate,
      PatentSortField.country => l10n.resultsSortCountry,
      PatentSortField.status => l10n.resultsSortStatus,
    };
  }

  static String _statusLabel(AppLocalizations l10n, PatentStatus status) {
    return switch (status) {
      PatentStatus.active => l10n.statusActive,
      PatentStatus.pending => l10n.statusPending,
      PatentStatus.expired => l10n.statusExpired,
      PatentStatus.revoked => l10n.statusRevoked,
      PatentStatus.unknown => l10n.statusUnknown,
    };
  }
}

class _ToolbarFilterChip extends StatelessWidget {
  const _ToolbarFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? colors.accentSubtle : colors.surfaceElevated,
        borderRadius: BorderRadius.circular(radii.pill),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radii.pill),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.sm,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radii.pill),
              border: Border.all(
                color: selected ? colors.accent : colors.border,
              ),
            ),
            child: Text(
              label,
              style: textTheme.labelSmall?.copyWith(
                color: selected ? colors.accent : colors.textSecondary,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactFilterInput extends StatelessWidget {
  const _CompactFilterInput({
    required this.fieldKey,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.keyboardType,
    this.inputFormatters,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: 30,
      child: TextField(
        key: fieldKey,
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        onChanged: onChanged,
        style: textTheme.labelMedium?.copyWith(
          color: colors.textPrimary,
        ),
        cursorColor: colors.accent,
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: textTheme.labelSmall?.copyWith(
            color: colors.textMuted,
          ),
          isDense: true,
          filled: true,
          fillColor: colors.surfaceElevated,
          contentPadding: EdgeInsets.symmetric(
            horizontal: spacing.sm,
            vertical: 6,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radii.sm),
            borderSide: BorderSide(color: colors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radii.sm),
            borderSide: BorderSide(color: colors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(radii.sm),
            borderSide: BorderSide(color: colors.accent, width: 1.5),
          ),
        ),
      ),
    );
  }
}
