import 'dart:convert';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/interfaces/storage_repositories.dart';
import '../../domain/models/patent.dart';
import 'provider_exceptions.dart';

/// Decorator over [PatentProvider] that caches patent details (and optionally searches)
/// in [PatentCacheRepository] with a configurable TTL.
class CachedPatentProvider implements PatentProvider {
  CachedPatentProvider(
    this.inner,
    this.cache, {
    this.ttl = const Duration(hours: 24),
    this.cacheSearchResults = false,
    DateTime Function()? now,
  }) : _now = now ?? (() => DateTime.now().toUtc());

  final PatentProvider inner;
  final PatentCacheRepository cache;
  final Duration ttl;
  final bool cacheSearchResults;
  final DateTime Function() _now;

  @override
  String get id => inner.id;

  @override
  ProviderCapabilities get capabilities => inner.capabilities;

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    if (!cacheSearchResults) {
      return inner.search(query, cancelToken: cancelToken);
    }

    final key = _searchCacheKey(query);
    final cached = await cache.getByKey(key);
    _checkCancelled(cancelToken);

    if (cached != null && !cached.isExpiredAt(_now().toUtc())) {
      try {
        final decoded = jsonDecode(cached.patentJson) as Map<String, dynamic>;
        final rawItems = decoded['items'] as List<dynamic>? ?? const <dynamic>[];
        final items = rawItems
            .map((e) => Patent.fromJson(e as Map<String, dynamic>))
            .toList(growable: false);
        return SearchResult(
          items: items,
          totalCount: (decoded['totalCount'] as num?)?.toInt() ?? items.length,
          page: (decoded['page'] as num?)?.toInt() ?? query.page,
          pageSize: (decoded['pageSize'] as num?)?.toInt() ?? query.pageSize,
          hasMore: decoded['hasMore'] as bool? ?? false,
        );
      } catch (_) {
        // Fall through to refresh corrupt cache entry.
      }
    }

    final result = await inner.search(query, cancelToken: cancelToken);
    final payload = <String, dynamic>{
      'items': result.items.map((e) => e.toJson()).toList(growable: false),
      'totalCount': result.totalCount,
      'page': result.page,
      'pageSize': result.pageSize,
      'hasMore': result.hasMore,
    };
    await cache.put(
      patentKey: key,
      patentJson: jsonEncode(payload),
      expiresAt: _now().toUtc().add(ttl),
    );
    return result;
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final key = _detailsCacheKey(publicationNumber);
    final cached = await cache.getByKey(key);
    _checkCancelled(cancelToken);

    if (cached != null && !cached.isExpiredAt(_now().toUtc())) {
      try {
        final decoded = jsonDecode(cached.patentJson) as Map<String, dynamic>;
        return Patent.fromJson(decoded);
      } catch (_) {
        // Fall through to refresh corrupt cache entry.
      }
    }

    final patent = await inner.getDetails(
      publicationNumber,
      cancelToken: cancelToken,
    );
    if (patent != null) {
      await cache.put(
        patentKey: key,
        patentJson: jsonEncode(patent.toJson()),
        expiresAt: _now().toUtc().add(ttl),
      );
    }
    return patent;
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) {
    _checkCancelled(cancelToken);
    return inner.getImages(publicationNumber, cancelToken: cancelToken);
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) {
    _checkCancelled(cancelToken);
    return inner.getPdfUrl(publicationNumber, cancelToken: cancelToken);
  }

  String _detailsCacheKey(String publicationNumber) {
    final normalized = publicationNumber
        .trim()
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-_/]+'), '');
    return 'patent:${inner.id}:$normalized';
  }

  String _searchCacheKey(SearchQuery query) {
    final payload = <String, Object?>{
      'provider': inner.id,
      'q': query.query.trim(),
      'countries': query.countries,
      'ipc': query.ipcCodes,
      'from': query.dateFrom?.toUtc().toIso8601String(),
      'to': query.dateTo?.toUtc().toIso8601String(),
      'page': query.page,
      'pageSize': query.pageSize,
      'filters': query.filters,
    };
    return 'search:${inner.id}:${jsonEncode(payload)}';
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw ProviderCancelledException.forProvider(providerId: inner.id);
    }
  }
}
