import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Free online scientific & patent-adjacent literature provider backed by the
/// OpenAlex REST API (`https://api.openalex.org/works`), requiring zero API key.
class OpenAlexOnlineProvider implements PatentProvider {
  OpenAlexOnlineProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = 'https://api.openalex.org/works',
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('OpenAlexOnlineProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 8,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 4,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'openalex';
  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)';

  static final RegExp _cyrillicPattern = RegExp(r'[\u0400-\u04FF]');
  static final RegExp _latinPattern = RegExp(r'[A-Za-z]');
  static final RegExp _booleanOpPattern = RegExp(r'\b(?:AND|OR|NOT)\b');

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

    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 200);
    final searchParam = _formatSearchText(query.query);
    final filterParts = _buildFilterParts(query);

    if (searchParam.isEmpty && filterParts.isEmpty) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final queryParams = <String, String>{
      if (searchParam.isNotEmpty) 'search': searchParam,
      if (filterParts.isNotEmpty) 'filter': filterParts.join(','),
      'per-page': '$pageSize',
      'page': '$page',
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
        'OpenAlex search failed with HTTP ${response.statusCode}',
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
      _logger.warning('OpenAlex search parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse OpenAlex search response: $error',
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

    final normalizedId = _normalizeWorkId(idOrNumber);
    if (normalizedId.isEmpty) {
      return null;
    }

    final uri = normalizedId.startsWith('http://') ||
            normalizedId.startsWith('https://')
        ? Uri.parse('$baseUrl/$normalizedId')
        : Uri.parse('$baseUrl/${Uri.encodeComponent(normalizedId)}');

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
        'OpenAlex details failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return parseWorkItem(decoded);
    } catch (error, stackTrace) {
      _logger.warning('OpenAlex details parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse OpenAlex work response: $error',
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
    final details = await getDetails(publicationNumber, cancelToken: cancelToken);
    return details?.pdfUrl;
  }

  /// Parses an OpenAlex `/works` search JSON response into a [SearchResult].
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

    final meta = decoded['meta'] as Map<String, dynamic>?;
    final rawResults = decoded['results'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];
    for (final raw in rawResults) {
      if (raw is Map<String, dynamic>) {
        final work = parseWorkItem(raw);
        if (work != null) {
          items.add(work);
        }
      }
    }

    final totalCount = (meta?['count'] as num?)?.toInt() ?? items.length;
    final hasMore = (page * pageSize) < totalCount;

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses a single OpenAlex work JSON map into a normalized [Patent].
  static Patent? parseWorkItem(Map<String, dynamic> item) {
    final rawId = _nonEmptyString(item['id']);
    final rawDoi = _nonEmptyString(item['doi']);
    final shortId = _extractShortId(rawId) ?? _extractShortId(rawDoi);
    if (shortId == null || shortId.isEmpty) {
      return null;
    }

    final title = _nonEmptyString(item['title']) ??
        _nonEmptyString(item['display_name']) ??
        shortId;

    final abstractText = reconstructAbstract(item['abstract_inverted_index']) ??
        _nonEmptyString(item['abstract']);

    final inventors = <String>[];
    final inventorSeen = <String>{};
    final applicants = <String>[];
    final applicantSeen = <String>{};
    String? countryCode;

    final rawAuthorships = item['authorships'] as List<dynamic>?;
    if (rawAuthorships != null) {
      for (final rawAuthorship in rawAuthorships) {
        if (rawAuthorship is! Map<String, dynamic>) continue;

        final author = rawAuthorship['author'] as Map<String, dynamic>?;
        final authorName = _nonEmptyString(author?['display_name']) ??
            _nonEmptyString(rawAuthorship['raw_author_name']);
        if (authorName != null && inventorSeen.add(authorName.toLowerCase())) {
          inventors.add(authorName);
        }

        final institutions = rawAuthorship['institutions'] as List<dynamic>?;
        if (institutions != null) {
          for (final rawInst in institutions) {
            if (rawInst is! Map<String, dynamic>) continue;
            final instName = _nonEmptyString(rawInst['display_name']);
            if (instName != null &&
                applicantSeen.add(instName.toLowerCase())) {
              applicants.add(instName);
            }
            countryCode ??= _nonEmptyString(rawInst['country_code']);
          }
        }

        if (countryCode == null) {
          final countries = rawAuthorship['countries'] as List<dynamic>?;
          if (countries != null) {
            for (final rawCountry in countries) {
              final code = _nonEmptyString(rawCountry);
              if (code != null) {
                countryCode = code;
                break;
              }
            }
          }
        }
      }
    }

    final pubDate = _parsePublicationDate(
      item['publication_date'],
      item['publication_year'],
    );

    final primaryLocation = item['primary_location'] as Map<String, dynamic>?;
    final openAccess = item['open_access'] as Map<String, dynamic>?;
    final bestOaLocation = item['best_oa_location'] as Map<String, dynamic>?;
    final pdfUrl = _nonEmptyString(primaryLocation?['pdf_url']) ??
        _nonEmptyString(openAccess?['oa_url']) ??
        _nonEmptyString(bestOaLocation?['pdf_url']);

    final sourceUrl = _normalizeDoiUrl(rawDoi) ?? rawId;

    final concepts = <String>[];
    final conceptSeen = <String>{};
    final rawConcepts = item['concepts'] as List<dynamic>?;
    if (rawConcepts != null) {
      for (final rawConcept in rawConcepts) {
        if (rawConcept is! Map<String, dynamic>) continue;
        final name = _nonEmptyString(rawConcept['display_name']);
        if (name != null && conceptSeen.add(name.toLowerCase())) {
          concepts.add(name);
        }
      }
    }
    if (concepts.isEmpty) {
      final rawTopics = item['topics'] as List<dynamic>?;
      if (rawTopics != null) {
        for (final rawTopic in rawTopics) {
          if (rawTopic is! Map<String, dynamic>) continue;
          final name = _nonEmptyString(rawTopic['display_name']);
          if (name != null && conceptSeen.add(name.toLowerCase())) {
            concepts.add(name);
          }
        }
      }
    }

    final citations = <PatentCitation>[];
    final rawRefs = item['referenced_works'] as List<dynamic>?;
    if (rawRefs != null) {
      for (final rawRef in rawRefs) {
        final ref = _nonEmptyString(rawRef);
        if (ref == null) continue;
        citations.add(
          PatentCitation(
            number: _extractShortId(ref) ?? ref,
            title: ref,
            isNpl: true,
            rawText: ref,
          ),
        );
      }
    }

    final kind = _nonEmptyString(item['type']);
    final language = _nonEmptyString(item['language'])?.toLowerCase() ?? 'en';

    return Patent(
      id: '$providerId:$shortId',
      source: providerId,
      number: shortId,
      country: (countryCode ?? 'WO').toUpperCase(),
      kind: kind,
      title: title,
      abstract: abstractText,
      language: language,
      status: PatentStatus.active,
      statusRaw: kind ?? 'published',
      pubDate: pubDate,
      applicants: List<String>.unmodifiable(applicants),
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(concepts),
      pdfUrl: pdfUrl,
      sourceUrl: sourceUrl,
      citations: List<PatentCitation>.unmodifiable(citations),
    );
  }

  /// Reconstructs plain-text abstract from an OpenAlex `abstract_inverted_index`.
  static String? reconstructAbstract(Object? invertedIndex) {
    if (invertedIndex is! Map) {
      return null;
    }
    if (invertedIndex.isEmpty) {
      return null;
    }

    final positionedWords = <({int position, String word})>[];
    for (final entry in invertedIndex.entries) {
      final word = entry.key.toString();
      final positions = entry.value;
      if (positions is! List<dynamic>) continue;
      for (final rawPos in positions) {
        if (rawPos is num) {
          final pos = rawPos.toInt();
          if (pos >= 0) {
            positionedWords.add((position: pos, word: word));
          }
        }
      }
    }

    if (positionedWords.isEmpty) {
      return null;
    }

    positionedWords.sort((a, b) => a.position.compareTo(b.position));
    final text = positionedWords.map((e) => e.word).join(' ').trim();
    return text.isEmpty ? null : text;
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  Map<String, String> get _requestHeaders => <String, String>{
        'Accept': 'application/json',
        'User-Agent': userAgent,
      };

  static String _formatSearchText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    if (_booleanOpPattern.hasMatch(trimmed)) {
      return trimmed;
    }

    final hasCyrillic = _cyrillicPattern.hasMatch(trimmed);
    final hasLatin = _latinPattern.hasMatch(trimmed);
    if (!hasCyrillic || !hasLatin) {
      return trimmed;
    }

    // Group Cyrillic and Latin terms with OR so bilingual expanded queries do
    // not require both scripts simultaneously on OpenAlex's implicit-AND search.
    final cyrillicTerms = <String>[];
    final latinTerms = <String>[];
    for (final token in trimmed.split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      if (_cyrillicPattern.hasMatch(token)) {
        cyrillicTerms.add(token);
      } else {
        latinTerms.add(token);
      }
    }
    if (cyrillicTerms.isEmpty || latinTerms.isEmpty) {
      return trimmed;
    }
    return '(${latinTerms.join(' ')}) OR (${cyrillicTerms.join(' ')})';
  }

  static List<String> _buildFilterParts(SearchQuery query) {
    final parts = <String>[];

    if (query.dateFrom != null && query.dateTo != null) {
      final fromYear = query.dateFrom!.year;
      final toYear = query.dateTo!.year;
      parts.add(
        fromYear == toYear
            ? 'publication_year:$fromYear'
            : 'publication_year:$fromYear-$toYear',
      );
    } else if (query.dateFrom != null) {
      parts.add('publication_year:>${query.dateFrom!.year - 1}');
    } else if (query.dateTo != null) {
      parts.add('publication_year:<${query.dateTo!.year + 1}');
    }

    if (query.countries.isNotEmpty && query.countries.length <= 2) {
      final isoCountries = query.countries
          .map((c) => c.trim().toUpperCase())
          .where((c) => c.length == 2 && c != 'WO' && c != 'EP')
          .toList(growable: false);
      if (isoCountries.length == query.countries.length &&
          isoCountries.isNotEmpty) {
        parts.add('authorships.countries:${isoCountries.join('|')}');
      }
    }

    return parts;
  }

  static String _normalizeWorkId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    var normalized = trimmed;
    if (normalized.startsWith('$providerId:')) {
      normalized = normalized.substring(providerId.length + 1).trim();
    }
    if (normalized.startsWith('https://openalex.org/') ||
        normalized.startsWith('http://openalex.org/')) {
      final short = _extractShortId(normalized);
      if (short != null && short.isNotEmpty) {
        return short;
      }
    }
    return normalized;
  }

  static String? _extractShortId(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.pathSegments.isNotEmpty) {
      for (var i = parsed.pathSegments.length - 1; i >= 0; i--) {
        final segment = parsed.pathSegments[i].trim();
        if (segment.isNotEmpty) {
          return segment;
        }
      }
    }
    return trimmed;
  }

  static String? _normalizeDoiUrl(String? doi) {
    if (doi == null) return null;
    final trimmed = doi.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return 'https://doi.org/$trimmed';
  }

  static DateTime? _parsePublicationDate(Object? rawDate, Object? rawYear) {
    final dateStr = _nonEmptyString(rawDate);
    if (dateStr != null) {
      final parsed = DateTime.tryParse(dateStr);
      if (parsed != null) {
        if (parsed.isUtc) {
          return parsed;
        }
        return DateTime.utc(
          parsed.year,
          parsed.month,
          parsed.day,
          parsed.hour,
          parsed.minute,
          parsed.second,
        );
      }
    }
    if (rawYear is num) {
      return DateTime.utc(rawYear.toInt());
    }
    return null;
  }

  static String? _nonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException.forProvider(providerId: providerId);
    }
  }
}
