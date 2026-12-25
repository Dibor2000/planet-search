import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:xml/xml.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';
import 'status_normalizer.dart';

/// Parsed DOCDB publication number components (`EP`, `3910531`, `A1`).
@immutable
class DocdbPublicationNumber {
  const DocdbPublicationNumber({
    required this.country,
    required this.number,
    this.kind,
  });

  final String country;
  final String number;
  final String? kind;

  String get compact => '$country$number${kind ?? ''}';

  String get docdbPath =>
      kind == null || kind!.isEmpty ? '$country.$number' : '$country.$number.$kind';
}

/// EPO Open Patent Services (OPS v3.2) provider with OAuth 2.0 `client_credentials`
/// token caching, CQL query building, and XML normalization.
class EpoOpsPatentProvider implements PatentProvider {
  EpoOpsPatentProvider({
    required this.consumerKey,
    required this.consumerSecret,
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.authUrl = 'https://ops.epo.org/3.2/auth/accesstoken',
    this.restBaseUrl = 'https://ops.epo.org/3.2/rest-services',
    DateTime Function()? now,
    AppLogger? logger,
  })  : _now = now ?? (() => DateTime.now().toUtc()),
        _logger = logger ?? AppLogger('EpoOpsPatentProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 30,
                    perDuration: const Duration(minutes: 1),
                    maxConcurrent: 2,
                    providerId: 'epo_ops',
                  ),
              providerId: 'epo_ops',
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'epo_ops';

  final String consumerKey;
  final String consumerSecret;
  final String authUrl;
  final String restBaseUrl;
  final DateTime Function() _now;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  String? _cachedAccessToken;
  DateTime? _tokenExpiresAt;
  Future<String>? _inFlightTokenFetch;

