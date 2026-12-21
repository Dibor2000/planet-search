import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'provider_html_utils.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';
import 'status_normalizer.dart';

/// Free global patent search and full-page detail provider backed by
/// Google Patents (`https://patents.google.com`), requiring zero API keys.
///
/// Covers `WO`, `EP`, `US`, `CN`, `JP`, `KR`, `DE`, `FR`, `GB`, `CA`, `AU`,
/// `RU`, and `EA` publications with drawings, PDF links, claims, and legal
/// status. Uses polite rate limiting (`1 req / 3s`) and zero retries to avoid
/// triggering automated-traffic blocks; surfaces a clean [ProviderException] if
/// temporarily rate-limited or unreachable without VPN.
class GooglePatentsProvider implements PatentProvider {
  GooglePatentsProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = defaultBaseUrl,
    this.storageBaseUrl = defaultStorageBaseUrl,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('GooglePatentsProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 2,
                    perDuration: const Duration(seconds: 3),
                    maxConcurrent: 1,
                    providerId: providerId,
                  ),
              providerId: providerId,
              maxRetries: 0,
              timeout: const Duration(seconds: 15),
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'google_patents';
  static const String defaultBaseUrl = 'https://patents.google.com';
  static const String defaultStorageBaseUrl =
      'https://patentimages.storage.googleapis.com';
  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) PatentSearchDesktop/1.0';

  static final RegExp _patentNumberRe = RegExp(r'^[A-Z]{2}\d{4,}[A-Z]?\d?$');
  static final RegExp _leadingCountryRe = RegExp(r'^([A-Z]{2})');
  static final RegExp _trailingKindRe = RegExp(r'([A-Z]\d?)$');
  static final RegExp _ipcCodeRe = RegExp(r'^[A-HY]\d{2}[A-Z]\d*/\d+');
  static final RegExp _storageImageUrlRe = RegExp(
    r'''https://patentimages\.storage\.googleapis\.com/[^"'\s<>]+\.(?:png|jpe?g|gif|webp)''',
    caseSensitive: false,
  );

  final String baseUrl;
  final String storageBaseUrl;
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
        supportsImages: true,
        supportsPdf: true,
        supportsLegalStatus: true,
        supportsFamily: false,
        supportedCountries: <String>[
          'WO',
          'EP',
          'US',
          'CN',
          'JP',
          'KR',
          'DE',
          'FR',
          'GB',
          'CA',
          'AU',
          'RU',
          'EA',
        ],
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

    final innerParams = <String>[
      'q=${Uri.encodeQueryComponent(trimmed)}',
    ];
    final countries = query.countries
        .map((c) => c.trim().toUpperCase())
        .where((c) => c.length == 2)
        .toList(growable: false);
    if (countries.isNotEmpty) {
      innerParams.add('country=${countries.join(',')}');
    }
    if (query.dateFrom != null) {
      innerParams.add('after=priority:${_formatCompactDate(query.dateFrom!)}');
    }
    if (query.dateTo != null) {
      innerParams.add('before=priority:${_formatCompactDate(query.dateTo!)}');
    }
    innerParams.add('num=$pageSize');
    innerParams.add('page=${(page - 1).clamp(0, 20)}');

    final encodedInner = Uri.encodeQueryComponent(innerParams.join('&'));
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$cleanBase/xhr/query?url=$encodedInner&exp=');

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'User-Agent': userAgent,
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

    final body = utf8.decode(response.bodyBytes, allowMalformed: true).trim();
    if (response.statusCode == 429 ||
        response.statusCode < 200 ||
        response.statusCode >= 300 ||
        !body.startsWith('{')) {
      final isRateLimited =
          response.statusCode == 429 ||
          (response.statusCode == 200 && !body.startsWith('{'));
      throw ProviderException(
        isRateLimited
            ? 'Google Patents temporarily rate-limited or blocked automated queries'
            : 'Google Patents search failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: isRateLimited ? 429 : response.statusCode,
      );
    }

    try {
      return parseSearchResponse(
        body,
        page: page,
        pageSize: pageSize,
        baseUrl: cleanBase,
        storageBaseUrl: storageBaseUrl,
      );
    } catch (error, stackTrace) {
      if (error is ProviderException) rethrow;
      _logger.warning('Google Patents search parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse Google Patents search response: $error',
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

    final normalized = _normalizePatentNumber(idOrNumber);
    if (normalized == null) {
      return null;
    }

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$cleanBase/patent/$normalized/en');

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept': 'text/html,application/xhtml+xml;q=0.9,*/*;q=0.8',
        'User-Agent': userAgent,
      },
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (response.statusCode == 404) {
      return null;
    }

    final html = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode == 429 ||
        response.statusCode < 200 ||
        response.statusCode >= 300 ||
        _looksLikeBlockPage(html)) {
      final blocked = response.statusCode == 429 || _looksLikeBlockPage(html);
      throw ProviderException(
        blocked
            ? 'Google Patents temporarily rate-limited or unavailable'
            : 'Google Patents details failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: blocked ? 429 : response.statusCode,
      );
    }

    return parseDetailHtml(
      html,
      publicationNumber: normalized,
      baseUrl: cleanBase,
    );
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    final details = await getDetails(
      publicationNumber,
      cancelToken: cancelToken,
    );
    return details?.images ?? const <PatentImage>[];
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

  /// Parses a `/xhr/query` JSON response from Google Patents into [SearchResult].
  static SearchResult parseSearchResponse(
    String body, {
    int page = 1,
    int pageSize = 25,
    String baseUrl = defaultBaseUrl,
    String storageBaseUrl = defaultStorageBaseUrl,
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

    final results = decoded['results'] as Map<String, dynamic>?;
    if (results == null) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final clusters = results['cluster'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];
    final seenNumbers = <String>{};
    for (final rawCluster in clusters) {
      if (rawCluster is! Map<String, dynamic>) continue;
      final clusterResults =
          rawCluster['result'] as List<dynamic>? ?? const <dynamic>[];
      for (final entry in clusterResults) {
        if (entry is! Map<String, dynamic>) continue;
        final patent = parseSearchItem(
          entry,
          baseUrl: baseUrl,
          storageBaseUrl: storageBaseUrl,
        );
        if (patent != null && seenNumbers.add(patent.number)) {
          items.add(patent);
        }
      }
    }

    final totalCount =
        (results['total_num_results'] as num?)?.toInt() ?? items.length;
    final hasMore = (page * pageSize) < totalCount && items.isNotEmpty;

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses one element of `results.cluster[].result[]` into [Patent].
  static Patent? parseSearchItem(
    Map<String, dynamic> entry, {
    String baseUrl = defaultBaseUrl,
    String storageBaseUrl = defaultStorageBaseUrl,
  }) {
    final p = entry['patent'] as Map<String, dynamic>?;
    if (p == null) return null;

    final rawNumber = (p['publication_number'] as String?)?.trim() ??
        _numberFromDocPath(entry['id'] as String?);
    if (rawNumber == null || rawNumber.isEmpty) {
      return null;
    }

    final pubNumber = rawNumber.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    final country =
        _leadingCountryRe.firstMatch(pubNumber)?.group(1) ?? 'WO';
    final kind = _trailingKindRe.firstMatch(pubNumber)?.group(1);

    final title = stripHtmlTags(p['title'] as String?) ?? pubNumber;
    final abstractText = stripHtmlTags(p['snippet'] as String?);
    final language =
        (p['language'] as String?)?.trim().toLowerCase() ?? 'en';

    final inventors = _splitPeople(p['inventor'] as String?);
    final applicants = _splitPeople(p['assignee'] as String?);

    final priorityDate = _parseIsoDate(p['priority_date'] as String?);
    final filingDate = _parseIsoDate(p['filing_date'] as String?);
    final pubDate = _parseIsoDate(p['publication_date'] as String?) ??
        _parseIsoDate(p['grant_date'] as String?);

    final cleanStorage = storageBaseUrl.endsWith('/')
        ? storageBaseUrl.substring(0, storageBaseUrl.length - 1)
        : storageBaseUrl;
    final pdfRel = (p['pdf'] as String?)?.trim();
    final pdfUrl = (pdfRel != null && pdfRel.isNotEmpty)
        ? _resolveStorageUrl(pdfRel, cleanStorage)
        : null;

    final images = <PatentImage>[];
    final seenUrls = <String>{};
    final rawFigures = p['figures'] as List<dynamic>?;
    if (rawFigures != null) {
      for (var i = 0; i < rawFigures.length; i++) {
        final fig = rawFigures[i];
        if (fig is! Map<String, dynamic>) continue;
        final fullRel = (fig['full'] as String?)?.trim();
        final thumbRel = (fig['thumbnail'] as String?)?.trim();
        final chosen = (fullRel != null && fullRel.isNotEmpty)
            ? fullRel
            : thumbRel;
        if (chosen == null || chosen.isEmpty) continue;
        final resolved = _resolveStorageUrl(chosen, cleanStorage);
        if (seenUrls.add(resolved)) {
          images.add(
            PatentImage(
              url: resolved,
              pageNumber: i + 1,
              mimeType: _mimeFromUrl(resolved),
            ),
          );
        }
      }
    }
    if (images.isEmpty) {
      final thumbRel = (p['thumbnail'] as String?)?.trim();
      if (thumbRel != null && thumbRel.isNotEmpty) {
        final resolved = _resolveStorageUrl(thumbRel, cleanStorage);
        images.add(
          PatentImage(
            url: resolved,
            pageNumber: 1,
            mimeType: _mimeFromUrl(resolved),
          ),
        );
      }
    }

    final statusPair = _extractAggregatedStatus(
      p['family_metadata'],
      countryCode: country,
    );

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    return Patent(
      id: '$providerId:$pubNumber',
      source: providerId,
      number: pubNumber,
      country: country,
      kind: kind,
      title: title,
      abstract: abstractText,
      language: language,
      status: statusPair.status,
      statusRaw: statusPair.raw,
      priorityDate: priorityDate,
      filingDate: filingDate,
      pubDate: pubDate,
      applicants: applicants,
      inventors: inventors,
      images: List<PatentImage>.unmodifiable(images),
      pdfUrl: pdfUrl,
      sourceUrl: '$cleanBase/patent/$pubNumber/en',
    );
  }

  /// Parses full patent detail HTML from `https://patents.google.com/patent/{num}/en`.
  static Patent parseDetailHtml(
    String html, {
    required String publicationNumber,
    String baseUrl = defaultBaseUrl,
  }) {
    final pubNumber = publicationNumber.trim().toUpperCase();
    final country =
        _leadingCountryRe.firstMatch(pubNumber)?.group(1) ?? 'WO';
    final kind = _trailingKindRe.firstMatch(pubNumber)?.group(1);
    final metas = extractMetaTags(html);

    String? title = findMetaContents(metas, name: 'DC.title').firstOrNull;
    if (title != null) {
      title = stripHtmlTags(title);
    }
    if (title == null || title.isEmpty) {
      final htmlTitleMatch = RegExp(
        r'<title\b[^>]*>(.*?)</title>',
        caseSensitive: false,
        dotAll: true,
      ).firstMatch(html);
      final rawHtmlTitle = stripHtmlTags(htmlTitleMatch?.group(1));
      if (rawHtmlTitle != null) {
        title = rawHtmlTitle
            .replaceAll(RegExp(r'\s*-\s*Google Patents\s*$', caseSensitive: false), '')
            .replaceFirst(RegExp('^$pubNumber\\s*-\\s*'), '')
            .trim();
      }
    }
    title = (title == null || title.isEmpty) ? pubNumber : title;

    final abstractSection = extractBalancedTagInnerHtml(
      html,
      tagName: 'section',
      openTagPattern: RegExp(
        r'''<section\b[^>]*itemprop\s*=\s*["']abstract["'][^>]*>''',
        caseSensitive: false,
      ),
    );
    final abstractText =
        stripHtmlTags(abstractSection, preserveNewlines: true) ??
            stripHtmlTags(
              findMetaContents(metas, name: 'DC.description').firstOrNull,
            );

    final claimsSection = extractBalancedTagInnerHtml(
      html,
      tagName: 'section',
      openTagPattern: RegExp(
        r'''<section\b[^>]*itemprop\s*=\s*["']claims["'][^>]*>''',
        caseSensitive: false,
      ),
    );
    final claimsText = stripHtmlTags(claimsSection, preserveNewlines: true);

    final descSection = extractBalancedTagInnerHtml(
      html,
      tagName: 'section',
      openTagPattern: RegExp(
        r'''<section\b[^>]*itemprop\s*=\s*["']description["'][^>]*>''',
        caseSensitive: false,
      ),
    );
    var descriptionText = stripHtmlTags(descSection, preserveNewlines: true);
    if (descriptionText != null && descriptionText.length > 40000) {
      descriptionText = '${descriptionText.substring(0, 40000)}...';
    }

    final inventors = List<String>.unmodifiable(
      findMetaContents(metas, name: 'DC.contributor', scheme: 'inventor')
          .toSet(),
    );
    final applicants = List<String>.unmodifiable(
      findMetaContents(metas, name: 'DC.contributor', scheme: 'assignee')
          .toSet(),
    );

    final filingDate = _parseIsoDate(
      findMetaContents(metas, name: 'DC.date', scheme: 'dateSubmitted')
          .firstOrNull,
    );
    final pubDate = _parseIsoDate(
      findMetaContents(metas, name: 'DC.date', scheme: 'issue').firstOrNull,
    );

    final citations = <PatentCitation>[];
    final seenCitations = <String>{};
    for (final rawRef
        in findMetaContents(metas, name: 'DC.relation', scheme: 'references')) {
      final compact = rawRef.replaceAll(':', '').trim().toUpperCase();
      if (compact.isNotEmpty && seenCitations.add(compact)) {
        citations.add(
          PatentCitation(number: compact, rawText: rawRef),
        );
      }
    }

    final pdfMatch = RegExp(
      r'''href\s*=\s*["']([^"']+\.pdf[^"']*)["'][^>]*itemprop\s*=\s*["']pdfLink["']|itemprop\s*=\s*["']pdfLink["'][^>]*href\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    ).firstMatch(html);
    final pdfUrl = (pdfMatch?.group(1) ?? pdfMatch?.group(2))?.trim();

    final statusMatch = RegExp(
      r'''<[^>]+itemprop\s*=\s*["']ifiStatus["'][^>]*>(.*?)</[^>]+>''',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    final statusRaw = stripHtmlTags(statusMatch?.group(1));
    final status = statusRaw != null
        ? PatentStatusNormalizer.normalize(statusRaw)
        : PatentStatus.unknown;

    final ipcCodes = <String>[];
    final seenIpc = <String>{};
    final ipcMatchRe = RegExp(
      r'''<span\b[^>]*itemprop\s*=\s*["']Code["'][^>]*>(.*?)</span>''',
      caseSensitive: false,
      dotAll: true,
    );
    for (final match in ipcMatchRe.allMatches(html)) {
      final code = stripHtmlTags(match.group(1))?.toUpperCase();
      if (code != null && _ipcCodeRe.hasMatch(code) && seenIpc.add(code)) {
        ipcCodes.add(code);
      }
    }

    final images = <PatentImage>[];
    final seenImages = <String>{};
    for (final match in _storageImageUrlRe.allMatches(html)) {
      final url = match.group(0);
      if (url == null || url.isEmpty) continue;
      if (url.contains('/thumbnails/')) continue;
      if (seenImages.add(url)) {
        images.add(
          PatentImage(
            url: url,
            pageNumber: images.length + 1,
            mimeType: _mimeFromUrl(url),
          ),
        );
        if (images.length >= 15) break;
      }
    }

    final langMatch = RegExp(
      r'<html\b[^>]*\blang\s*=\s*["\x27]([a-zA-Z-]+)["\x27]',
      caseSensitive: false,
    ).firstMatch(html);
    final language =
        langMatch?.group(1)?.split('-').first.toLowerCase() ?? 'en';

    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    return Patent(
      id: '$providerId:$pubNumber',
      source: providerId,
      number: pubNumber,
      country: country,
      kind: kind,
      title: title,
      abstract: abstractText,
      claims: claimsText,
      description: descriptionText,
      language: language,
      status: status,
      statusRaw: statusRaw,
      filingDate: filingDate,
      pubDate: pubDate,
      applicants: applicants,
      inventors: inventors,
      ipc: List<String>.unmodifiable(ipcCodes),
      images: List<PatentImage>.unmodifiable(images),
      pdfUrl: pdfUrl,
      citations: List<PatentCitation>.unmodifiable(citations),
      sourceUrl: '$cleanBase/patent/$pubNumber/en',
    );
  }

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

  static String? _normalizePatentNumber(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('$providerId:')) {
      trimmed = trimmed.substring(providerId.length + 1).trim();
    }
    final compact =
        trimmed.toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
    return _patentNumberRe.hasMatch(compact) ? compact : null;
  }

  static String? _numberFromDocPath(String? docPath) {
    if (docPath == null || docPath.isEmpty) return null;
    final parts = docPath.split('/');
    if (parts.length >= 2 && parts[0] == 'patent') {
      return parts[1];
    }
    return null;
  }

  static List<String> _splitPeople(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    final cleaned = stripHtmlTags(raw) ?? '';
    if (cleaned.isEmpty) return const <String>[];
    return List<String>.unmodifiable(
      cleaned
          .split(RegExp(r'\s*[;|]\s*'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet(),
    );
  }

  static String _resolveStorageUrl(String pathOrUrl, String cleanStorageBase) {
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    final cleanRel = pathOrUrl.startsWith('/') ? pathOrUrl.substring(1) : pathOrUrl;
    return '$cleanStorageBase/$cleanRel';
  }

  static String _mimeFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/png';
  }

  static ({PatentStatus status, String? raw}) _extractAggregatedStatus(
    Object? familyMetadata, {
    required String countryCode,
  }) {
    if (familyMetadata is! Map<String, dynamic>) {
      return (status: PatentStatus.unknown, raw: null);
    }
    final aggregated = familyMetadata['aggregated'] as Map<String, dynamic>?;
    final list = aggregated?['country_status'] as List<dynamic>?;
    if (list == null || list.isEmpty) {
      return (status: PatentStatus.unknown, raw: null);
    }

    Map<String, dynamic>? chosen;
    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      chosen ??= item;
      final itemCountry =
          (item['country_code'] as String?)?.trim().toUpperCase();
      if (itemCountry == countryCode) {
        chosen = item;
        break;
      }
    }

    final bestStage = chosen?['best_patent_stage'] as Map<String, dynamic>?;
    final rawState = (bestStage?['state'] as String?)?.trim();
    if (rawState == null || rawState.isEmpty) {
      return (status: PatentStatus.unknown, raw: null);
    }
    switch (rawState.toUpperCase()) {
      case 'ACTIVE':
        return (status: PatentStatus.active, raw: rawState);
      case 'NOT_ACTIVE':
      case 'EXPIRED':
        return (status: PatentStatus.expired, raw: rawState);
      case 'PENDING':
        return (status: PatentStatus.pending, raw: rawState);
      case 'REVOKED':
        return (status: PatentStatus.revoked, raw: rawState);
      default:
        return (
          status: PatentStatusNormalizer.normalize(rawState),
          raw: rawState,
        );
    }
  }

  static DateTime? _parseIsoDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim());
    if (parsed == null) return null;
    return parsed.isUtc
        ? parsed
        : DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  static String _formatCompactDate(DateTime date) {
    final utc = date.toUtc();
    return '${utc.year.toString().padLeft(4, '0')}'
        '${utc.month.toString().padLeft(2, '0')}'
        '${utc.day.toString().padLeft(2, '0')}';
  }

  static bool _looksLikeBlockPage(String html) {
    final lower = html.toLowerCase();
    return lower.contains('sending automated queries') ||
        (lower.contains('<title>sorry') && lower.contains('google'));
  }
}
