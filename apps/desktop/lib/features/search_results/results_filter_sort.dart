import 'package:flutter/foundation.dart';
import 'package:patent_search_core/patent_search_core.dart';

/// Sort fields supported by the search results list.
enum PatentSortField {
  relevance,
  filingDate,
  pubDate,
  country,
  status,
}

/// Immutable filter, sort, and pagination state for search results.
@immutable
class ResultsFilterState {
  const ResultsFilterState({
    this.sortField = PatentSortField.relevance,
    this.sortAscending = false,
    this.countries = const <String>{},
    this.statuses = const <PatentStatus>{},
    this.yearFrom,
    this.yearTo,
    this.ipcPrefix = '',
    this.visibleCount = 25,
    this.pageSize = 25,
  });

  final PatentSortField sortField;
  final bool sortAscending;
  final Set<String> countries;
  final Set<PatentStatus> statuses;
  final int? yearFrom;
  final int? yearTo;
  final String ipcPrefix;
  final int visibleCount;
  final int pageSize;

  /// Whether any filter criterion is currently narrowing results.
  bool get hasActiveFilters =>
      countries.isNotEmpty ||
      statuses.isNotEmpty ||
      yearFrom != null ||
      yearTo != null ||
      ipcPrefix.trim().isNotEmpty;

  ResultsFilterState copyWith({
    PatentSortField? sortField,
    bool? sortAscending,
    Set<String>? countries,
    Set<PatentStatus>? statuses,
    int? yearFrom,
    bool clearYearFrom = false,
    int? yearTo,
    bool clearYearTo = false,
    String? ipcPrefix,
    int? visibleCount,
    int? pageSize,
  }) {
    return ResultsFilterState(
      sortField: sortField ?? this.sortField,
      sortAscending: sortAscending ?? this.sortAscending,
      countries: countries ?? this.countries,
      statuses: statuses ?? this.statuses,
      yearFrom: clearYearFrom ? null : (yearFrom ?? this.yearFrom),
      yearTo: clearYearTo ? null : (yearTo ?? this.yearTo),
      ipcPrefix: ipcPrefix ?? this.ipcPrefix,
      visibleCount: visibleCount ?? this.visibleCount,
      pageSize: pageSize ?? this.pageSize,
    );
  }

  /// Clears all active filters while preserving current sort options and resetting
  /// visible pagination back to [pageSize].
  ResultsFilterState resetFilters() {
    return ResultsFilterState(
      sortField: sortField,
      sortAscending: sortAscending,
      visibleCount: pageSize,
      pageSize: pageSize,
    );
  }

  /// Returns a copy with [visibleCount] advanced by [pageSize], clamped to [totalFiltered].
  ResultsFilterState loadMore(int totalFiltered) {
    final next = (visibleCount + pageSize).clamp(0, totalFiltered);
    if (next <= visibleCount) return this;
    return copyWith(visibleCount: next);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ResultsFilterState &&
        other.sortField == sortField &&
        other.sortAscending == sortAscending &&
        setEquals(other.countries, countries) &&
        setEquals(other.statuses, statuses) &&
        other.yearFrom == yearFrom &&
        other.yearTo == yearTo &&
        other.ipcPrefix == ipcPrefix &&
        other.visibleCount == visibleCount &&
        other.pageSize == pageSize;
  }

  @override
  int get hashCode => Object.hash(
        sortField,
        sortAscending,
        Object.hashAllUnordered(countries),
        Object.hashAllUnordered(statuses),
        yearFrom,
        yearTo,
        ipcPrefix,
        visibleCount,
        pageSize,
      );
}

/// Facet counts and bounds extracted from an unfiltered search result list.
@immutable
class ResultFacets {
  const ResultFacets({
    this.countries = const <String>[],
    this.countryCounts = const <String, int>{},
    this.statuses = const <PatentStatus>[],
    this.statusCounts = const <PatentStatus, int>{},
    this.minYear,
    this.maxYear,
    this.ipcPrefixes = const <String>[],
  });

  final List<String> countries;
  final Map<String, int> countryCounts;
  final List<PatentStatus> statuses;
  final Map<PatentStatus, int> statusCounts;
  final int? minYear;
  final int? maxYear;
  final List<String> ipcPrefixes;
}

const Map<PatentStatus, int> _statusOrder = <PatentStatus, int>{
  PatentStatus.active: 0,
  PatentStatus.pending: 1,
  PatentStatus.expired: 2,
  PatentStatus.revoked: 3,
  PatentStatus.unknown: 4,
};

