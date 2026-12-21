import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Free international scientific & technical preprint provider backed by the
/// arXiv Atom API (`https://export.arxiv.org/api/query`), requiring zero API keys.
class ArxivPatentProvider implements PatentProvider {
  ArxivPatentProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = defaultBaseUrl,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('ArxivPatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 2,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 2,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'arxiv';
  static const String defaultBaseUrl = 'https://export.arxiv.org/api/query';
  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)';

  static final RegExp _modernIdRe = RegExp(r'^\d{4}\.\d{4,5}(?:v\d+)?$');
  static final RegExp _legacyIdRe =
      RegExp(r'^[a-z-]+(?:\.[A-Z]{2})?/\d{7}(?:v\d+)?$');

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
        supportsDetails: true,
        supportsImages: false,
        supportsPdf: true,
        supportsLegalStatus: false,
        supportsFamily: false,
        supportedCountries: <String>[],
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

    final searchExpr = 'all:$trimmed';
    final uri = Uri.parse(baseUrl).replace(
      queryParameters: <String, String>{
        'search_query': searchExpr,
        'start': '${(page - 1) * pageSize}',
        'max_results': '$pageSize',
      },
    );

    final response = await _http.get(
      uri,
      headers: _requestHeaders,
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
        'arXiv search failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      return parseAtomFeed(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        page: page,
        pageSize: pageSize,
      );
    } catch (error, stackTrace) {
      _logger.warning('arXiv Atom parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse arXiv XML response: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<Patent?> getDetails(
    String idOrNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final arxivId = _normalizeArxivId(idOrNumber);
    if (arxivId == null) {
      return null;
    }

    final uri = Uri.parse(baseUrl).replace(
      queryParameters: <String, String>{'id_list': arxivId},
    );
    final response = await _http.get(
      uri,
      headers: _requestHeaders,
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'arXiv details failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      final result = parseAtomFeed(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        page: 1,
        pageSize: 1,
      );
      return result.items.firstOrNull;
    } catch (error, stackTrace) {
      _logger.warning('arXiv details parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse arXiv details XML: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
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
    final details = await getDetails(
      publicationNumber,
      cancelToken: cancelToken,
    );
    return details?.pdfUrl;
  }

  /// Parses an arXiv Atom XML response into a [SearchResult].
  static SearchResult parseAtomFeed(
    String xmlBody, {
    int page = 1,
    int pageSize = 25,
  }) {
    final doc = XmlDocument.parse(xmlBody);
    final root = doc.rootElement;

    final totalEl = root.findElements('totalResults', namespace: '*').firstOrNull;
    final parsedTotal =
        totalEl != null ? int.tryParse(totalEl.innerText.trim()) : null;

    final items = <Patent>[];
    for (final entry in root.findElements('entry', namespace: '*')) {
      final patent = parseEntryElement(entry);
      if (patent != null) {
        items.add(patent);
      }
    }

    final totalCount = parsedTotal ?? items.length;
    final hasMore = (page * pageSize) < totalCount && items.isNotEmpty;

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses a single `<entry>` element into [Patent].
  static Patent? parseEntryElement(XmlElement entry) {
    final rawId =
        entry.findElements('id', namespace: '*').firstOrNull?.innerText.trim();
    if (rawId == null || rawId.isEmpty) return null;

    final arxivId = _extractIdFromUrl(rawId);
    if (arxivId.isEmpty) return null;

    final rawTitle = entry
        .findElements('title', namespace: '*')
        .firstOrNull
        ?.innerText
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final title =
        (rawTitle == null || rawTitle.isEmpty) ? arxivId : rawTitle;
    if (title == 'Error') return null;

    final rawSummary = entry
        .findElements('summary', namespace: '*')
        .firstOrNull
        ?.innerText
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final inventors = <String>[];
    for (final author in entry.findElements('author', namespace: '*')) {
      final name = author
          .findElements('name', namespace: '*')
          .firstOrNull
          ?.innerText
          .trim();
      if (name != null && name.isNotEmpty && !inventors.contains(name)) {
        inventors.add(name);
      }
    }

    final categories = <String>[];
    for (final cat in entry.findElements('category', namespace: '*')) {
      final term = cat.getAttribute('term')?.trim();
      if (term != null && term.isNotEmpty && !categories.contains(term)) {
        categories.add(term);
      }
    }

    String? pdfUrl;
    String? altUrl;
    for (final link in entry.findElements('link', namespace: '*')) {
      final titleAttr = link.getAttribute('title')?.toLowerCase();
      final relAttr = link.getAttribute('rel')?.toLowerCase();
      final href = link.getAttribute('href')?.trim();
      if (href == null || href.isEmpty) continue;
      if (titleAttr == 'pdf' || href.contains('/pdf/')) {
        pdfUrl = href;
      } else if (relAttr == 'alternate') {
        altUrl = href;
      }
    }
    pdfUrl ??= 'https://arxiv.org/pdf/$arxivId.pdf';
    altUrl ??= 'https://arxiv.org/abs/$arxivId';

    final publishedRaw = entry
        .findElements('published', namespace: '*')
        .firstOrNull
        ?.innerText
        .trim();
    final pubDate =
        publishedRaw != null ? DateTime.tryParse(publishedRaw)?.toUtc() : null;

    return Patent(
      id: '$providerId:$arxivId',
      source: providerId,
      number: arxivId,
      country: 'WO',
      kind: 'PREPRINT',
      title: title,
      abstract: rawSummary,
      language: 'en',
      status: PatentStatus.active,
      statusRaw: 'preprint',
      pubDate: pubDate,
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(categories),
      pdfUrl: pdfUrl,
      sourceUrl: altUrl,
    );
  }

  Map<String, String> get _requestHeaders => <String, String>{
        'Accept': 'application/atom+xml,application/xml,text/xml',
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

  static String? _normalizeArxivId(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('$providerId:')) {
      trimmed = trimmed.substring(providerId.length + 1).trim();
    }
    if (trimmed.contains('arxiv.org/')) {
      trimmed = _extractIdFromUrl(trimmed);
    }
    if (_modernIdRe.hasMatch(trimmed) || _legacyIdRe.hasMatch(trimmed)) {
      return trimmed;
    }
    return null;
  }

  static String _extractIdFromUrl(String raw) {
    const absMarker = '/abs/';
    final absIdx = raw.indexOf(absMarker);
    if (absIdx >= 0) {
      return raw.substring(absIdx + absMarker.length).trim();
    }
    const pdfMarker = '/pdf/';
    final pdfIdx = raw.indexOf(pdfMarker);
    if (pdfIdx >= 0) {
      return raw
          .substring(pdfIdx + pdfMarker.length)
          .replaceAll(RegExp(r'\.pdf$'), '')
          .trim();
    }
    return raw.trim();
  }
}
