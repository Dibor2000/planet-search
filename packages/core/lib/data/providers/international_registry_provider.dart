import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'provider_html_utils.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Declarative specification for an HTTP JSON international registry adapter
/// wrapped by [InternationalRegistryProvider].
@immutable
class InternationalRegistrySpec {
  const InternationalRegistrySpec({
    required this.id,
    required this.defaultCountry,
    required this.supportedCountries,
    required this.baseUrl,
    required this.buildSearchUri,
    required this.parseSearchResponse,
    this.supportsPdf = false,
    this.headers = const <String, String>{},
    this.rateLimitMaxRequests = 4,
    this.rateLimitWindow = const Duration(seconds: 1),
  });

  final String id;
  final String defaultCountry;
  final List<String> supportedCountries;
  final String baseUrl;
  final bool supportsPdf;
  final Map<String, String> headers;
  final int rateLimitMaxRequests;
  final Duration rateLimitWindow;
  final Uri Function(SearchQuery query, {required String baseUrl})
      buildSearchUri;
  final SearchResult Function(
    String body, {
    required int page,
    required int pageSize,
  }) parseSearchResponse;
}

/// Generic, zero-API-key [PatentProvider] executing search queries against
/// open national and international patent/research registries via
/// [InternationalRegistrySpec].
class InternationalRegistryProvider implements PatentProvider {
  InternationalRegistryProvider(
    this.spec, {
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('Registry(${spec.id})'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: spec.rateLimitMaxRequests,
                    perDuration: spec.rateLimitWindow,
                    maxConcurrent: 2,
                    providerId: spec.id,
                  ),
              providerId: spec.id,
              maxRetries: 0,
              timeout: const Duration(seconds: 10),
            ),
        _ownsHttp = httpClient == null;

  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)';

  final InternationalRegistrySpec spec;
  final String userAgent;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get id => spec.id;

  @override
  ProviderCapabilities get capabilities => ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: false,
        supportsImages: false,
        supportsPdf: spec.supportsPdf,
        supportsLegalStatus: false,
        supportsFamily: false,
        supportedCountries: spec.supportedCountries,
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 50);
    if (query.query.trim().isEmpty) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final effectiveQuery = SearchQuery(
      query: query.query,
      countries: query.countries,
      ipcCodes: query.ipcCodes,
      dateFrom: query.dateFrom,
      dateTo: query.dateTo,
      page: page,
      pageSize: pageSize,
    );
    final uri = spec.buildSearchUri(
      effectiveQuery,
      baseUrl: spec.baseUrl,
    );

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'User-Agent': userAgent,
        ...spec.headers,
      },
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (response.statusCode == 404) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        '${spec.id} search failed with HTTP ${response.statusCode}',
        providerId: id,
        statusCode: response.statusCode,
      );
    }

    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    try {
      return spec.parseSearchResponse(body, page: page, pageSize: pageSize);
    } catch (error, stackTrace) {
      if (error is ProviderException) rethrow;
      _logger.warning('${spec.id} response parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse ${spec.id} response: $error',
        providerId: id,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return null;
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return const <PatentImage>[];
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return null;
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw ProviderCancelledException.forProvider(providerId: id);
    }
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }
}

/// Free US NIH PubMed biomedical & patent-adjacent literature provider backed by
/// NCBI E-utilities (`esearch.fcgi` + `esummary.fcgi`), requiring zero API key.
class PubMedPatentProvider implements PatentProvider {
  PubMedPatentProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = defaultBaseUrl,
    this.userAgent = InternationalRegistryProvider.defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('PubMedPatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 3,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 2,
                    providerId: providerId,
                  ),
              providerId: providerId,
              maxRetries: 0,
              timeout: const Duration(seconds: 10),
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'pubmed_us';
  static const String defaultBaseUrl =
      'https://eutils.ncbi.nlm.nih.gov/entrez/eutils';

