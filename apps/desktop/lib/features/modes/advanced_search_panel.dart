import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../../design_system/design_system.dart';
import '../../l10n/app_localizations.dart';

/// Text fields targeted by an advanced patent search query.
enum PatentSearchField {
  title,
  abstract,
  claims,
}

/// Default full set of searchable patent text fields.
const Set<PatentSearchField> kAllPatentSearchFields = <PatentSearchField>{
  PatentSearchField.title,
  PatentSearchField.abstract,
  PatentSearchField.claims,
};

/// Country / patent office codes available in [AdvancedSearchPanel].
const List<String> kAdvancedSearchCountryOptions = <String>[
  'RU',
  'US',
  'EP',
  'WO',
  'CN',
  'JP',
  'KR',
  'DE',
];

/// Immutable structured filter parameters for [SearchMode.advanced].
@immutable
class AdvancedSearchParams {
  const AdvancedSearchParams({
    this.applicant = '',
    this.inventor = '',
    this.ipcCpc = '',
    this.countries = const <String>{},
    this.yearFrom,
    this.yearTo,
    this.status,
    this.searchFields = kAllPatentSearchFields,
  });

  final String applicant;
  final String inventor;
  final String ipcCpc;
  final Set<String> countries;
  final int? yearFrom;
  final int? yearTo;
  final PatentStatus? status;
  final Set<PatentSearchField> searchFields;

  /// Parses [ipcCpc] into normalized non-empty classification prefixes.
  List<String> get parsedIpcCodes {
    if (ipcCpc.trim().isEmpty) return const <String>[];
    return ipcCpc
        .split(RegExp(r'[,;\n]+'))
        .map((code) => code.trim().toUpperCase())
        .where((code) => code.isNotEmpty)
        .toList(growable: false);
  }

  /// Whether at least one structured filter or narrowed search field is active.
  bool get hasAnyFilter =>
      applicant.trim().isNotEmpty ||
      inventor.trim().isNotEmpty ||
      ipcCpc.trim().isNotEmpty ||
      countries.isNotEmpty ||
      yearFrom != null ||
      yearTo != null ||
      status != null ||
      !setEquals(searchFields, kAllPatentSearchFields);

  /// Derives a concise display query when the main search field is left empty.
  String buildSummaryLabel(String fallbackLabel) {
    final parts = <String>[
      if (applicant.trim().isNotEmpty) applicant.trim(),
      if (inventor.trim().isNotEmpty) inventor.trim(),
      if (ipcCpc.trim().isNotEmpty) ipcCpc.trim(),
      if (countries.isNotEmpty) countries.join(','),
      if (yearFrom != null || yearTo != null)
        '${yearFrom ?? '...'}–${yearTo ?? '...'}',
      if (status != null) status!.name,
    ];
    return parts.isEmpty ? fallbackLabel : parts.join(' · ');
  }

  /// Derives an effective query string for providers when the main box is empty.
  String buildEffectiveQuery(String mainQuery) {
    final trimmed = mainQuery.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final tokens = <String>[
      if (applicant.trim().isNotEmpty) applicant.trim(),
      if (inventor.trim().isNotEmpty) inventor.trim(),
      if (ipcCpc.trim().isNotEmpty) ipcCpc.trim(),
    ];
    return tokens.join(' ');
  }

  AdvancedSearchParams copyWith({
    String? applicant,
    String? inventor,
    String? ipcCpc,
    Set<String>? countries,
    int? yearFrom,
    bool clearYearFrom = false,
    int? yearTo,
    bool clearYearTo = false,
    PatentStatus? status,
    bool clearStatus = false,
    Set<PatentSearchField>? searchFields,
  }) {
    return AdvancedSearchParams(
      applicant: applicant ?? this.applicant,
      inventor: inventor ?? this.inventor,
      ipcCpc: ipcCpc ?? this.ipcCpc,
      countries: countries ?? this.countries,
      yearFrom: clearYearFrom ? null : (yearFrom ?? this.yearFrom),
      yearTo: clearYearTo ? null : (yearTo ?? this.yearTo),
      status: clearStatus ? null : (status ?? this.status),
      searchFields: searchFields ?? this.searchFields,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AdvancedSearchParams &&
        other.applicant == applicant &&
        other.inventor == inventor &&
        other.ipcCpc == ipcCpc &&
        setEquals(other.countries, countries) &&
        other.yearFrom == yearFrom &&
        other.yearTo == yearTo &&
        other.status == status &&
        setEquals(other.searchFields, searchFields);
  }

  @override
  int get hashCode => Object.hash(
        applicant,
        inventor,
        ipcCpc,
        Object.hashAllUnordered(countries),
        yearFrom,
        yearTo,
        status,
        Object.hashAllUnordered(searchFields),
      );
}

/// Structured advanced patent search form shown beneath the search bar when
/// [SearchMode.advanced] is selected.
class AdvancedSearchPanel extends StatefulWidget {
  const AdvancedSearchPanel({
    required this.params,
    required this.onChanged,
    required this.onSubmit,
    required this.onReset,
    this.isSearching = false,
    super.key,
  });