/// Filters and stably sorts [source] according to [state].
List<Patent> applyFilterAndSort(
  List<Patent> source,
  ResultsFilterState state,
) {
  if (source.isEmpty) {
    return const <Patent>[];
  }

  final normalizedCountries = state.countries
      .map((c) => c.trim().toUpperCase())
      .where((c) => c.isNotEmpty)
      .toSet();
  final normalizedIpc = _normalizeCode(state.ipcPrefix);
  final hasYearFilter = state.yearFrom != null || state.yearTo != null;

  final indexed = <({int index, Patent patent})>[];
  for (var i = 0; i < source.length; i++) {
    final patent = source[i];

    if (normalizedCountries.isNotEmpty) {
      final country = patent.country.trim().toUpperCase();
      if (!normalizedCountries.contains(country)) {
        continue;
      }
    }

    if (state.statuses.isNotEmpty && !state.statuses.contains(patent.status)) {
      continue;
    }

    if (hasYearFilter) {
      final date = _effectiveDate(patent);
      if (date == null) {
        continue;
      }
      final year = date.toUtc().year;
      if (state.yearFrom != null && year < state.yearFrom!) {
        continue;
      }
      if (state.yearTo != null && year > state.yearTo!) {
        continue;
      }
    }

    if (normalizedIpc.isNotEmpty) {
      final matchesIpc = patent.ipc.any(
            (code) => _normalizeCode(code).startsWith(normalizedIpc),
          ) ||
          patent.cpc.any(
            (code) => _normalizeCode(code).startsWith(normalizedIpc),
          );
      if (!matchesIpc) {
        continue;
      }
    }

    indexed.add((index: i, patent: patent));
  }

  indexed.sort((a, b) {
    final cmp = _comparePatents(
      a.patent,
      b.patent,
      state.sortField,
      state.sortAscending,
    );
    if (cmp != 0) return cmp;
    return a.index.compareTo(b.index);
  });

  return indexed.map((entry) => entry.patent).toList(growable: false);
}

/// Extracts distinct countries, statuses, year bounds, and common IPC prefixes
/// from [source] for populating filter controls.
ResultFacets extractResultFacets(List<Patent> source) {
  if (source.isEmpty) {
    return const ResultFacets();
  }

  final countryCounts = <String, int>{};
  final statusCounts = <PatentStatus, int>{};
  final ipcPrefixCounts = <String, int>{};
  int? minYear;
  int? maxYear;

  for (final patent in source) {
    final country = patent.country.trim().toUpperCase();
    if (country.isNotEmpty) {
      countryCounts[country] = (countryCounts[country] ?? 0) + 1;
    }

    statusCounts[patent.status] = (statusCounts[patent.status] ?? 0) + 1;

    final effectiveDate = _effectiveDate(patent);
    if (effectiveDate != null) {
      final year = effectiveDate.toUtc().year;
      if (minYear == null || year < minYear) minYear = year;
      if (maxYear == null || year > maxYear) maxYear = year;
    }

    final seenSubclasses = <String>{};
    for (final rawCode in <String>[...patent.ipc, ...patent.cpc]) {
      final normalized = _normalizeCode(rawCode);
      if (normalized.isEmpty) continue;
      final prefix =
          normalized.length >= 4 ? normalized.substring(0, 4) : normalized;
      if (seenSubclasses.add(prefix)) {
        ipcPrefixCounts[prefix] = (ipcPrefixCounts[prefix] ?? 0) + 1;
      }
    }
  }

  final sortedCountries = countryCounts.keys.toList(growable: false)
    ..sort((a, b) {
      final countCmp = countryCounts[b]!.compareTo(countryCounts[a]!);
      return countCmp != 0 ? countCmp : a.compareTo(b);
    });

  final sortedStatuses = statusCounts.keys.toList(growable: false)
    ..sort((a, b) => _statusOrder[a]!.compareTo(_statusOrder[b]!));

  final sortedIpcPrefixes = ipcPrefixCounts.keys.toList(growable: false)
    ..sort((a, b) {
      final countCmp = ipcPrefixCounts[b]!.compareTo(ipcPrefixCounts[a]!);
      return countCmp != 0 ? countCmp : a.compareTo(b);
    });

  return ResultFacets(
    countries: List<String>.unmodifiable(sortedCountries),
    countryCounts: Map<String, int>.unmodifiable(countryCounts),
    statuses: List<PatentStatus>.unmodifiable(sortedStatuses),
    statusCounts: Map<PatentStatus, int>.unmodifiable(statusCounts),
    minYear: minYear,
    maxYear: maxYear,
    ipcPrefixes: List<String>.unmodifiable(sortedIpcPrefixes),
  );
}

DateTime? _effectiveDate(Patent patent) =>
    patent.pubDate ?? patent.filingDate ?? patent.priorityDate;

String _normalizeCode(String raw) =>
    raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

int _comparePatents(
  Patent a,
  Patent b,
  PatentSortField field,
  bool ascending,
) {
  switch (field) {
    case PatentSortField.relevance:
      final aScore = a.score ?? -1.0;
      final bScore = b.score ?? -1.0;
      return ascending ? aScore.compareTo(bScore) : bScore.compareTo(aScore);
    case PatentSortField.filingDate:
      return _compareNullableDates(a.filingDate, b.filingDate, ascending);
    case PatentSortField.pubDate:
      return _compareNullableDates(a.pubDate, b.pubDate, ascending);
    case PatentSortField.country:
      final aCountry = a.country.trim().toUpperCase();
      final bCountry = b.country.trim().toUpperCase();
      return ascending
          ? aCountry.compareTo(bCountry)
          : bCountry.compareTo(aCountry);
    case PatentSortField.status:
      final aOrder = _statusOrder[a.status] ?? 99;
      final bOrder = _statusOrder[b.status] ?? 99;
      return ascending ? aOrder.compareTo(bOrder) : bOrder.compareTo(aOrder);
  }
}

int _compareNullableDates(DateTime? a, DateTime? b, bool ascending) {
  if (a == null && b == null) return 0;
  // Keep undated patents after dated ones regardless of sort direction.
  if (a == null) return 1;
  if (b == null) return -1;
  final aUtc = a.toUtc();
  final bUtc = b.toUtc();
  return ascending ? aUtc.compareTo(bUtc) : bUtc.compareTo(aUtc);
}