  final String baseUrl;
  final String userAgent;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get id => providerId;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: false,
        supportsImages: false,
        supportsPdf: false,
        supportsLegalStatus: false,
        supportsFamily: false,
        supportedCountries: <String>['US'],
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final trimmed = query.query.trim();
    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 50);
    if (trimmed.isEmpty) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final searchUri = Uri.parse('$cleanBase/esearch.fcgi').replace(
      queryParameters: <String, String>{
        'db': 'pubmed',
        'term': trimmed,
        'retmode': 'json',
        'retmax': '$pageSize',
        'retstart': '${(page - 1) * pageSize}',
      },
    );

    final searchResp = await _http.get(
      searchUri,
      headers: _requestHeaders,
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (searchResp.statusCode < 200 || searchResp.statusCode >= 300) {
      throw ProviderException(
        'PubMed esearch failed with HTTP ${searchResp.statusCode}',
        providerId: providerId,
        statusCode: searchResp.statusCode,
      );
    }

    try {
      final decodedSearch = jsonDecode(
        utf8.decode(searchResp.bodyBytes, allowMalformed: true),
      );
      if (decodedSearch is! Map<String, dynamic>) {
        return SearchResult(
          items: const <Patent>[],
          totalCount: 0,
          page: page,
          pageSize: pageSize,
          hasMore: false,
        );
      }

      final esearch =
          decodedSearch['esearchresult'] as Map<String, dynamic>? ??
              const <String, dynamic>{};
      final totalCount =
          int.tryParse(esearch['count']?.toString() ?? '') ?? 0;
      final idList = (esearch['idlist'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);

      if (idList.isEmpty) {
        return SearchResult(
          items: const <Patent>[],
          totalCount: totalCount,
          page: page,
          pageSize: pageSize,
          hasMore: false,
        );
      }

      final summaryUri = Uri.parse('$cleanBase/esummary.fcgi').replace(
        queryParameters: <String, String>{
          'db': 'pubmed',
          'id': idList.join(','),
          'retmode': 'json',
        },
      );
      final summaryResp = await _http.get(
        summaryUri,
        headers: _requestHeaders,
        cancelToken: cancelToken,
      );
      _checkCancelled(cancelToken);

      if (summaryResp.statusCode < 200 || summaryResp.statusCode >= 300) {
        throw ProviderException(
          'PubMed esummary failed with HTTP ${summaryResp.statusCode}',
          providerId: providerId,
          statusCode: summaryResp.statusCode,
        );
      }

      final decodedSummary = jsonDecode(
        utf8.decode(summaryResp.bodyBytes, allowMalformed: true),
      );
      final items = parseSummaryResponse(
        decodedSummary,
        orderedIds: idList,
      );
      final hasMore = (page * pageSize) < totalCount && items.isNotEmpty;

      return SearchResult(
        items: items,
        totalCount: totalCount,
        page: page,
        pageSize: pageSize,
        hasMore: hasMore,
      );
    } catch (error, stackTrace) {
      if (error is ProviderException) rethrow;
      _logger.warning('PubMed parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse PubMed response: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Parses an NCBI `esummary.fcgi` JSON object into [Patent] items.
  static List<Patent> parseSummaryResponse(
    Object? decodedSummary, {
    List<String>? orderedIds,
  }) {
    if (decodedSummary is! Map<String, dynamic>) {
      return const <Patent>[];
    }
    final result =
        decodedSummary['result'] as Map<String, dynamic>? ??
            const <String, dynamic>{};
    final uids = orderedIds ??
        (result['uids'] as List<dynamic>? ?? const <dynamic>[])
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false);

    final items = <Patent>[];
    for (final uid in uids) {
      final rawItem = result[uid];
      if (rawItem is! Map<String, dynamic>) continue;
      final title = stripHtmlTags(rawItem['title']?.toString()) ?? 'PMID$uid';
      final journal = rawItem['source']?.toString().trim();

      final authors = <String>[];
      final rawAuthors = rawItem['authors'] as List<dynamic>?;
      if (rawAuthors != null) {
        for (final rawAuthor in rawAuthors) {
          if (rawAuthor is! Map<String, dynamic>) continue;
          final name = rawAuthor['name']?.toString().trim();
          if (name != null && name.isNotEmpty && !authors.contains(name)) {
            authors.add(name);
          }
        }
      }

      String? doi;
      final articleIds = rawItem['articleids'] as List<dynamic>?;
      if (articleIds != null) {
        for (final entry in articleIds) {
          if (entry is! Map<String, dynamic>) continue;
          if (entry['idtype']?.toString().toLowerCase() == 'doi') {
            final value = entry['value']?.toString().trim();
            if (value != null && value.isNotEmpty) {
              doi = value;
              break;
            }
          }
        }
      }

      final pubDate = _parsePubMedDate(
        rawItem['pubdate']?.toString() ?? rawItem['epubdate']?.toString(),
      );

      items.add(
        Patent(
          id: '$providerId:$uid',
          source: providerId,
          number: 'PMID$uid',
          country: 'US',
          kind: 'PUBMED',
          title: title,
          abstract: doi != null ? 'DOI: $doi' : null,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: journal != null && journal.isNotEmpty
              ? List<String>.unmodifiable(<String>[journal])
              : const <String>[],
          inventors: List<String>.unmodifiable(authors),
          sourceUrl: 'https://pubmed.ncbi.nlm.nih.gov/$uid/',
        ),
      );
    }
    return List<Patent>.unmodifiable(items);
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return null;
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return const <PatentImage>[];
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return null;
  }

  Map<String, String> get _requestHeaders => <String, String>{
        'Accept': 'application/json',
        'User-Agent': userAgent,
      };

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException.forProvider(providerId: providerId);
    }
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  static DateTime? _parsePubMedDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final yearMatch = RegExp(r'\b(19|20)\d{2}\b').firstMatch(raw);
    if (yearMatch == null) return null;
    final year = int.tryParse(yearMatch.group(0)!);
    return year == null ? null : DateTime.utc(year);
  }
}