  @override
  String get id => providerId;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsImages: true,
        supportsPdf: true,
        supportsLegalStatus: true,
        supportsFamily: true,
        supportedCountries: <String>[
          'EP',
          'WO',
          'US',
          'DE',
          'FR',
          'GB',
          'JP',
          'CN',
          'KR',
          'RU',
        ],
      );

  /// Parses a publication number (e.g. `EP3910531A1`, `WO2023101234`, `EP.3910531.A1`)
  /// into DOCDB parts, or returns `null` if it is not a recognizable number.
  static DocdbPublicationNumber? tryParsePublicationNumber(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
    final dotMatch =
        RegExp(r'^([A-Z]{2})\.(\d{4,12})(?:\.([A-Z]\d?))?$').firstMatch(cleaned);
    if (dotMatch != null) {
      return DocdbPublicationNumber(
        country: dotMatch.group(1)!,
        number: dotMatch.group(2)!,
        kind: dotMatch.group(3),
      );
    }

    final compactMatch =
        RegExp(r'^([A-Z]{2})(\d{4,12})([A-Z]\d?)?$').firstMatch(cleaned);
    if (compactMatch == null) {
      return null;
    }
    return DocdbPublicationNumber(
      country: compactMatch.group(1)!,
      number: compactMatch.group(2)!,
      kind: compactMatch.group(3),
    );
  }

  /// Builds an EPO OPS CQL query string from a normalized [SearchQuery].
  static String buildCqlQuery(SearchQuery query) {
    final clauses = <String>[];
    final trimmed = query.query.trim();

    if (trimmed.isNotEmpty) {
      final parsedNumber = tryParsePublicationNumber(trimmed);
      if (parsedNumber != null) {
        clauses.add('pn="${parsedNumber.compact}"');
      } else if (_looksLikeRawCql(trimmed)) {
        clauses.add('($trimmed)');
      } else {
        final escaped = _escapeCql(trimmed);
        clauses.add('ta="$escaped"');
      }
    }

    if (query.countries.isNotEmpty) {
      final countryParts = query.countries
          .map((c) => c.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .map((c) => 'pn="$c"')
          .toList(growable: false);
      if (countryParts.length == 1) {
        clauses.add(countryParts.first);
      } else if (countryParts.length > 1) {
        clauses.add('(${countryParts.join(' or ')})');
      }
    }

    if (query.ipcCodes.isNotEmpty) {
      final codeParts = query.ipcCodes
          .map((c) => c.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .map((c) => '(ic="${_escapeCql(c)}" or cpc="${_escapeCql(c)}")')
          .toList(growable: false);
      if (codeParts.length == 1) {
        clauses.add(codeParts.first);
      } else if (codeParts.length > 1) {
        clauses.add('(${codeParts.join(' or ')})');
      }
    }

    final cpcFilter = query.filters['cpc'];
    if (cpcFilter is String && cpcFilter.trim().isNotEmpty) {
      clauses.add('cpc="${_escapeCql(cpcFilter.trim().toUpperCase())}"');
    }

    final applicantFilter = query.filters['applicant'];
    if (applicantFilter is String && applicantFilter.trim().isNotEmpty) {
      clauses.add('pa="${_escapeCql(applicantFilter.trim())}"');
    }

    final inventorFilter = query.filters['inventor'];
    if (inventorFilter is String && inventorFilter.trim().isNotEmpty) {
      clauses.add('in="${_escapeCql(inventorFilter.trim())}"');
    }

    if (query.dateFrom != null && query.dateTo != null) {
      clauses.add(
        'pd within "${_formatEpoDate(query.dateFrom!)} ${_formatEpoDate(query.dateTo!)}"',
      );
    } else if (query.dateFrom != null) {
      clauses.add('pd>=${_formatEpoDate(query.dateFrom!)}');
    } else if (query.dateTo != null) {
      clauses.add('pd<=${_formatEpoDate(query.dateTo!)}');
    }

    if (clauses.isEmpty) {
      return 'ti="*"';
    }
    return clauses.join(' and ');
  }

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final cql = buildCqlQuery(query);
    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 100);
    final begin = (page - 1) * pageSize + 1;
    final end = begin + pageSize - 1;

    final uri = Uri.parse('$restBaseUrl/published-data/search').replace(
      queryParameters: <String, String>{'q': cql},
    );

    final response = await _authorizedGet(
      uri,
      headers: <String, String>{
        'Accept': 'application/exchange+xml',
        'X-OPS-Range': '$begin-$end',
      },
      cancelToken: cancelToken,
    );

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
        'EPO OPS search failed with HTTP ${response.statusCode}: ${utf8.decode(response.bodyBytes, allowMalformed: true)}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parseSearchResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
      page: page,
      pageSize: pageSize,
    );
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final parsed = tryParsePublicationNumber(publicationNumber);
    final docdbPath = parsed?.docdbPath ?? publicationNumber.trim().toUpperCase();

    final biblioUri = Uri.parse(
      '$restBaseUrl/published-data/publication/docdb/$docdbPath/biblio',
    );
    final biblioResponse = await _authorizedGet(
      biblioUri,
      headers: const <String, String>{'Accept': 'application/exchange+xml'},
      cancelToken: cancelToken,
    );

    if (biblioResponse.statusCode == 404) {
      return null;
    }
    if (biblioResponse.statusCode < 200 || biblioResponse.statusCode >= 300) {
      throw ProviderException(
        'EPO OPS biblio failed with HTTP ${biblioResponse.statusCode}',
        providerId: providerId,
        statusCode: biblioResponse.statusCode,
      );
    }

    var patent = parseBiblioResponse(
      utf8.decode(biblioResponse.bodyBytes, allowMalformed: true),
    );
    if (patent == null) {
      return null;
    }

    final needsAbstract = patent.abstract == null || patent.abstract!.isEmpty;
    final futures = <Future<void>>[
      if (needsAbstract)
        _fetchOptionalText(
          '$restBaseUrl/published-data/publication/docdb/$docdbPath/abstract',
          cancelToken: cancelToken,
        ).then((xml) {
          if (xml != null) {
            final abs = parseAbstractResponse(xml);
            if (abs != null && abs.isNotEmpty) {
              patent = patent!.copyWith(abstract: abs);
            }
          }
        }),
      _fetchOptionalText(
        '$restBaseUrl/published-data/publication/docdb/$docdbPath/claims',
        cancelToken: cancelToken,
      ).then((xml) {
        if (xml != null) {
          final claims = parseClaimsResponse(xml);
          if (claims != null && claims.isNotEmpty) {
            patent = patent!.copyWith(claims: claims);
          }
        }
      }),
      _fetchOptionalText(
        '$restBaseUrl/legal/publication/docdb/$docdbPath',
        cancelToken: cancelToken,
      ).then((xml) {
        if (xml != null) {
          final legal = parseLegalResponse(xml);
          if (legal != null) {
            patent = patent!.copyWith(
              status: legal.status,
              statusRaw: legal.rawStatus,
            );
          }
        }
      }),
      if (patent!.familyId == null || patent!.familyId!.isEmpty)
        _fetchOptionalText(
          '$restBaseUrl/family/publication/docdb/$docdbPath',
          cancelToken: cancelToken,
        ).then((xml) {
          if (xml != null) {
            final familyId = parseFamilyIdResponse(xml);
            if (familyId != null && familyId.isNotEmpty) {
              patent = patent!.copyWith(familyId: familyId);
            }
          }
        }),
      _fetchOptionalText(
        '$restBaseUrl/published-data/publication/docdb/$docdbPath/images',
        accept: 'application/ops+xml',
        cancelToken: cancelToken,
      ).then((xml) {
        if (xml != null) {
          final parsedImages = parseImagesResponse(xml);
          if (parsedImages.images.isNotEmpty) {
            patent = patent!.copyWith(
              images: parsedImages.images,
              pdfUrl: parsedImages.pdfUrl ?? patent!.pdfUrl,
            );
          } else if (parsedImages.pdfUrl != null) {
            patent = patent!.copyWith(pdfUrl: parsedImages.pdfUrl);
          }
        }
      }),
    ];

    await Future.wait(futures);
    _checkCancelled(cancelToken);
    return patent;
  }

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final parsed = tryParsePublicationNumber(publicationNumber);
    final docdbPath = parsed?.docdbPath ?? publicationNumber.trim().toUpperCase();
    final uri = Uri.parse(
      '$restBaseUrl/published-data/publication/docdb/$docdbPath/images',
    );

    final response = await _authorizedGet(
      uri,
      headers: const <String, String>{'Accept': 'application/ops+xml'},
      cancelToken: cancelToken,
    );

    if (response.statusCode == 404) {
      return const <PatentImage>[];
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'EPO OPS images failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parseImagesResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    ).images;
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final parsed = tryParsePublicationNumber(publicationNumber);
    final docdbPath = parsed?.docdbPath ?? publicationNumber.trim().toUpperCase();
    final uri = Uri.parse(
      '$restBaseUrl/published-data/publication/docdb/$docdbPath/images',
    );

    final response = await _authorizedGet(
      uri,
      headers: const <String, String>{'Accept': 'application/ops+xml'},
      cancelToken: cancelToken,
    );

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'EPO OPS PDF lookup failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parseImagesResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    ).pdfUrl;
  }

  /// Parses an EPO OPS `/published-data/search` XML payload.
  SearchResult parseSearchResponse(
    String xmlBody, {
    int page = 1,
    int pageSize = 25,
  }) {
    final doc = XmlDocument.parse(xmlBody);
    final biblioSearch = _findFirstByLocalName(doc.rootElement, 'biblio-search');
    final totalCountAttr = biblioSearch?.getAttribute('total-result-count');
    final totalCount = int.tryParse(totalCountAttr ?? '') ?? 0;

    final exchangeDocs = _findAllByLocalName(
      doc.rootElement,
      'exchange-document',
    );
    final items = exchangeDocs
        .map(_parseExchangeDocument)
        .whereType<Patent>()
        .toList(growable: false);

    final rangeEnd =
        int.tryParse(_findFirstByLocalName(doc.rootElement, 'range')?.getAttribute('end') ?? '') ??
            ((page - 1) * pageSize + items.length);

    return SearchResult(
      items: items,
      totalCount: totalCount > 0 ? totalCount : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: totalCount > rangeEnd,
    );
  }

  /// Parses an EPO OPS `/biblio` XML payload into a [Patent].
  Patent? parseBiblioResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final exchangeDoc = _findFirstByLocalName(doc.rootElement, 'exchange-document');
    if (exchangeDoc == null) {
      return null;
    }
    return _parseExchangeDocument(exchangeDoc);
  }

  /// Parses an EPO OPS `/abstract` XML payload.
  String? parseAbstractResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final abstracts = _findAllByLocalName(doc.rootElement, 'abstract');
    return _pickLocalizedText(abstracts);
  }

  /// Parses an EPO OPS `/claims` XML payload.
  String? parseClaimsResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final claimsSets = _findAllByLocalName(doc.rootElement, 'claims');
    if (claimsSets.isEmpty) {
      return null;
    }

    XmlElement chosen = claimsSets.first;
    for (final set in claimsSets) {
      if ((set.getAttribute('lang') ?? '').toLowerCase() == 'en') {
        chosen = set;
        break;
      }
    }

    final claimTexts = _findAllByLocalName(chosen, 'claim-text')
        .map((e) => e.innerText.trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
    if (claimTexts.isEmpty) {
      final fallback = chosen.innerText.trim();
      return fallback.isEmpty ? null : fallback;
    }
    return claimTexts.join('\n');
  }

  /// Parses an EPO OPS `/family` XML payload to extract the family identifier.
  String? parseFamilyIdResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final member = _findFirstByLocalName(doc.rootElement, 'family-member');
    final familyId = member?.getAttribute('family-id');
    if (familyId != null && familyId.trim().isNotEmpty) {
      return familyId.trim();
    }
    final exchangeDoc = _findFirstByLocalName(doc.rootElement, 'exchange-document');
    final fallback = exchangeDoc?.getAttribute('family-id');
    return fallback != null && fallback.trim().isNotEmpty
        ? fallback.trim()
        : null;
  }

  /// Parses an EPO OPS `/legal` XML payload into normalized status + raw text.
  ({PatentStatus status, String rawStatus})? parseLegalResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final events = _findAllByLocalName(doc.rootElement, 'legal');
    if (events.isEmpty) {
      return null;
    }

    XmlElement latest = events.last;
    DateTime? latestDate;
    for (final event in events) {
      final dateElement = _findFirstByLocalName(event, 'L007EP') ??
          _findFirstByLocalName(event, 'date');
      final parsedDate = _parseYyyyMmDd(dateElement?.innerText);
      if (parsedDate != null &&
          (latestDate == null || !parsedDate.isBefore(latestDate))) {
        latestDate = parsedDate;
        latest = event;
      }
    }

    final code = (latest.getAttribute('code') ?? '').trim();
    final desc = (latest.getAttribute('desc') ?? '').trim();
    final normalizedFromCode = PatentStatusNormalizer.normalize(code);
    final status = normalizedFromCode != PatentStatus.unknown
        ? normalizedFromCode
        : PatentStatusNormalizer.normalize(desc);

    final rawStatus = [
      if (code.isNotEmpty) code,
      if (desc.isNotEmpty) desc,
    ].join(': ');

    return (
      status: status,
      rawStatus: rawStatus.isEmpty ? 'unknown' : rawStatus,
    );
  }

  /// Parses an EPO OPS `/images` XML payload into [PatentImage] items and optional PDF URL.
  ({List<PatentImage> images, String? pdfUrl}) parseImagesResponse(String xmlBody) {
    final doc = XmlDocument.parse(xmlBody);
    final instances = _findAllByLocalName(doc.rootElement, 'document-instance');
    if (instances.isEmpty) {
      return (images: const <PatentImage>[], pdfUrl: null);
    }

    final images = <PatentImage>[];
    String? fullDocPdfUrl;
    String? fallbackPdfUrl;

    for (final instance in instances) {
      final desc = instance.getAttribute('desc')?.trim();
      final link = instance.getAttribute('link')?.trim();
      if (link == null || link.isEmpty) {
        continue;
      }
      final baseLink = link.startsWith('http://') || link.startsWith('https://')
          ? link
          : '$restBaseUrl/${link.startsWith('/') ? link.substring(1) : link}';

      final formats = _findAllByLocalName(instance, 'document-format')
          .map((e) => e.innerText.trim().toLowerCase())
          .toList(growable: false);
      final supportsPdf = formats.any((f) => f.contains('pdf'));
      final mimeType = formats.any((f) => f.contains('png'))
          ? 'image/png'
          : (formats.any((f) => f.contains('tiff')) ? 'image/tiff' : 'image/png');

      final numPages =
          int.tryParse(instance.getAttribute('number-of-pages') ?? '') ?? 1;
      final pageSections = _findAllByLocalName(instance, 'document-section');

      final isDrawingOrClipping = desc == null ||
          desc.toLowerCase().contains('drawing') ||
          desc.toLowerCase().contains('clipping') ||
          desc.toLowerCase().contains('fulldocument');

      if (isDrawingOrClipping) {
        final count = numPages.clamp(1, 50);
        for (var p = 1; p <= count; p++) {
          final sectionName = p <= pageSections.length
              ? pageSections[p - 1].getAttribute('name')
              : null;
          images.add(
            PatentImage(
              url: '$baseLink?Range=$p',
              pageNumber: p,
              description: sectionName ?? desc,
              mimeType: mimeType,
            ),
          );
        }
      }

      if (desc?.toLowerCase() == 'fulldocument' &&
          (supportsPdf || fullDocPdfUrl == null)) {
        fullDocPdfUrl = '$baseLink.pdf';
      } else if (supportsPdf && fallbackPdfUrl == null) {
        fallbackPdfUrl = '$baseLink.pdf';
      }
    }

    return (
      images: List<PatentImage>.unmodifiable(images),
      pdfUrl: fullDocPdfUrl ?? fallbackPdfUrl,
    );
  }

  Patent? _parseExchangeDocument(XmlElement exchangeDoc) {
    final pubDocId = _findDocIdInSection(exchangeDoc, 'publication-reference');
    final country = (pubDocId?.country ?? exchangeDoc.getAttribute('country') ?? '')
        .trim()
        .toUpperCase();
    final docNumber =
        (pubDocId?.docNumber ?? exchangeDoc.getAttribute('doc-number') ?? '')
            .trim();
    final kind = (pubDocId?.kind ?? exchangeDoc.getAttribute('kind'))?.trim();

    if (country.isEmpty || docNumber.isEmpty) {
      return null;
    }

    final fullNumber = '$country$docNumber${kind ?? ''}';
    final familyId = exchangeDoc.getAttribute('family-id')?.trim();

    final titleElements = _findAllByLocalName(exchangeDoc, 'invention-title');
    final chosenTitle = _pickLocalizedElement(titleElements);
    final title = chosenTitle?.innerText.trim() ?? fullNumber;
    final language = chosenTitle?.getAttribute('lang')?.trim().toLowerCase() ?? 'en';

    final abstractElements = _findAllByLocalName(exchangeDoc, 'abstract');
    final abstractText = _pickLocalizedText(abstractElements);

    final appDocId = _findDocIdInSection(exchangeDoc, 'application-reference');
    final prioDocId = _findDocIdInSection(exchangeDoc, 'priority-claim');

    final applicants = _extractPartyNames(exchangeDoc, 'applicant');
    final inventors = _extractPartyNames(exchangeDoc, 'inventor');
    final ipc = _extractIpcCodes(exchangeDoc);
    final cpc = _extractCpcCodes(exchangeDoc);
    final citations = _extractCitations(exchangeDoc);

    final encodedPn = Uri.encodeQueryComponent('pn=$fullNumber');
    final sourceUrl = 'https://worldwide.espacenet.com/patent/search?q=$encodedPn';

    return Patent(
      id: '$providerId:$fullNumber',
      source: providerId,
      number: fullNumber,
      country: country,
      kind: kind,
      title: title,
      abstract: abstractText,
      language: language,
      status: PatentStatus.unknown,
      filingDate: appDocId?.date,
      pubDate: pubDocId?.date,
      priorityDate: prioDocId?.date,
      applicants: applicants,
      inventors: inventors,
      ipc: ipc,
      cpc: cpc,
      sourceUrl: sourceUrl,
      familyId: familyId != null && familyId.isNotEmpty ? familyId : null,
      citations: citations,
    );
  }

  Future<String> _getAccessToken({
    CancellationToken? cancelToken,
    bool forceRefresh = false,
  }) async {
    _checkCancelled(cancelToken);
    if (consumerKey.trim().isEmpty || consumerSecret.trim().isEmpty) {
      throw const ProviderAuthException(
        'EPO OPS consumerKey and consumerSecret are required',
        providerId: providerId,
      );
    }

    if (!forceRefresh &&
        _cachedAccessToken != null &&
        _tokenExpiresAt != null &&
        _now().toUtc().isBefore(_tokenExpiresAt!)) {
      return _cachedAccessToken!;
    }

    if (!forceRefresh && _inFlightTokenFetch != null) {
      return _inFlightTokenFetch!;
    }

    final future = _fetchNewToken(cancelToken: cancelToken);
    _inFlightTokenFetch = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightTokenFetch, future)) {
        _inFlightTokenFetch = null;
      }
    }
  }

  Future<String> _fetchNewToken({CancellationToken? cancelToken}) async {
    final credentials =
        base64Encode(utf8.encode('$consumerKey:$consumerSecret'));
    final response = await _http.post(
      Uri.parse(authUrl),
      headers: <String, String>{
        'Authorization': 'Basic $credentials',
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept': 'application/json',
      },
      body: 'grant_type=client_credentials',
      cancelToken: cancelToken,
    );

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw ProviderAuthException(
        'EPO OPS OAuth token request rejected',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'EPO OPS OAuth token fetch failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    ) as Map<String, dynamic>;
    final token = decoded['access_token'] as String?;
    if (token == null || token.isEmpty) {
      throw const ProviderAuthException(
        'EPO OPS OAuth response missing access_token',
        providerId: providerId,
      );
    }

    final rawExpires = decoded['expires_in'];
    final expiresSeconds = rawExpires is num
        ? rawExpires.toInt()
        : int.tryParse(rawExpires?.toString() ?? '') ?? 1200;
    final safetyMargin = expiresSeconds > 120 ? 60 : (expiresSeconds ~/ 2);
    final effectiveTtl = (expiresSeconds - safetyMargin).clamp(1, 86400);

    _cachedAccessToken = token;
    _tokenExpiresAt = _now().toUtc().add(Duration(seconds: effectiveTtl));
    _logger.fine('Fetched EPO OPS access token valid for ${effectiveTtl}s');
    return token;
  }

  Future<http.Response> _authorizedGet(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    CancellationToken? cancelToken,
  }) async {
    var token = await _getAccessToken(cancelToken: cancelToken);
    try {
      return await _http.get(
        uri,
        headers: <String, String>{
          ...headers,
          'Authorization': 'Bearer $token',
        },
        cancelToken: cancelToken,
      );
    } on ProviderAuthException catch (error) {
      if (error.statusCode != 401) {
        rethrow;
      }
      _cachedAccessToken = null;
      _tokenExpiresAt = null;
      token = await _getAccessToken(
        cancelToken: cancelToken,
        forceRefresh: true,
      );
      return _http.get(
        uri,
        headers: <String, String>{
          ...headers,
          'Authorization': 'Bearer $token',
        },
        cancelToken: cancelToken,
      );
    }
  }

  Future<String?> _fetchOptionalText(
    String url, {
    String accept = 'application/exchange+xml',
    CancellationToken? cancelToken,
  }) async {
    try {
      final response = await _authorizedGet(
        Uri.parse(url),
        headers: <String, String>{'Accept': accept},
        cancelToken: cancelToken,
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return utf8.decode(response.bodyBytes, allowMalformed: true);
      }
      return null;
    } on ProviderCancelledException {
      rethrow;
    } catch (error) {
      _logger.fine('Optional EPO OPS endpoint $url skipped: $error');
      return null;
    }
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

  static bool _looksLikeRawCql(String query) {
    return RegExp(
      r'\b(ti|ta|ab|pa|in|pn|pd|ic|cpc)\s*(=|>=|<=|within|any|all)\b',
      caseSensitive: false,
    ).hasMatch(query);
  }

  static String _escapeCql(String input) {
    return input.replaceAll('"', r'\"');
  }

  static String _formatEpoDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }

  static DateTime? _parseYyyyMmDd(String? raw) {
    if (raw == null) return null;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    final y = int.tryParse(digits.substring(0, 4));
    final m = int.tryParse(digits.substring(4, 6));
    final d = int.tryParse(digits.substring(6, 8));
    if (y == null || m == null || d == null) return null;
    return DateTime.utc(y, m, d);
  }

  static XmlElement? _findFirstByLocalName(XmlNode root, String localName) {
    for (final desc in root.descendants) {
      if (desc is XmlElement && desc.name.local == localName) {
        return desc;
      }
    }
    return null;
  }

  static List<XmlElement> _findAllByLocalName(XmlNode root, String localName) {
    return root.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == localName)
        .toList(growable: false);
  }

  static XmlElement? _pickLocalizedElement(List<XmlElement> elements) {
    if (elements.isEmpty) return null;
    for (final el in elements) {
      if ((el.getAttribute('lang') ?? '').toLowerCase() == 'en') {
        return el;
      }
    }
    return elements.first;
  }

  static String? _pickLocalizedText(List<XmlElement> elements) {
    final chosen = _pickLocalizedElement(elements);
    if (chosen == null) return null;
    final paragraphs = _findAllByLocalName(chosen, 'p')
        .map((p) => p.innerText.trim())
        .where((text) => text.isNotEmpty)
        .toList(growable: false);
    if (paragraphs.isNotEmpty) {
      return paragraphs.join('\n');
    }
    final text = chosen.innerText.trim();
    return text.isEmpty ? null : text;
  }

  static ({String? country, String? docNumber, String? kind, DateTime? date})?
      _findDocIdInSection(XmlElement root, String sectionLocalName) {
    final section = _findFirstByLocalName(root, sectionLocalName);
    if (section == null) return null;
    final docIds = _findAllByLocalName(section, 'document-id');
    if (docIds.isEmpty) return null;

    XmlElement chosen = docIds.first;
    for (final id in docIds) {
      if (id.getAttribute('document-id-type') == 'docdb') {
        chosen = id;
        break;
      }
    }

    return (
      country: _findFirstByLocalName(chosen, 'country')?.innerText.trim(),
      docNumber: _findFirstByLocalName(chosen, 'doc-number')?.innerText.trim(),
      kind: _findFirstByLocalName(chosen, 'kind')?.innerText.trim(),
      date: _parseYyyyMmDd(_findFirstByLocalName(chosen, 'date')?.innerText),
    );
  }

  static List<String> _extractPartyNames(
    XmlElement root,
    String partyLocalName,
  ) {
    final parties = _findAllByLocalName(root, partyLocalName);
    final seen = <String>{};
    final result = <String>[];

    for (final party in parties) {
      final format = party.getAttribute('data-format');
      if (format != null && format != 'epodoc' && format != 'docdb') {
        continue;
      }
      final names = _findAllByLocalName(party, 'name');
      for (final nameEl in names) {
        final name = nameEl.innerText.trim();
        if (name.isNotEmpty && seen.add(name)) {
          result.add(name);
        }
      }
    }

    if (result.isEmpty) {
      for (final party in parties) {
        for (final nameEl in _findAllByLocalName(party, 'name')) {
          final name = nameEl.innerText.trim();
          if (name.isNotEmpty && seen.add(name)) {
            result.add(name);
          }
        }
      }
    }
    return List<String>.unmodifiable(result);
  }

  static List<String> _extractIpcCodes(XmlElement root) {
    final seen = <String>{};
    final codes = <String>[];

    for (final el in _findAllByLocalName(root, 'classification-ipc')) {
      final text = _findFirstByLocalName(el, 'text')?.innerText.trim();
      if (text != null && text.isNotEmpty) {
        final normalized = _normalizeClassification(text);
        if (seen.add(normalized)) codes.add(normalized);
      }
    }

    for (final ipcr in _findAllByLocalName(root, 'classification-ipcr')) {
      final raw = _findFirstByLocalName(ipcr, 'text')?.innerText.trim() ??
          ipcr.innerText.trim();
      if (raw.isNotEmpty) {
        final normalized = _normalizeClassification(raw);
        if (seen.add(normalized)) codes.add(normalized);
      }
    }

    return List<String>.unmodifiable(codes);
  }

  static List<String> _extractCpcCodes(XmlElement root) {
    final seen = <String>{};
    final codes = <String>[];

    for (final el in _findAllByLocalName(root, 'patent-classification')) {
      final scheme = _findFirstByLocalName(el, 'classification-scheme')
          ?.getAttribute('scheme')
          ?.toUpperCase();
      if (scheme != null && scheme != 'CPCI' && scheme != 'CPC') {
        continue;
      }
      final section = _findFirstByLocalName(el, 'section')?.innerText.trim() ?? '';
      final cls = _findFirstByLocalName(el, 'class')?.innerText.trim() ?? '';
      final subclass = _findFirstByLocalName(el, 'subclass')?.innerText.trim() ?? '';
      final mainGroup =
          _findFirstByLocalName(el, 'main-group')?.innerText.trim() ?? '';
      final subgroup = _findFirstByLocalName(el, 'subgroup')?.innerText.trim() ?? '';
      final symbol = _findFirstByLocalName(el, 'symbol')?.innerText.trim() ?? '';

      String code = symbol;
      if (code.isEmpty && section.isNotEmpty) {
        final groupPart = mainGroup.isNotEmpty && subgroup.isNotEmpty
            ? ' $mainGroup/$subgroup'
            : '';
        code = '$section$cls$subclass$groupPart';
      }
      if (code.isNotEmpty) {
        final normalized = _normalizeClassification(code);
        if (seen.add(normalized)) codes.add(normalized);
      }
    }

    return List<String>.unmodifiable(codes);
  }

  static List<PatentCitation> _extractCitations(XmlElement root) {
    final citations = <PatentCitation>[];
    for (final el in _findAllByLocalName(root, 'citation')) {
      final category = _findFirstByLocalName(el, 'category')?.innerText.trim() ??
          el.getAttribute('cited-phase')?.trim();
      final patcit = _findFirstByLocalName(el, 'patcit');
      if (patcit != null) {
        final docId = _findFirstByLocalName(patcit, 'document-id');
        final c = _findFirstByLocalName(docId ?? patcit, 'country')
                ?.innerText
                .trim() ??
            '';
        final n = _findFirstByLocalName(docId ?? patcit, 'doc-number')
                ?.innerText
                .trim() ??
            '';
        final k =
            _findFirstByLocalName(docId ?? patcit, 'kind')?.innerText.trim() ??
                '';
        final number = '$c$n$k';
        final text = _findFirstByLocalName(patcit, 'text')?.innerText.trim();
        citations.add(
          PatentCitation(
            number: number.isNotEmpty ? number : null,
            title: text,
            category: category,
            isNpl: false,
            rawText: text ?? (number.isNotEmpty ? number : null),
          ),
        );
        continue;
      }

      final nplcit = _findFirstByLocalName(el, 'nplcit');
      if (nplcit != null) {
        final text = (_findFirstByLocalName(nplcit, 'text')?.innerText ??
                nplcit.innerText)
            .trim();
        if (text.isNotEmpty) {
          citations.add(
            PatentCitation(
              title: text,
              category: category,
              isNpl: true,
              rawText: text,
            ),
          );
        }
      }
    }
    return List<PatentCitation>.unmodifiable(citations);
  }

  static String _normalizeClassification(String raw) {
    final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    // Strip trailing date tokens like "20060101 A I20051008RMEP" if present in IPCR.
    final match =
        RegExp(r'^([A-H]\d{2}[A-Z]\s*\d+/\d+)').firstMatch(collapsed);
    if (match != null) {
      return match.group(1)!.replaceAll(RegExp(r'\s+'), ' ');
    }
    return collapsed;
  }
}