  final AdvancedSearchParams params;
  final ValueChanged<AdvancedSearchParams> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onReset;
  final bool isSearching;

  @override
  State<AdvancedSearchPanel> createState() => _AdvancedSearchPanelState();
}

class _AdvancedSearchPanelState extends State<AdvancedSearchPanel> {
  late final TextEditingController _applicantController;
  late final TextEditingController _inventorController;
  late final TextEditingController _ipcController;
  late final TextEditingController _yearFromController;
  late final TextEditingController _yearToController;

  @override
  void initState() {
    super.initState();
    _applicantController = TextEditingController(text: widget.params.applicant);
    _inventorController = TextEditingController(text: widget.params.inventor);
    _ipcController = TextEditingController(text: widget.params.ipcCpc);
    _yearFromController = TextEditingController(
      text: widget.params.yearFrom?.toString() ?? '',
    );
    _yearToController = TextEditingController(
      text: widget.params.yearTo?.toString() ?? '',
    );
  }

  @override
  void didUpdateWidget(covariant AdvancedSearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncText(_applicantController, widget.params.applicant);
    _syncText(_inventorController, widget.params.inventor);
    _syncText(_ipcController, widget.params.ipcCpc);
    _syncYearText(
      _yearFromController,
      oldWidget.params.yearFrom,
      widget.params.yearFrom,
    );
    _syncYearText(
      _yearToController,
      oldWidget.params.yearTo,
      widget.params.yearTo,
    );
  }

  void _syncText(TextEditingController controller, String target) {
    if (controller.text != target) {
      controller.value = TextEditingValue(
        text: target,
        selection: TextSelection.collapsed(offset: target.length),
      );
    }
  }

