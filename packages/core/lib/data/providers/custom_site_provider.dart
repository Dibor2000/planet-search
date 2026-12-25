import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/custom_site_source.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'provider_html_utils.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// [PatentProvider] adapter that queries a user-defined [CustomSiteSource]
/// and normalizes either JSON API responses or HTML search result pages.
class CustomSitePatentProvider implements PatentProvider {
  CustomSitePatentProvider(
    this.site, {
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.userAgent = defaultUserAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('CustomSitePatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 4,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 2,
                    providerId: 'custom_${site.id}',
                  ),
              providerId: 'custom_${site.id}',
            ),
        _ownsHttp = httpClient == null;

  static const String defaultUserAgent =
      'PatentSearchDesktop/1.0 (+https://patentsearch.local)';

  static final RegExp _scriptStyleCommentPattern = RegExp(
    r'<(script|style|noscript)\b[^>]*>.*?</\1>|<!--.*?-->',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _titleTagPattern = RegExp(
    r'<title\b[^>]*>(.*?)</title>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _metaTagPattern = RegExp(
    r'<meta\b([^>]*)>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _headingPattern = RegExp(
    r'<(h[23])\b[^>]*>(.*?)</\1>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _wrappedHeadingAnchorPattern = RegExp(
    r'<a\b([^>]*)>\s*<(h[23])\b[^>]*>(.*?)</\2>\s*</a>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _anchorPattern = RegExp(
    r'<a\b([^>]*)>(.*?)</a>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _htmlTagPattern = RegExp(r'<[^>]+>', dotAll: true);
  static final RegExp _patentNumberPattern = RegExp(
    r'\b([A-Z]{2}\d{5,}[A-Z]?\d?)\b',
  );
  static final RegExp _cyrillicPattern = RegExp(r'[\u0400-\u04FF]');

  final CustomSiteSource site;
  final String userAgent;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get id => 'custom_${site.id}';

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsImages: false,
        supportsPdf: false,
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

    final Uri uri;
    try {
      uri = site.buildSearchUri(trimmed);
    } on FormatException catch (error, stackTrace) {
      throw ProviderException(
        'Invalid URL template for custom site ${site.name}: $error',
        providerId: id,
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if ((uri.scheme != 'http' && uri.scheme != 'https') || !uri.hasAuthority) {
      throw ProviderException(
        'Unsupported custom site URL scheme: $uri',
        providerId: id,
      );
    }

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept':
            'application/json, text/html, application/xhtml+xml;q=0.9, */*;q=0.8',
        'User-Agent': userAgent,
      },
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'Custom site ${site.name} returned HTTP ${response.statusCode}',
        providerId: id,
        statusCode: response.statusCode,
      );
    }

    try {
      return parseResponse(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        requestUri: uri,
        contentType: response.headers['content-type'],
        page: page,
        pageSize: pageSize,
      );
    } catch (error, stackTrace) {
      if (error is ProviderException) rethrow;
      _logger.warning(
        'Custom site ${site.name} parse error',
        error,
        stackTrace,
      );
      throw ProviderException(
        'Failed to parse response from ${site.name}: $error',
        providerId: id,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<Patent?> getDetails(
    String idOrUrl, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final trimmed = idOrUrl.trim();
    final parsed = Uri.tryParse(trimmed);
    if (parsed == null ||
        (parsed.scheme != 'http' && parsed.scheme != 'https') ||
        !parsed.hasAuthority) {
      return null;
    }

    final response = await _http.get(
      parsed,
      headers: <String, String>{
        'Accept':
            'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8',
        'User-Agent': userAgent,
      },
      cancelToken: cancelToken,
    );
    _checkCancelled(cancelToken);

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'Custom site ${site.name} page load failed with HTTP ${response.statusCode}',
        providerId: id,
        statusCode: response.statusCode,
      );
    }

    final body = utf8.decode(response.bodyBytes, allowMalformed: true);
    return parseDetailPageHtml(
      body,
      pageUri: parsed,
    );
  }

  /// Extracts title, meta description, body text, and images from a fetched
  /// custom-site web page so full details render in the patent detail view.
  @visibleForTesting
  Patent parseDetailPageHtml(
    String html, {
    required Uri pageUri,
  }) {
    final metas = extractMetaTags(html);

    final h1Match = RegExp(
      r'<h1\b[^>]*>(.*?)</h1>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(html);
    final titleTagMatch = _titleTagPattern.firstMatch(html);
    final title = stripHtmlTags(h1Match?.group(1)) ??
        stripHtmlTags(titleTagMatch?.group(1)) ??
        pageUri.host;

    final abstractText = findMetaContents(metas, name: 'DC.description')
            .firstOrNull ??
        findMetaContents(metas, name: 'description').firstOrNull ??
        metas
            .where((m) => (m['property'] ?? '').toLowerCase() == 'og:description')
            .map((m) => m['content']?.trim())
            .whereType<String>()
            .firstOrNull;

    final mainContent = extractBalancedTagInnerHtml(
          html,
          tagName: 'article',
          openTagPattern: RegExp(r'<article\b[^>]*>', caseSensitive: false),
        ) ??
        extractBalancedTagInnerHtml(
          html,
          tagName: 'main',
          openTagPattern: RegExp(r'<main\b[^>]*>', caseSensitive: false),
        );

    String? descriptionText;
    if (mainContent != null) {
      descriptionText = stripHtmlTags(mainContent, preserveNewlines: true);
    } else {
      final pMatches = RegExp(
        r'<p\b[^>]*>(.*?)</p>',
        caseSensitive: false,
        dotAll: true,
      ).allMatches(html);
      final paragraphs = pMatches
          .map((m) => stripHtmlTags(m.group(1)))
          .whereType<String>()
          .where((text) => text.length >= 25)
          .take(80)
          .toList(growable: false);
      if (paragraphs.isNotEmpty) {
        descriptionText = paragraphs.join('\n\n');
      }
    }
    if (descriptionText != null && descriptionText.length > 30000) {
      descriptionText = '${descriptionText.substring(0, 30000)}...';
    }

    final images = <PatentImage>[];
    final seenUrls = <String>{};
    final imgPattern = RegExp(
      r'<img\b([^>]*)>',
      caseSensitive: false,
      dotAll: true,
    );
    for (final match in imgPattern.allMatches(html)) {
      final attrs = parseHtmlAttributes(match.group(1) ?? '');
      final rawSrc = (attrs['src'] ?? attrs['data-src'])?.trim();
      if (rawSrc == null || rawSrc.isEmpty || rawSrc.startsWith('data:')) {
        continue;
      }
      final resolved = pageUri.resolve(rawSrc);
      if (resolved.scheme != 'http' && resolved.scheme != 'https') {
        continue;
      }
      final resolvedStr = resolved.toString();
      if (resolvedStr.toLowerCase().endsWith('.svg')) {
        continue;
      }
      if (seenUrls.add(resolvedStr)) {
        images.add(
          PatentImage(
            url: resolvedStr,
            pageNumber: images.length + 1,
            description: attrs['alt'],
          ),
        );
        if (images.length >= 10) break;
      }
    }

    final language = _detectLanguage('$title ${abstractText ?? ''}');
    final patentNumber = _extractPatentNumber(title) ??
        _extractPatentNumber(pageUri.toString()) ??
        pageUri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ??
        pageUri.host;

    return Patent(
      id: '$id:${pageUri.toString().hashCode}',
      source: id,
      number: patentNumber,
      country: _inferCountryFromNumber(patentNumber) ?? 'WO',
      title: title,
      abstract: abstractText,
      description: descriptionText,
      language: language,
      status: PatentStatus.unknown,
      images: List<PatentImage>.unmodifiable(images),
      sourceUrl: pageUri.toString(),
    );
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

  /// Parses either a JSON or HTML response body into a [SearchResult].
  @visibleForTesting
  SearchResult parseResponse(
    String body, {
    required Uri requestUri,
    String? contentType,
    int page = 1,
    int pageSize = 25,
  }) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final normalizedType = contentType?.toLowerCase() ?? '';
    final looksLikeJson = normalizedType.contains('json') ||
        (!normalizedType.contains('html') &&
            (trimmed.startsWith('{') || trimmed.startsWith('[')));

    if (looksLikeJson) {
      return parseJsonResponse(
        trimmed,
        requestUri: requestUri,
        page: page,
        pageSize: pageSize,
      );
    }

    return parseHtmlResponse(
      body,
      requestUri: requestUri,
      page: page,
      pageSize: pageSize,
    );
  }

  /// Parses a JSON response body containing `items`, `results`, `hits`,
  /// `works`, `docs`, or `patents` arrays (or a top-level array).
  SearchResult parseJsonResponse(
    String body, {
    required Uri requestUri,
    int page = 1,
    int pageSize = 25,
  }) {
    final decoded = jsonDecode(body);
    final rawList = _extractJsonArray(decoded);
    if (rawList == null) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: page,
        pageSize: pageSize,
        hasMore: false,
      );
    }

    final items = <Patent>[];
    for (var i = 0; i < rawList.length; i++) {
      final entry = rawList[i];
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      final patent = _mapJsonItem(map, index: i, requestUri: requestUri);
      if (patent != null) {
        items.add(patent);
      }
    }

    final totalCount = _extractTotalCount(decoded) ?? items.length;
    final hasMore = _extractHasMore(decoded) ?? ((page * pageSize) < totalCount);

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: hasMore,
    );
  }

