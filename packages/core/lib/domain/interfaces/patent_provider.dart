import 'package:meta/meta.dart';

import '../models/patent.dart';

/// Cooperative cancellation token for async provider, download, and translation operations.
class CancellationToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _isCancelled;

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    final snapshot = List<void Function()>.from(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      listener();
    }
  }

  /// Registers a callback invoked immediately if already cancelled, or when
  /// [cancel] is called.
  void addListener(void Function() listener) {
    if (_isCancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// Capabilities declared by a [PatentProvider] implementation.
@immutable
class ProviderCapabilities {
  const ProviderCapabilities({
    this.supportsSearch = true,
    this.supportsDetails = true,
    this.supportsImages = false,
    this.supportsPdf = false,
    this.supportsLegalStatus = false,
    this.supportsFamily = false,
    this.supportedCountries = const <String>[],
  });

  final bool supportsSearch;
  final bool supportsDetails;
  final bool supportsImages;
  final bool supportsPdf;
  final bool supportsLegalStatus;
  final bool supportsFamily;
  final List<String> supportedCountries;
}

/// Normalized search query passed to patent providers.
@immutable
class SearchQuery {
  const SearchQuery({
    required this.query,
    this.countries = const <String>[],
    this.ipcCodes = const <String>[],
    this.dateFrom,
    this.dateTo,
    this.page = 1,
    this.pageSize = 25,
    this.filters = const <String, Object?>{},
  });

  final String query;
  final List<String> countries;
  final List<String> ipcCodes;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final int page;
  final int pageSize;
  final Map<String, Object?> filters;
}

/// Paginated search response returned by a [PatentProvider].
@immutable
class SearchResult {
  const SearchResult({
    required this.items,
    required this.totalCount,
    this.page = 1,
    this.pageSize = 25,
    this.hasMore = false,
  });

  final List<Patent> items;
  final int totalCount;
  final int page;
  final int pageSize;
  final bool hasMore;
}

/// Unified contract for external or local patent data sources.
abstract interface class PatentProvider {
  String get id;

  ProviderCapabilities get capabilities;

  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  });

  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  });

  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  });

  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  });
}