  void _syncYearText(
    TextEditingController controller,
    int? oldVal,
    int? newVal,
  ) {
    if (newVal == null && oldVal != null) {
      controller.clear();
      return;
    }
    if (newVal != null && controller.text.trim() != '$newVal') {
      final text = '$newVal';
      controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  @override
  void dispose() {
    _applicantController.dispose();
    _inventorController.dispose();
    _ipcController.dispose();
    _yearFromController.dispose();
    _yearToController.dispose();
    super.dispose();
  }

  void _handleYearChanged(String raw, {required bool isFrom}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      widget.onChanged(
        isFrom
            ? widget.params.copyWith(clearYearFrom: true)
            : widget.params.copyWith(clearYearTo: true),
      );
      return;
    }
    if (trimmed.length == 4) {
      final parsed = int.tryParse(trimmed);
      if (parsed != null) {
        widget.onChanged(
          isFrom
              ? widget.params.copyWith(yearFrom: parsed)
              : widget.params.copyWith(yearTo: parsed),
        );
      }
    }
  }

  void _toggleCountry(String code) {
    final upper = code.trim().toUpperCase();
    final next = Set<String>.from(widget.params.countries);
    if (!next.add(upper)) {
      next.remove(upper);
    }
    widget.onChanged(
      widget.params.copyWith(countries: Set<String>.unmodifiable(next)),
    );
  }

  void _toggleField(PatentSearchField field) {
    final next = Set<PatentSearchField>.from(widget.params.searchFields);
    if (next.contains(field)) {
      if (next.length == 1) {
        return;
      }
      next.remove(field);
    } else {
      next.add(field);
    }
    widget.onChanged(
      widget.params.copyWith(
        searchFields: Set<PatentSearchField>.unmodifiable(next),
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

    return Container(
      key: const Key('advanced_search_panel'),
      padding: EdgeInsets.all(spacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(radii.lg),
        border: Border.all(color: colors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 600;
          final fieldWidth = isWide
              ? (constraints.maxWidth - spacing.md * 2) / 3
              : constraints.maxWidth;
          final compactFieldWidth = isWide
              ? (constraints.maxWidth - spacing.md * 2) / 3
              : (constraints.maxWidth - spacing.sm) / 2;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(Icons.tune_rounded, size: 17, color: colors.accent),
                  SizedBox(width: spacing.xs + 2),
                  Expanded(
                    child: Text(
                      l10n.advancedSearchTitle,
                      style: textTheme.titleSmall,
                    ),
                  ),
                  AppButton(
                    key: const Key('advanced_reset_button'),
                    label: l10n.advancedSearchResetButton,
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.sm,
                    icon: Icons.restart_alt_rounded,
                    onPressed: widget.params.hasAnyFilter ? widget.onReset : null,
                  ),
                ],
              ),
              SizedBox(height: spacing.sm + 4),
              Wrap(
                spacing: spacing.md,
                runSpacing: spacing.sm + 4,
                children: <Widget>[
                  SizedBox(
                    width: fieldWidth,
                    child: _FormFieldInput(
                      fieldKey: const Key('advanced_applicant_field'),
                      controller: _applicantController,
                      label: l10n.advancedSearchApplicantLabel,
                      hintText: l10n.advancedSearchApplicantHint,
                      onChanged: (value) => widget.onChanged(
                        widget.params.copyWith(applicant: value),
                      ),
                      onSubmitted: (_) => widget.onSubmit(),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: _FormFieldInput(
                      fieldKey: const Key('advanced_inventor_field'),
                      controller: _inventorController,
                      label: l10n.advancedSearchInventorLabel,
                      hintText: l10n.advancedSearchInventorHint,
                      onChanged: (value) => widget.onChanged(
                        widget.params.copyWith(inventor: value),
                      ),
                      onSubmitted: (_) => widget.onSubmit(),
                    ),
                  ),
                  SizedBox(
                    width: fieldWidth,
                    child: _FormFieldInput(
                      fieldKey: const Key('advanced_ipc_field'),
                      controller: _ipcController,
                      label: l10n.advancedSearchIpcLabel,
                      hintText: l10n.advancedSearchIpcHint,
                      onChanged: (value) => widget.onChanged(
                        widget.params.copyWith(ipcCpc: value),
                      ),
                      onSubmitted: (_) => widget.onSubmit(),
                    ),
                  ),
                  SizedBox(
                    width: compactFieldWidth,
                    child: _FormFieldInput(
                      fieldKey: const Key('advanced_year_from_field'),
                      controller: _yearFromController,
                      label: l10n.advancedSearchYearFromLabel,
                      hintText: '2015',
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      onChanged: (value) =>
                          _handleYearChanged(value, isFrom: true),
                      onSubmitted: (_) => widget.onSubmit(),
                    ),
                  ),
                  SizedBox(
                    width: compactFieldWidth,
                    child: _FormFieldInput(
                      fieldKey: const Key('advanced_year_to_field'),
                      controller: _yearToController,
                      label: l10n.advancedSearchYearToLabel,
                      hintText: '2026',
                      keyboardType: TextInputType.number,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      onChanged: (value) =>
                          _handleYearChanged(value, isFrom: false),
                      onSubmitted: (_) => widget.onSubmit(),
                    ),
                  ),
                  SizedBox(
                    width: isWide ? compactFieldWidth : constraints.maxWidth,
                    child: _StatusSelectField(
                      label: l10n.advancedSearchStatusLabel,
                      value: widget.params.status,
                      anyLabel: l10n.advancedSearchStatusAny,
                      statusLabelBuilder: (s) => _localizedStatus(l10n, s),
                      onChanged: (status) => widget.onChanged(
                        status == null
                            ? widget.params.copyWith(clearStatus: true)
                            : widget.params.copyWith(status: status),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.md),
              _ChipGroupSection(
                label: l10n.advancedSearchCountriesLabel,
                children: <Widget>[
                  for (final code in kAdvancedSearchCountryOptions)
                    _TogglePill(
                      key: Key('advanced_country_$code'),
                      label: code,
                      selected: widget.params.countries.contains(code),
                      onTap: () => _toggleCountry(code),
                    ),
                ],
              ),
              SizedBox(height: spacing.sm + 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: _ChipGroupSection(
                      label: l10n.advancedSearchFieldsLabel,
                      children: <Widget>[
                        for (final field in PatentSearchField.values)
                          _TogglePill(
                            key: Key('advanced_field_${field.name}'),
                            label: _fieldLabel(l10n, field),
                            selected:
                                widget.params.searchFields.contains(field),
                            onTap: () => _toggleField(field),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  AppButton(
                    key: const Key('advanced_submit_button'),
                    label: l10n.advancedSearchApplyButton,
                    icon: Icons.search_rounded,
                    isLoading: widget.isSearching,
                    onPressed: widget.isSearching ? null : widget.onSubmit,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _fieldLabel(AppLocalizations l10n, PatentSearchField field) {
    return switch (field) {
      PatentSearchField.title => l10n.advancedSearchFieldTitle,
      PatentSearchField.abstract => l10n.advancedSearchFieldAbstract,
      PatentSearchField.claims => l10n.advancedSearchFieldClaims,
    };
  }

  static String _localizedStatus(AppLocalizations l10n, PatentStatus status) {
    return switch (status) {
      PatentStatus.active => l10n.statusActive,
      PatentStatus.pending => l10n.statusPending,
      PatentStatus.expired => l10n.statusExpired,
      PatentStatus.revoked => l10n.statusRevoked,
      PatentStatus.unknown => l10n.statusUnknown,
    };
  }
}

class _FormFieldInput extends StatelessWidget {
  const _FormFieldInput({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.hintText,
    required this.onChanged,
    required this.onSubmitted,
    this.keyboardType,
    this.inputFormatters,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String hintText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 36,
          child: TextField(
            key: fieldKey,
            controller: controller,
            keyboardType: keyboardType,
            inputFormatters: inputFormatters,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: textTheme.bodySmall?.copyWith(color: colors.textPrimary),
            cursorColor: colors.accent,
            decoration: InputDecoration(
              hintText: hintText,
              hintStyle: textTheme.bodySmall?.copyWith(color: colors.textMuted),
              isDense: true,
              filled: true,
              fillColor: colors.surfaceElevated,
              contentPadding: EdgeInsets.symmetric(
                horizontal: spacing.sm + 2,
                vertical: 9,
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
        ),
      ],
    );
  }
}

class _StatusSelectField extends StatelessWidget {
  const _StatusSelectField({
    required this.label,
    required this.value,
    required this.anyLabel,
    required this.statusLabelBuilder,
    required this.onChanged,
  });

  final String label;
  final PatentStatus? value;
  final String anyLabel;
  final String Function(PatentStatus) statusLabelBuilder;
  final ValueChanged<PatentStatus?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final radii = context.radii;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: 4),
        Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: spacing.sm + 2),
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(radii.sm),
            border: Border.all(color: colors.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<PatentStatus?>(
              key: const Key('advanced_status_dropdown'),
              value: value,
              isExpanded: true,
              isDense: true,
              dropdownColor: colors.surface,
              style: textTheme.bodySmall?.copyWith(color: colors.textPrimary),
              icon: Icon(
                Icons.expand_more_rounded,
                size: 17,
                color: colors.textSecondary,
              ),
              items: <DropdownMenuItem<PatentStatus?>>[
                DropdownMenuItem<PatentStatus?>(
                  value: null,
                  child: Text(anyLabel),
                ),
                for (final status in PatentStatus.values)
                  DropdownMenuItem<PatentStatus?>(
                    value: status,
                    child: Text(statusLabelBuilder(status)),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

class _ChipGroupSection extends StatelessWidget {
  const _ChipGroupSection({
    required this.label,
    required this.children,
  });

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spacing = context.spacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: spacing.xs + 2,
          runSpacing: spacing.xs + 2,
          children: children,
        ),
      ],
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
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
              horizontal: spacing.sm + 2,
              vertical: 5,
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
