import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'provider_html_utils.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Free European & international open-research repository provider backed by
/// CERN Zenodo (`https://zenodo.org/api/records`), requiring zero API keys.
class ZenodoPatentProvider implements PatentProvider {
  ZenodoPatentProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = defaultBaseUrl,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('ZenodoPatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 4,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 2,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'zenodo';
  static const String defaultBaseUrl = 'https://zenodo.org/api/records';
  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)';

  static final RegExp _numericIdRe = RegExp(r'^\d{3,}$');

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

    final uri = Uri.parse(baseUrl).replace(
      queryParameters: <String, String>{
        'q': trimmed,
        'size': '$pageSize',
        'page': '$page',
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
        'Zenodo search failed with HTTP ${response.statusCode}',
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
      _logger.warning('Zenodo search parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse Zenodo search response: $error',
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

    final trimmed = idOrNumber.trim();
    // Require explicit `zenodo:` prefix so bare numeric IDs from other
    // registries never trigger unrelated Zenodo record lookups.
    if (!trimmed.startsWith('$providerId:')) {
      return null;
    }
    final recordId = trimmed.substring(providerId.length + 1).trim();
    if (!_numericIdRe.hasMatch(recordId)) {
      return null;
    }

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$cleanBase/$recordId');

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
        'Zenodo details failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      final decoded =
          jsonDecode(utf8.decode(response.bodyBytes, allowMalformed: true));
      if (decoded is! Map<String, dynamic>) return null;
      return parseRecord(decoded);
    } catch (error, stackTrace) {
      _logger.warning('Zenodo details parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse Zenodo details response: $error',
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

  /// Parses a Zenodo `/api/records` JSON response into [SearchResult].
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
    final hitsContainer = decoded['hits'] as Map<String, dynamic>?;
    if (hitsContainer == null) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final rawHits = hitsContainer['hits'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];
    for (final raw in rawHits) {
      if (raw is Map<String, dynamic>) {
        final item = parseRecord(raw);
        if (item != null) items.add(item);
      }
    }

    final totalCount =
        (hitsContainer['total'] as num?)?.toInt() ?? items.length;
    final hasMore = (page * pageSize) < totalCount && items.isNotEmpty;

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses a single Zenodo record object into [Patent].
  static Patent? parseRecord(Map<String, dynamic> record) {
    final rawId = record['id']?.toString().trim();
    if (rawId == null || rawId.isEmpty) return null;

    final metadata =
        record['metadata'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final title = _nonEmptyString(metadata['title']) ?? rawId;
    final abstractText =
        stripHtmlTags(_nonEmptyString(metadata['description']));
    final doi = _nonEmptyString(record['doi']) ??
        _nonEmptyString(metadata['doi']);
    final number = doi ?? rawId;

    final inventors = <String>[];
    final inventorSeen = <String>{};
    final applicants = <String>[];
    final applicantSeen = <String>{};

    final rawCreators = metadata['creators'] as List<dynamic>?;
    if (rawCreators != null) {
      for (final rawCreator in rawCreators) {
        if (rawCreator is! Map<String, dynamic>) continue;
        final name = _nonEmptyString(rawCreator['name']);
        if (name != null && inventorSeen.add(name.toLowerCase())) {
          inventors.add(name);
        }
        final affiliation = _nonEmptyString(rawCreator['affiliation']);
        if (affiliation != null &&
            applicantSeen.add(affiliation.toLowerCase())) {
          applicants.add(affiliation);
        }
      }
    }

    final keywords = <String>[];
    final rawKeywords = metadata['keywords'] as List<dynamic>?;
    if (rawKeywords != null) {
      for (final k in rawKeywords) {
        final kw = _nonEmptyString(k);
        if (kw != null && !keywords.contains(kw)) {
          keywords.add(kw);
        }
      }
    }

    String? pdfUrl;
    final rawFiles = record['files'] as List<dynamic>?;
    if (rawFiles != null) {
      for (final f in rawFiles) {
        if (f is! Map<String, dynamic>) continue;
        final key = _nonEmptyString(f['key'])?.toLowerCase() ?? '';
        final links = f['links'] as Map<String, dynamic>?;
        final selfUrl = _nonEmptyString(links?['self']);
        if (selfUrl != null && (key.endsWith('.pdf') || f['type'] == 'pdf')) {
          pdfUrl = selfUrl;
          break;
        }
      }
    }

    final links = record['links'] as Map<String, dynamic>?;
    final sourceUrl = _nonEmptyString(links?['self_html']) ??
        _nonEmptyString(links?['html']) ??
        'https://zenodo.org/records/$rawId';

    final pubDate = _parseDate(_nonEmptyString(metadata['publication_date']));
    final language =
        _nonEmptyString(metadata['language'])?.toLowerCase() ?? 'en';
    final resourceType = metadata['resource_type'] as Map<String, dynamic>?;
    final kind = _nonEmptyString(resourceType?['type']);

    return Patent(
      id: '$providerId:$rawId',
      source: providerId,
      number: number,
      country: 'EP',
      kind: kind,
      title: title,
      abstract: abstractText,
      language: language,
      status: PatentStatus.active,
      statusRaw: kind ?? 'published',
      pubDate: pubDate,
      applicants: List<String>.unmodifiable(applicants),
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(keywords),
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

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }
}