  /// Parses an HTML search result page by extracting `<title>`,
  /// `<meta name="description">`, and `<a href>` / `<h2>` / `<h3>` links
  /// with absolute URL resolution against [requestUri].
  SearchResult parseHtmlResponse(
    String html, {
    required Uri requestUri,
    int page = 1,
    int pageSize = 25,
  }) {
    final cleanedHtml = html.replaceAll(_scriptStyleCommentPattern, ' ');
    final pageTitle = _extractTitle(cleanedHtml);
    final metaDescription = _extractMetaDescription(cleanedHtml);

    final extracted = <_HtmlCandidate>[];
    final seenUrls = <String>{};
    final seenTitles = <String>{};

    // 1. Prefer links wrapped in or wrapping <h2>/<h3> headings.
    for (final match in _wrappedHeadingAnchorPattern.allMatches(cleanedHtml)) {
      final attrs = match.group(1) ?? '';
      final rawHref = _extractAttribute(attrs, 'href');
      final text = _cleanText(match.group(3) ?? '');
      final resolved = _resolveHttpUrl(requestUri, rawHref);
      if (resolved != null && text.isNotEmpty && seenUrls.add(resolved)) {
        seenTitles.add(text.toLowerCase());
        extracted.add(_HtmlCandidate(title: text, url: resolved));
      }
    }

    for (final match in _headingPattern.allMatches(cleanedHtml)) {
      final inner = match.group(2) ?? '';
      final anchorMatch = _anchorPattern.firstMatch(inner);
      if (anchorMatch != null) {
        final attrs = anchorMatch.group(1) ?? '';
        final rawHref = _extractAttribute(attrs, 'href');
        final text = _cleanText(anchorMatch.group(2) ?? '')
            .ifEmpty(_extractAttribute(attrs, 'title'))
            .ifEmpty(_extractAttribute(attrs, 'aria-label'));
        final resolved = _resolveHttpUrl(requestUri, rawHref);
        if (resolved != null && text.isNotEmpty && seenUrls.add(resolved)) {
          seenTitles.add(text.toLowerCase());
          extracted.add(_HtmlCandidate(title: text, url: resolved));
        }
      }
    }

    // 2. Collect remaining <a href> links.
    for (final match in _anchorPattern.allMatches(cleanedHtml)) {
      final attrs = match.group(1) ?? '';
      final rawHref = _extractAttribute(attrs, 'href');
      final resolved = _resolveHttpUrl(requestUri, rawHref);
      if (resolved == null || !seenUrls.add(resolved)) {
        continue;
      }
      final text = _cleanText(match.group(2) ?? '')
          .ifEmpty(_extractAttribute(attrs, 'title'))
          .ifEmpty(_extractAttribute(attrs, 'aria-label'));
      if (text.isEmpty) {
        seenUrls.remove(resolved);
        continue;
      }
      seenTitles.add(text.toLowerCase());
      extracted.add(_HtmlCandidate(title: text, url: resolved));
    }

    // 3. If no links were found, fall back to unlinked <h2>/<h3> headings.
    if (extracted.isEmpty) {
      for (final match in _headingPattern.allMatches(cleanedHtml)) {
        final text = _cleanText(match.group(2) ?? '');
        if (text.isNotEmpty && seenTitles.add(text.toLowerCase())) {
          extracted.add(
            _HtmlCandidate(title: text, url: requestUri.toString()),
          );
        }
      }
    }

    // 4. Final fallback to page <title> + <meta name="description">.
    if (extracted.isEmpty && (pageTitle != null || metaDescription != null)) {
      extracted.add(
        _HtmlCandidate(
          title: pageTitle ?? metaDescription ?? site.name,
          url: requestUri.toString(),
          snippet: metaDescription,
        ),
      );
    }

    final totalCount = extracted.length;
    final limited = extracted.take(pageSize).toList(growable: false);
    final items = <Patent>[];

    for (var i = 0; i < limited.length; i++) {
      final candidate = limited[i];
      final number = _extractPatentNumber(candidate.title) ??
          _extractPatentNumber(candidate.url) ??
          'CUSTOM-${i + 1}';
      final country = _inferCountryFromNumber(number) ?? 'WO';
      final abstractText = candidate.snippet ?? metaDescription;
      final language = _detectLanguage('${candidate.title} ${abstractText ?? ''}');

      items.add(
        Patent(
          id: '$id:$number:${i + 1}',
          source: id,
          number: number,
          country: country,
          title: candidate.title,
          abstract: abstractText,
          language: language,
          status: PatentStatus.unknown,
          sourceUrl: candidate.url,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: items.length < totalCount,
    );
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  Patent? _mapJsonItem(
    Map<String, dynamic> item, {
    required int index,
    required Uri requestUri,
  }) {
    final rawNumber = _firstNonEmpty(item, const <String>[
      'number',
      'patent_number',
      'publication_number',
      'publicationNumber',
      'doc_number',
      'patent_id',
      'id',
      'doi',
    ]);
    final rawTitle = _firstNonEmpty(item, const <String>[
      'title',
      'display_name',
      'patent_title',
      'name',
      'headline',
    ]);
    final rawUrl = _firstNonEmpty(item, const <String>[
      'sourceUrl',
      'source_url',
      'url',
      'link',
      'href',
      'html_url',
      'patent_url',
    ]);

    final title = rawTitle ?? rawNumber ?? rawUrl;
    if (title == null || title.isEmpty) {
      return null;
    }

    final number = rawNumber ??
        _extractPatentNumber(title) ??
        'CUSTOM-${index + 1}';
    final rawId = _firstNonEmpty(item, const <String>['id']) ?? number;
    final resolvedSourceUrl = _resolveHttpUrl(requestUri, rawUrl) ??
        (rawUrl != null && rawUrl.startsWith('http') ? rawUrl : null) ??
        requestUri.toString();

    final rawPdfUrl = _firstNonEmpty(item, const <String>[
      'pdfUrl',
      'pdf_url',
      'pdf',
    ]);
    final pdfUrl = _resolveHttpUrl(requestUri, rawPdfUrl);

    final abstractText = _firstNonEmpty(item, const <String>[
      'abstract',
      'abstractText',
      'abstract_text',
      'summary',
      'description',
      'snippet',
    ]);

    final rawCountry = _firstNonEmpty(item, const <String>[
      'country',
      'country_code',
      'countryCode',
      'jurisdiction',
    ]);
    final country = (rawCountry != null && rawCountry.isNotEmpty)
        ? rawCountry.toUpperCase()
        : (_inferCountryFromNumber(number) ?? 'WO');

    final rawLanguage = _firstNonEmpty(item, const <String>[
      'language',
      'lang',
    ]);
    final language = (rawLanguage != null && rawLanguage.isNotEmpty)
        ? rawLanguage.toLowerCase()
        : _detectLanguage('$title ${abstractText ?? ''}');

    final pubDate = _parseDate(
      item['pubDate'] ??
          item['pub_date'] ??
          item['publication_date'] ??
          item['publishedDate'] ??
          item['published_at'] ??
          item['date'] ??
          item['publication_year'] ??
          item['year'],
    );
    final filingDate = _parseDate(
      item['filingDate'] ?? item['filing_date'] ?? item['application_date'],
    );

    final applicants = _extractNameList(
      item['applicants'] ?? item['assignees'] ?? item['assignee'],
    );
    final inventors = _extractNameList(
      item['inventors'] ?? item['authors'] ?? item['author'] ?? item['inventor'],
    );
    final ipc = _extractStringList(
      item['ipc'] ?? item['ipc_codes'] ?? item['ipcCodes'],
    );
    final cpc = _extractStringList(
      item['cpc'] ?? item['cpc_codes'] ?? item['cpcCodes'],
    );
    final statusRaw = _firstNonEmpty(item, const <String>['status', 'statusRaw']);

    return Patent(
      id: '$id:$rawId',
      source: id,
      number: number,
      country: country,
      kind: _firstNonEmpty(item, const <String>['kind', 'type']),
      title: _cleanText(title),
      abstract: abstractText == null ? null : _cleanText(abstractText),
      language: language,
      status: PatentStatus.fromString(statusRaw),
      statusRaw: statusRaw,
      filingDate: filingDate,
      pubDate: pubDate,
      applicants: applicants,
      inventors: inventors,
      ipc: ipc,
      cpc: cpc,
      pdfUrl: pdfUrl,
      sourceUrl: resolvedSourceUrl,
    );
  }

  static List<dynamic>? _extractJsonArray(Object? decoded) {
    if (decoded is List<dynamic>) {
      return decoded;
    }
    if (decoded is! Map) {
      return null;
    }
    final map = Map<String, dynamic>.from(decoded);
    const arrayKeys = <String>[
      'items',
      'results',
      'hits',
      'works',
      'docs',
      'patents',
    ];
    for (final key in arrayKeys) {
      final value = map[key];
      if (value is List<dynamic>) {
        return value;
      }
      if (key == 'hits' && value is Map && value['hits'] is List<dynamic>) {
        return value['hits'] as List<dynamic>;
      }
    }
    for (final containerKey in const <String>['data', 'response']) {
      final nested = map[containerKey];
      if (nested is Map) {
        final found = _extractJsonArray(nested);
        if (found != null) return found;
      }
    }
    return null;
  }

  static int? _extractTotalCount(Object? decoded) {
    if (decoded is! Map) return null;
    final map = Map<String, dynamic>.from(decoded);
    for (final key in const <String>[
      'totalCount',
      'total_count',
      'total',
      'count',
      'numFound',
    ]) {
      final value = map[key];
      if (value is num) return value.toInt();
      if (value is Map && value['value'] is num) {
        return (value['value'] as num).toInt();
      }
    }
    final meta = map['meta'];
    if (meta is Map) {
      for (final key in const <String>['count', 'total', 'totalCount']) {
        final value = meta[key];
        if (value is num) return value.toInt();
      }
    }
    final hits = map['hits'];
    if (hits is Map) {
      final total = hits['total'];
      if (total is num) return total.toInt();
      if (total is Map && total['value'] is num) {
        return (total['value'] as num).toInt();
      }
    }
    return null;
  }

  static bool? _extractHasMore(Object? decoded) {
    if (decoded is! Map) return null;
    final raw = decoded['hasMore'] ?? decoded['has_more'];
    return raw is bool ? raw : null;
  }

  static String? _extractTitle(String html) {
    final match = _titleTagPattern.firstMatch(html);
    if (match == null) return null;
    final cleaned = _cleanText(match.group(1) ?? '');
    return cleaned.isEmpty ? null : cleaned;
  }

  static String? _extractMetaDescription(String html) {
    for (final match in _metaTagPattern.allMatches(html)) {
      final attrs = match.group(1) ?? '';
      final name = _extractAttribute(attrs, 'name').toLowerCase();
      final property = _extractAttribute(attrs, 'property').toLowerCase();
      if (name == 'description' || property == 'og:description') {
        final content = _cleanText(_extractAttribute(attrs, 'content'));
        if (content.isNotEmpty) {
          return content;
        }
      }
    }
    return null;
  }

  static String _extractAttribute(String attrs, String name) {
    final pattern = RegExp(
      '\\b${RegExp.escape(name)}\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))',
      caseSensitive: false,
      dotAll: true,
    );
    final match = pattern.firstMatch(attrs);
    if (match == null) return '';
    return _decodeEntities(
      match.group(1) ?? match.group(2) ?? match.group(3) ?? '',
    ).trim();
  }

  static String? _resolveHttpUrl(Uri baseUri, String? rawHref) {
    if (rawHref == null) return null;
    final trimmed = rawHref.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      return null;
    }
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('javascript:') ||
        lower.startsWith('mailto:') ||
        lower.startsWith('tel:') ||
        lower.startsWith('data:')) {
      return null;
    }
    try {
      final resolved = baseUri.resolve(trimmed);
      if (resolved.scheme != 'http' && resolved.scheme != 'https') {
        return null;
      }
      return resolved.toString();
    } on FormatException {
      return null;
    }
  }

  static String _cleanText(String raw) {
    final withoutTags = raw.replaceAll(_htmlTagPattern, ' ');
    final decoded = _decodeEntities(withoutTags);
    return decoded.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String _decodeEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1)!);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    }).replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1)!, radix: 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    });
  }

  static String? _extractPatentNumber(String text) {
    final match = _patentNumberPattern.firstMatch(text.toUpperCase());
    return match?.group(1);
  }

  static String? _inferCountryFromNumber(String number) {
    final match = RegExp(r'^([A-Z]{2})\d').firstMatch(number.toUpperCase());
    return match?.group(1);
  }

  static String _detectLanguage(String text) {
    return _cyrillicPattern.hasMatch(text) ? 'ru' : 'en';
  }

  static String? _firstNonEmpty(
    Map<String, dynamic> map,
    List<String> keys,
  ) {
    for (final key in keys) {
      final value = map[key];
      if (value is String) {
        final trimmed = value.trim();
        if (trimmed.isNotEmpty) return trimmed;
      } else if (value is num) {
        return value.toString();
      }
    }
    return null;
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw == null) return null;
    if (raw is int) {
      if (raw >= 1800 && raw <= 2200) {
        return DateTime.utc(raw);
      }
      return null;
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final dateOnlyMatch =
          RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
      if (dateOnlyMatch != null) {
        return DateTime.utc(
          int.parse(dateOnlyMatch.group(1)!),
          int.parse(dateOnlyMatch.group(2)!),
          int.parse(dateOnlyMatch.group(3)!),
        );
      }
      final parsed = DateTime.tryParse(trimmed);
      if (parsed != null) return parsed.isUtc ? parsed : parsed.toUtc();
      final year = int.tryParse(trimmed);
      if (year != null && year >= 1800 && year <= 2200) {
        return DateTime.utc(year);
      }
    }
    return null;
  }

  static List<String> _extractNameList(Object? raw) {
    if (raw == null) return const <String>[];
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty
          ? const <String>[]
          : List<String>.unmodifiable(<String>[trimmed]);
    }
    if (raw is List) {
      final result = <String>[];
      for (final entry in raw) {
        if (entry is String && entry.trim().isNotEmpty) {
          result.add(entry.trim());
        } else if (entry is Map) {
          final map = Map<String, dynamic>.from(entry);
          final name = _firstNonEmpty(
            map,
            const <String>['name', 'display_name', 'fullName'],
          );
          if (name != null) result.add(name);
        }
      }
      return List<String>.unmodifiable(result);
    }
    return const <String>[];
  }

  static List<String> _extractStringList(Object? raw) {
    if (raw == null) return const <String>[];
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty
          ? const <String>[]
          : List<String>.unmodifiable(<String>[trimmed]);
    }
    if (raw is List) {
      return List<String>.unmodifiable(
        raw
            .whereType<Object>()
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
      );
    }
    return const <String>[];
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw ProviderCancelledException.forProvider(providerId: id);
    }
  }
}

class _HtmlCandidate {
  const _HtmlCandidate({
    required this.title,
    required this.url,
    this.snippet,
  });

  final String title;
  final String url;
  final String? snippet;
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
