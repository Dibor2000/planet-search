import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';
import 'status_normalizer.dart';

/// USPTO provider combining PatentsView API v1 (search, CPC/IPC, citations)
/// and USPTO Open Data Portal (ODP) v1 (live prosecution status & File Wrapper PDFs).
class UsptoPatentProvider implements PatentProvider {
  UsptoPatentProvider({
    String? patentsViewApiKey,
    String? odpApiKey,
    String? apiKey,
    ResilientHttpClient? patentsViewClient,
    ResilientHttpClient? odpClient,
    http.Client? rawClient,
    this.patentsViewBaseUrl = 'https://search.patentsview.org/api/v1/patent/',
    this.odpBaseUrl = 'https://api.uspto.gov/api/v1',
    AppLogger? logger,
  })  : patentsViewApiKey = patentsViewApiKey ?? apiKey,
        odpApiKey = odpApiKey ?? apiKey,
        _logger = logger ?? AppLogger('UsptoPatentProvider'),
        _patentsViewHttp = patentsViewClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: RateLimiter(
                maxRequests: 45,
                perDuration: const Duration(minutes: 1),
                maxConcurrent: 4,
                providerId: providerId,
              ),
              providerId: providerId,
            ),
        _odpHttp = odpClient ??
            ResilientHttpClient(
              client: rawClient,
              // USPTO ODP strictly allows only 1 active concurrent request per API key.
              rateLimiter: RateLimiter(
                maxRequests: 60,
                perDuration: const Duration(minutes: 1),
                maxConcurrent: 1,
                providerId: providerId,
              ),
              providerId: providerId,
            ),
        _ownsPatentsViewHttp = patentsViewClient == null,
        _ownsOdpHttp = odpClient == null;

  static const String providerId = 'uspto';

  final String? patentsViewApiKey;
  final String? odpApiKey;
  final String patentsViewBaseUrl;
  final String odpBaseUrl;
  final AppLogger _logger;
  final ResilientHttpClient _patentsViewHttp;
  final ResilientHttpClient _odpHttp;
  final bool _ownsPatentsViewHttp;
  final bool _ownsOdpHttp;

  @override
  String get id => providerId;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsImages: false,
        supportsPdf: true,
        supportsLegalStatus: true,
        supportsFamily: false,
        supportedCountries: <String>['US'],
      );

  /// Normalizes a US patent number (e.g. `US11625641B2`, `US 11,625,641 B2`)
  /// into its bare numeric ID (`11625641`), or returns `null` if not a US number.
  static String? tryExtractUsPatentNumber(String raw) {
    final cleaned = raw.trim().toUpperCase().replaceAll(RegExp(r'[\s,\-/]+'), '');
    final match = RegExp(r'^(?:US)?(\d{5,11})([A-Z]\d?)?$').firstMatch(cleaned);
    return match?.group(1);
  }

  /// Builds a PatentsView API v1 JSON DSL payload for [query].
  static Map<String, dynamic> buildPatentsViewPayload(SearchQuery query) {
    final conditions = <Map<String, dynamic>>[];
    final trimmed = query.query.trim();

    if (trimmed.isNotEmpty) {
      final usNumber = tryExtractUsPatentNumber(trimmed);
      if (usNumber != null) {
        conditions.add(<String, dynamic>{
          '_eq': <String, dynamic>{'patent_id': usNumber},
        });
      } else {
        final isQuoted = trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length > 2;
        final textQuery = isQuoted ? trimmed.substring(1, trimmed.length - 1) : trimmed;
        final textOp = isQuoted ? '_text_phrase' : '_text_all';
        conditions.add(<String, dynamic>{
          '_or': <Map<String, dynamic>>[
            <String, dynamic>{
              textOp: <String, dynamic>{'patent_title': textQuery},
            },
            <String, dynamic>{
              textOp: <String, dynamic>{'patent_abstract': textQuery},
            },
          ],
        });
      }
    }

    if (query.ipcCodes.isNotEmpty) {
      final codeConditions = <Map<String, dynamic>>[];
      for (final code in query.ipcCodes) {
        final normalized = code.trim().toUpperCase();
        if (normalized.isEmpty) continue;
        codeConditions.add(<String, dynamic>{
          '_or': <Map<String, dynamic>>[
            <String, dynamic>{
              '_begins': <String, dynamic>{'cpc_current.cpc_group_id': normalized},
            },
            <String, dynamic>{
              '_begins': <String, dynamic>{'cpc_current.cpc_subclass_id': normalized},
            },
            <String, dynamic>{
              '_begins': <String, dynamic>{'ipcr.ipc_subclass': normalized},
            },
          ],
        });
      }
      if (codeConditions.length == 1) {
        conditions.add(codeConditions.first);
      } else if (codeConditions.length > 1) {
        conditions.add(<String, dynamic>{'_or': codeConditions});
      }
    }

    if (query.dateFrom != null) {
      conditions.add(<String, dynamic>{
        '_gte': <String, dynamic>{'patent_date': _formatDate(query.dateFrom!)},
      });
    }
    if (query.dateTo != null) {
      conditions.add(<String, dynamic>{
        '_lte': <String, dynamic>{'patent_date': _formatDate(query.dateTo!)},
      });
    }

    final Map<String, dynamic> qObject;
    if (conditions.isEmpty) {
      qObject = <String, dynamic>{
        '_gte': <String, dynamic>{'patent_date': '1976-01-01'},
      };
    } else if (conditions.length == 1) {
      qObject = conditions.first;
    } else {
      qObject = <String, dynamic>{'_and': conditions};
    }

    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 100);
    return <String, dynamic>{
      'q': qObject,
      'f': <String>[
        'patent_id',
        'patent_title',
        'patent_abstract',
        'patent_date',
        'patent_type',
        'application.filing_date',
        'inventors.inventor_name_first',
        'inventors.inventor_name_last',
        'assignees.assignee_organization',
        'cpc_current',
        'ipcr',
        'us_patent_citations',
        'foreign_citations',
      ],
      'o': <String, dynamic>{
        'size': pageSize,
        'offset': (page - 1) * pageSize,
      },
    };
  }

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    // USPTO only covers US documents; return empty early for non-US filters.
    if (query.countries.isNotEmpty &&
        !query.countries.any((c) => c.trim().toUpperCase() == 'US')) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: query.page,
        pageSize: query.pageSize,
        hasMore: false,
      );
    }

    final key = patentsViewApiKey;
    if (key == null || key.trim().isEmpty) {
      throw const ProviderAuthException(
        'PatentsView API key is required for USPTO search',
        providerId: providerId,
      );
    }

    final payload = buildPatentsViewPayload(query);
    final response = await _patentsViewHttp.post(
      Uri.parse(patentsViewBaseUrl),
      headers: <String, String>{
        'X-Api-Key': key,
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode(payload),
      cancelToken: cancelToken,
    );

    if (response.statusCode == 404) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: query.page,
        pageSize: query.pageSize,
        hasMore: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'PatentsView search failed with HTTP ${response.statusCode}: ${utf8.decode(response.bodyBytes, allowMalformed: true)}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parsePatentsViewSearchResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
      page: query.page < 1 ? 1 : query.page,
      pageSize: query.pageSize.clamp(1, 100),
    );
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final hasPvKey = patentsViewApiKey != null && patentsViewApiKey!.trim().isNotEmpty;
    final hasOdpKey = odpApiKey != null && odpApiKey!.trim().isNotEmpty;
    if (!hasPvKey && !hasOdpKey) {
      throw const ProviderAuthException(
        'At least one USPTO API key (PatentsView or ODP) is required',
        providerId: providerId,
      );
    }

    final bareNumber =
        tryExtractUsPatentNumber(publicationNumber) ?? publicationNumber.trim();

    Patent? pvPatent;
    Patent? odpPatent;

    if (hasPvKey) {
      try {
        final searchResult = await search(
          SearchQuery(query: bareNumber, page: 1, pageSize: 1),
          cancelToken: cancelToken,
        );
        if (searchResult.items.isNotEmpty) {
          pvPatent = searchResult.items.first;
        }
      } on ProviderCancelledException {
        rethrow;
      } catch (error) {
        if (!hasOdpKey) rethrow;
        _logger.warning('PatentsView details lookup failed; falling back to ODP: $error');
      }
    }

    if (hasOdpKey) {
      try {
        odpPatent = await _fetchOdpDetails(
          bareNumber,
          cancelToken: cancelToken,
        );
      } on ProviderCancelledException {
        rethrow;
      } catch (error) {
        if (pvPatent == null) rethrow;
        _logger.warning('USPTO ODP details lookup failed; returning PatentsView data: $error');
      }
    }

    if (pvPatent == null) return odpPatent;
    if (odpPatent == null) return pvPatent;

    return pvPatent.copyWith(
      status: odpPatent.status != PatentStatus.unknown
          ? odpPatent.status
          : pvPatent.status,
      statusRaw: odpPatent.statusRaw ?? pvPatent.statusRaw,
      filingDate: odpPatent.filingDate ?? pvPatent.filingDate,
      pubDate: pvPatent.pubDate ?? odpPatent.pubDate,
      applicants: pvPatent.applicants.isNotEmpty
          ? pvPatent.applicants
          : odpPatent.applicants,
      inventors: pvPatent.inventors.isNotEmpty
          ? pvPatent.inventors
          : odpPatent.inventors,
      cpc: pvPatent.cpc.isNotEmpty ? pvPatent.cpc : odpPatent.cpc,
      pdfUrl: odpPatent.pdfUrl ?? pvPatent.pdfUrl,
      sourceUrl: odpPatent.sourceUrl ?? pvPatent.sourceUrl,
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
    final key = odpApiKey;
    if (key == null || key.trim().isEmpty) {
      throw const ProviderAuthException(
        'USPTO ODP API key is required for File Wrapper PDF lookup',
        providerId: providerId,
      );
    }
    final bareNumber =
        tryExtractUsPatentNumber(publicationNumber) ?? publicationNumber.trim();
    final patent = await _fetchOdpDetails(bareNumber, cancelToken: cancelToken);
    return patent?.pdfUrl;
  }

  /// Parses a PatentsView API v1 JSON search response into [SearchResult].
  SearchResult parsePatentsViewSearchResponse(
    String jsonBody, {
    int page = 1,
    int pageSize = 25,
  }) {
    final decoded = jsonDecode(jsonBody) as Map<String, dynamic>;
    if (decoded['error'] == true) {
      throw ProviderException(
        'PatentsView returned an error payload: $jsonBody',
        providerId: providerId,
      );
    }

    final totalHits = (decoded['total_hits'] as num?)?.toInt() ?? 0;
    final rawPatents = decoded['patents'] as List<dynamic>? ?? const <dynamic>[];
    final items = rawPatents
        .whereType<Map<String, dynamic>>()
        .map(_parsePatentsViewItem)
        .toList(growable: false);

    final effectiveTotal = totalHits > 0 ? totalHits : items.length;
    final fetchedUpTo = (page - 1) * pageSize + items.length;
    return SearchResult(
      items: items,
      totalCount: effectiveTotal,
      page: page,
      pageSize: pageSize,
      hasMore: effectiveTotal > fetchedUpTo,
    );
  }

  /// Parses a USPTO ODP v1 `/patent/applications/search` JSON payload into [Patent].
  Patent? parseOdpDetailsResponse(String jsonBody) {
    final decoded = jsonDecode(jsonBody) as Map<String, dynamic>;
    final bag =
        decoded['patentFileWrapperDataBag'] as List<dynamic>? ?? const <dynamic>[];
    if (bag.isEmpty) {
      return null;
    }
    final item = bag.first as Map<String, dynamic>;
    final appNumber = item['applicationNumberText']?.toString().trim();
    final patentNumber = item['patentNumber']?.toString().trim();
    final meta = item['applicationMetaData'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final title = (meta['inventionTitle'] as String?)?.trim() ??
        (patentNumber != null && patentNumber.isNotEmpty
            ? 'US$patentNumber'
            : (appNumber ?? 'US Patent'));

    final statusRaw =
        (meta['applicationStatusDescriptionText'] as String?)?.trim();
    final status = PatentStatusNormalizer.normalize(statusRaw);

    final filingDate = _parseDate(
      item['filingDate'] as String? ?? meta['filingDate'] as String?,
    );
    final grantDate = _parseDate(
      item['grantDate'] as String? ?? meta['grantDate'] as String?,
    );

    final applicants = _extractOdpNames(
      item['applicantBag'] as List<dynamic>?,
      const <String>['applicantName', 'applicantNameText', 'name'],
    );
    final inventors = _extractOdpNames(
      item['inventorBag'] as List<dynamic>?,
      const <String>['inventorName', 'inventorNameText', 'name'],
    );
    final cpc = (item['cpcClassificationBag'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false) ??
        const <String>[];

    final pdfUrl = _extractOdpPdfUrl(item, appNumber);
    final number = (patentNumber != null && patentNumber.isNotEmpty)
        ? 'US$patentNumber'
        : 'US${appNumber ?? ''}';
    final sourceUrl = (patentNumber != null && patentNumber.isNotEmpty)
        ? 'https://ppubs.uspto.gov/pubwebapp/external.html?q=($patentNumber).pn.'
        : (appNumber != null && appNumber.isNotEmpty
            ? 'https://patentcenter.uspto.gov/applications/$appNumber'
            : null);

    return Patent(
      id: '$providerId:$number',
      source: providerId,
      number: number,
      country: 'US',
      title: title,
      language: 'en',
      status: status,
      statusRaw: statusRaw,
      filingDate: filingDate,
      pubDate: grantDate,
      applicants: applicants,
      inventors: inventors,
      cpc: cpc,
      pdfUrl: pdfUrl,
      sourceUrl: sourceUrl,
    );
  }

  Future<Patent?> _fetchOdpDetails(
    String bareNumber, {
    CancellationToken? cancelToken,
  }) async {
    final key = odpApiKey!;
    final queryExpr = bareNumber.length >= 8 && !bareNumber.startsWith('1')
        ? 'patentNumber:$bareNumber'
        : 'patentNumber:$bareNumber OR applicationNumberText:$bareNumber';
    final uri = Uri.parse('$odpBaseUrl/patent/applications/search').replace(
      queryParameters: <String, String>{
        'q': queryExpr,
        'limit': '1',
        'offset': '0',
      },
    );

    final response = await _odpHttp.get(
      uri,
      headers: <String, String>{
        'x-api-key': key,
        'Accept': 'application/json',
      },
      cancelToken: cancelToken,
    );

    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'USPTO ODP request failed with HTTP ${response.statusCode}: ${utf8.decode(response.bodyBytes, allowMalformed: true)}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parseOdpDetailsResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
  }

  Patent _parsePatentsViewItem(Map<String, dynamic> item) {
    final patentId = item['patent_id']?.toString().trim() ?? '';
    final fullNumber = patentId.startsWith('US') ? patentId : 'US$patentId';
    final title = (item['patent_title'] as String?)?.trim() ?? fullNumber;
    final abstractText = (item['patent_abstract'] as String?)?.trim();
    final pubDate = _parseDate(item['patent_date'] as String?);

    DateTime? filingDate;
    final rawApp = item['application'];
    if (rawApp is Map<String, dynamic>) {
      filingDate = _parseDate(rawApp['filing_date'] as String?);
    } else if (rawApp is List && rawApp.isNotEmpty && rawApp.first is Map) {
      filingDate = _parseDate((rawApp.first as Map)['filing_date'] as String?);
    }

    final inventors = <String>[];
    final rawInventors = item['inventors'] as List<dynamic>? ?? const <dynamic>[];
    for (final inv in rawInventors) {
      if (inv is! Map<String, dynamic>) continue;
      final first = (inv['inventor_name_first'] as String?)?.trim() ?? '';
      final last = (inv['inventor_name_last'] as String?)?.trim() ?? '';
      final combined = [first, last].where((p) => p.isNotEmpty).join(' ');
      if (combined.isNotEmpty && !inventors.contains(combined)) {
        inventors.add(combined);
      }
    }

    final applicants = <String>[];
    final rawAssignees = item['assignees'] as List<dynamic>? ?? const <dynamic>[];
    for (final assignee in rawAssignees) {
      if (assignee is! Map<String, dynamic>) continue;
      final org = (assignee['assignee_organization'] as String?)?.trim() ?? '';
      if (org.isNotEmpty && !applicants.contains(org)) {
        applicants.add(org);
      }
    }

    final cpc = <String>[];
    final rawCpc = item['cpc_current'] as List<dynamic>? ?? const <dynamic>[];
    for (final entry in rawCpc) {
      if (entry is! Map<String, dynamic>) continue;
      final code = ((entry['cpc_group_id'] as String?) ??
              (entry['cpc_subclass_id'] as String?))
          ?.trim();
      if (code != null && code.isNotEmpty && !cpc.contains(code)) {
        cpc.add(code);
      }
    }

    final ipc = <String>[];
    final rawIpc = item['ipcr'] as List<dynamic>? ?? const <dynamic>[];
    for (final entry in rawIpc) {
      if (entry is! Map<String, dynamic>) continue;
      final direct = (entry['ipc_group'] as String?)?.trim();
      final section = (entry['ipc_section'] as String?)?.trim() ?? '';
      final cls = (entry['ipc_class'] as String?)?.trim() ?? '';
      final subclass = (entry['ipc_subclass'] as String?)?.trim() ?? '';
      final mainGroup = (entry['ipc_main_group'] as String?)?.trim() ?? '';
      final subgroup = (entry['ipc_subgroup'] as String?)?.trim() ?? '';
      final built = direct?.isNotEmpty == true
          ? direct!
          : (section.isNotEmpty
              ? '$section$cls$subclass ${mainGroup.isNotEmpty && subgroup.isNotEmpty ? '$mainGroup/$subgroup' : ''}'
                  .trim()
              : '');
      if (built.isNotEmpty && !ipc.contains(built)) {
        ipc.add(built);
      }
    }

    final citations = <PatentCitation>[];
    final usCites =
        item['us_patent_citations'] as List<dynamic>? ?? const <dynamic>[];
    for (final cite in usCites) {
      if (cite is! Map<String, dynamic>) continue;
      final num = cite['citation_patent_id']?.toString().trim();
      citations.add(
        PatentCitation(
          number: num != null && num.isNotEmpty ? 'US$num' : null,
          title: (cite['citation_patent_title'] as String?)?.trim(),
          category: (cite['citation_category'] as String?)?.trim(),
          isNpl: false,
        ),
      );
    }
    final foreignCites =
        item['foreign_citations'] as List<dynamic>? ?? const <dynamic>[];
    for (final cite in foreignCites) {
      if (cite is! Map<String, dynamic>) continue;
      final country = (cite['citation_country'] as String?)?.trim() ?? '';
      final docNum =
          cite['citation_document_number']?.toString().trim() ?? '';
      final combined = '$country$docNum';
      citations.add(
        PatentCitation(
          number: combined.isNotEmpty ? combined : null,
          category: (cite['citation_category'] as String?)?.trim(),
          isNpl: false,
        ),
      );
    }

    final bareId = patentId.replaceFirst(RegExp(r'^US', caseSensitive: false), '');
    return Patent(
      id: '$providerId:$fullNumber',
      source: providerId,
      number: fullNumber,
      country: 'US',
      title: title,
      abstract: abstractText,
      language: 'en',
      status: PatentStatus.active,
      filingDate: filingDate,
      pubDate: pubDate,
      applicants: List<String>.unmodifiable(applicants),
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(ipc),
      cpc: List<String>.unmodifiable(cpc),
      sourceUrl: 'https://ppubs.uspto.gov/pubwebapp/external.html?q=($bareId).pn.',
      citations: List<PatentCitation>.unmodifiable(citations),
    );
  }

  static List<String> _extractOdpNames(
    List<dynamic>? bag,
    List<String> candidateKeys,
  ) {
    if (bag == null || bag.isEmpty) return const <String>[];
    final names = <String>[];
    for (final entry in bag) {
      if (entry is! Map<String, dynamic>) continue;
      for (final key in candidateKeys) {
        final value = (entry[key] as String?)?.trim();
        if (value != null && value.isNotEmpty) {
          if (!names.contains(value)) names.add(value);
          break;
        }
      }
    }
    return List<String>.unmodifiable(names);
  }

  String? _extractOdpPdfUrl(Map<String, dynamic> item, String? appNumber) {
    final direct = (item['pdfUrl'] as String?)?.trim();
    if (direct != null && direct.isNotEmpty) return direct;

    final documentBag = item['documentBag'] as List<dynamic>? ??
        item['fileWrapperDocumentBag'] as List<dynamic>?;
    if (documentBag != null) {
      for (final doc in documentBag) {
        if (doc is! Map<String, dynamic>) continue;
        final downloadOptions = doc['downloadOptionBag'] as List<dynamic>?;
        if (downloadOptions != null) {
          for (final opt in downloadOptions) {
            if (opt is! Map<String, dynamic>) continue;
            final mime = (opt['mimeTypeIdentifier'] as String?)?.toUpperCase() ?? '';
            final url = (opt['downloadUrl'] as String?)?.trim();
            if (url != null && url.isNotEmpty && (mime.isEmpty || mime == 'PDF')) {
              return url;
            }
          }
        }
        final url = (doc['downloadUrl'] as String?)?.trim();
        if (url != null && url.isNotEmpty) return url;
      }
    }

    if (appNumber != null && appNumber.isNotEmpty) {
      return '$odpBaseUrl/patent/applications/$appNumber/documents';
    }
    return null;
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException.forProvider(providerId: providerId);
    }
  }

  void close() {
    if (_ownsPatentsViewHttp) _patentsViewHttp.close();
    if (_ownsOdpHttp) _odpHttp.close();
  }

  static String _formatDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return DateTime.parse(raw.trim()).toUtc();
    } on FormatException {
      return null;
    }
  }
}
