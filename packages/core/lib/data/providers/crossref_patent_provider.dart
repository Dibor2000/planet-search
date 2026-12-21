import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'provider_html_utils.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Free international scientific & prior-art publication provider backed by
/// CrossRef (`https://api.crossref.org/works`), requiring zero API keys.
class CrossRefPatentProvider implements PatentProvider {
  CrossRefPatentProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = defaultBaseUrl,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('CrossRefPatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 5,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 3,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'crossref';
  static const String defaultBaseUrl = 'https://api.crossref.org/works';
  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)';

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
    final pageSize = query.pageSize.clamp(1, 100);
    if (trimmed.isEmpty) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final filters = <String>[];
    if (query.dateFrom != null) {
      filters.add('from-pub-date:${_formatIsoDate(query.dateFrom!)}');
    }
    if (query.dateTo != null) {
      filters.add('until-pub-date:${_formatIsoDate(query.dateTo!)}');
    }

    final queryParams = <String, String>{
      'query': trimmed,
      'rows': '$pageSize',
      'offset': '${(page - 1) * pageSize}',
      if (filters.isNotEmpty) 'filter': filters.join(','),
    };
    final uri = Uri.parse(baseUrl).replace(queryParameters: queryParams);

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
        'CrossRef search failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      return parseSearchResponse(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        page: page,
        pageSize: pageSize,
      );
    } catch (error, stackTrace) {
      _logger.warning('CrossRef patent search parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse CrossRef search response: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<Patent?> getDetails(
    String idOrDoi, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    var doi = idOrDoi.trim();
    if (doi.startsWith('$providerId:')) {
      doi = doi.substring(providerId.length + 1).trim();
    }
    if (doi.startsWith('https://doi.org/')) {
      doi = doi.substring('https://doi.org/'.length).trim();
    } else if (doi.startsWith('http://doi.org/')) {
      doi = doi.substring('http://doi.org/'.length).trim();
    }
    if (!doi.startsWith('10.')) {
      return null;
    }

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$cleanBase/${Uri.encodeComponent(doi)}');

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
        'CrossRef details failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      final decoded =
          jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
      if (decoded is! Map<String, dynamic>) return null;
      final message = decoded['message'];
      if (message is! Map<String, dynamic>) return null;
      return parseWorkItem(message);
    } catch (error, stackTrace) {
      _logger.warning('CrossRef details parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse CrossRef details response: $error',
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

  /// Parses a CrossRef `/works` JSON body into [SearchResult].
  static SearchResult parseSearchResponse(
    String body, {
    int page = 1,
    int pageSize = 25,
  }) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }
    final message = decoded['message'] as Map<String, dynamic>?;
    if (message == null) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final rawItems = message['items'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];
    for (final raw in rawItems) {
      if (raw is Map<String, dynamic>) {
        final item = parseWorkItem(raw);
        if (item != null) items.add(item);
      }
    }

    final totalCount =
        (message['total-results'] as num?)?.toInt() ?? items.length;
    final hasMore = (page * pageSize) < totalCount && items.isNotEmpty;

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses a single CrossRef work object into [Patent].
  static Patent? parseWorkItem(Map<String, dynamic> item) {
    final doi = _nonEmptyString(item['DOI']);
    final titles = item['title'] as List<dynamic>?;
    final rawTitle = _firstNonEmpty(titles);
    final title = stripHtmlTags(rawTitle) ?? doi;
    if (title == null || title.isEmpty) {
      return null;
    }

    final number = doi ?? title;
    final abstractText = stripHtmlTags(_nonEmptyString(item['abstract']));

    final inventors = <String>[];
    final inventorSeen = <String>{};
    final rawAuthors = item['author'] as List<dynamic>?;
    if (rawAuthors != null) {
      for (final rawAuthor in rawAuthors) {
        if (rawAuthor is! Map<String, dynamic>) continue;
        final given = _nonEmptyString(rawAuthor['given']);
        final family = _nonEmptyString(rawAuthor['family']);
        final fullName = (given != null && family != null)
            ? '$given $family'
            : (family ?? _nonEmptyString(rawAuthor['name']));
        if (fullName != null && inventorSeen.add(fullName.toLowerCase())) {
          inventors.add(fullName);
        }
      }
    }

    final applicants = <String>[];
    final applicantSeen = <String>{};
    final publisher = _nonEmptyString(item['publisher']);
    if (publisher != null && applicantSeen.add(publisher.toLowerCase())) {
      applicants.add(publisher);
    }
    final rawInstitutions = item['institution'] as List<dynamic>?;
    if (rawInstitutions != null) {
      for (final inst in rawInstitutions) {
        if (inst is! Map<String, dynamic>) continue;
        final name = _nonEmptyString(inst['name']);
        if (name != null && applicantSeen.add(name.toLowerCase())) {
          applicants.add(name);
        }
      }
    }

    final pubDate = _parseDateParts(item['issued']) ??
        _parseDateParts(item['published-print']) ??
        _parseDateParts(item['published-online']) ??
        _parseDateParts(item['published']) ??
        _parseDateParts(item['created']);

    final subjects = <String>[];
    final rawSubjects = item['subject'] as List<dynamic>?;
    if (rawSubjects != null) {
      for (final s in rawSubjects) {
        final name = _nonEmptyString(s);
        if (name != null && !subjects.contains(name)) {
          subjects.add(name);
        }
      }
    }

    String? pdfUrl;
    final rawLinks = item['link'] as List<dynamic>?;
    if (rawLinks != null) {
      for (final link in rawLinks) {
        if (link is! Map<String, dynamic>) continue;
        final contentType =
            _nonEmptyString(link['content-type'])?.toLowerCase() ?? '';
        final url = _nonEmptyString(link['URL']);
        if (url != null && contentType.contains('pdf')) {
          pdfUrl = url;
          break;
        }
      }
    }

    final sourceUrl = _nonEmptyString(item['URL']) ??
        (doi != null ? 'https://doi.org/$doi' : null);
    final language =
        _nonEmptyString(item['language'])?.toLowerCase() ?? 'en';
    final kind = _nonEmptyString(item['type']);

    return Patent(
      id: '$providerId:$number',
      source: providerId,
      number: number,
      country: 'WO',
      kind: kind,
      title: title,
      abstract: abstractText,
      language: language,
      status: PatentStatus.active,
      statusRaw: kind ?? 'published',
      pubDate: pubDate,
      applicants: List<String>.unmodifiable(applicants),
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(subjects),
      pdfUrl: pdfUrl,
      sourceUrl: sourceUrl,
    );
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

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _firstNonEmpty(List<dynamic>? list) {
    if (list == null) return null;
    for (final entry in list) {
      final str = _nonEmptyString(entry);
      if (str != null) return str;
    }
    return null;
  }

  static DateTime? _parseDateParts(Object? rawField) {
    if (rawField is! Map<String, dynamic>) return null;
    final parts = rawField['date-parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return null;
    final first = parts.first;
    if (first is! List<dynamic> || first.isEmpty) return null;
    final year = (first[0] as num?)?.toInt();
    if (year == null || year < 1800) return null;
    final month = first.length > 1 ? ((first[1] as num?)?.toInt() ?? 1) : 1;
    final day = first.length > 2 ? ((first[2] as num?)?.toInt() ?? 1) : 1;
    return DateTime.utc(year, month.clamp(1, 12), day.clamp(1, 28));
  }

  static String _formatIsoDate(DateTime date) {
    final utc = date.toUtc();
    return '${utc.year.toString().padLeft(4, '0')}-'
        '${utc.month.toString().padLeft(2, '0')}-'
        '${utc.day.toString().padLeft(2, '0')}';
  }
}
