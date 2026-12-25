import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';
import 'status_normalizer.dart';

/// Offline Rospatent / FIPS Open Data provider over local CSV and XML dumps.
/// Requires zero API keys and supports keyword and publication number search.
class RospatentOpenDataProvider implements PatentProvider {
  RospatentOpenDataProvider({
    List<Patent> initialPatents = const <Patent>[],
    List<String> dumpPaths = const <String>[],
  }) : _dumpPaths = List<String>.unmodifiable(dumpPaths) {
    for (final patent in initialPatents) {
      _indexPatent(patent);
    }
  }

  factory RospatentOpenDataProvider.fromCsv(String csvContent) {
    final provider = RospatentOpenDataProvider();
    provider.loadFromCsv(csvContent);
    return provider;
  }

  factory RospatentOpenDataProvider.fromXml(String xmlContent) {
    final provider = RospatentOpenDataProvider();
    provider.loadFromXml(xmlContent);
    return provider;
  }

  static const String providerId = 'rospatent_opendata';

  final List<String> _dumpPaths;
  final Map<String, Patent> _byNormalizedNumber = <String, Patent>{};
  final List<Patent> _patents = <Patent>[];
  bool _filesLoaded = false;

  @override
  String get id => providerId;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
        supportsImages: false,
        supportsPdf: false,
        supportsLegalStatus: true,
        supportsFamily: false,
        supportedCountries: <String>['RU'],
      );

  int get recordCount => _patents.length;

  /// Loads CSV or XML records from a local file path.
  Future<int> loadFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw ProviderException(
        'FIPS open data dump file not found: $filePath',
        providerId: providerId,
      );
    }
    final content = await file.readAsString();
    final trimmed = content.trimLeft();
    if (filePath.toLowerCase().endsWith('.xml') || trimmed.startsWith('<')) {
      return loadFromXml(content);
    }
    return loadFromCsv(content);
  }

  /// Parses and indexes a FIPS Open Data CSV string (auto-detecting `;` or `,`).
  int loadFromCsv(String csvContent) {
    final sanitized =
        csvContent.startsWith('\uFEFF') ? csvContent.substring(1) : csvContent;
    final lines = const LineSplitter()
        .convert(sanitized)
        .where((line) => line.trim().isNotEmpty)
        .toList(growable: false);
    if (lines.length < 2) {
      return 0;
    }

    final delimiter = _detectDelimiter(lines.first);
    final headers = _parseCsvRow(lines.first, delimiter)
        .map((h) => h.trim().toLowerCase())
        .toList(growable: false);

    var added = 0;
    for (var i = 1; i < lines.length; i++) {
      final values = _parseCsvRow(lines[i], delimiter);
      if (values.isEmpty) continue;
      final row = <String, String>{};
      for (var c = 0; c < headers.length && c < values.length; c++) {
        row[headers[c]] = values[c].trim();
      }
      final patent = _patentFromCsvRow(row);
      if (patent != null) {
        _indexPatent(patent);
        added++;
      }
    }
    return added;
  }

  /// Parses and indexes a FIPS Open Data XML string.
  int loadFromXml(String xmlContent) {
    final doc = XmlDocument.parse(xmlContent);
    final candidates = <XmlElement>[];
    for (final tag in const <String>['patent', 'document', 'record', 'row']) {
      candidates.addAll(
        doc.rootElement.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local.toLowerCase() == tag),
      );
      if (candidates.isNotEmpty) break;
    }

    var added = 0;
    for (final el in candidates) {
      final patent = _patentFromXmlElement(el);
      if (patent != null) {
        _indexPatent(patent);
        added++;
      }
    }
    return added;
  }

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    await _ensureFilesLoaded(cancelToken);
    _checkCancelled(cancelToken);

    if (query.countries.isNotEmpty &&
        !query.countries.any((c) => c.trim().toUpperCase() == 'RU')) {
      return SearchResult(
        items: const <Patent>[],
        totalCount: 0,
        page: query.page,
        pageSize: query.pageSize,
        hasMore: false,
      );
    }

    final rawQuery = query.query.trim();
    final maybeDigits = _extractDigitsIfPatentNumber(rawQuery);
    final tokens = rawQuery.isEmpty
        ? const <String>[]
        : rawQuery
            .toLowerCase()
            .split(RegExp(r'[\s,;]+'))
            .where((t) => t.isNotEmpty)
            .toList(growable: false);

    final scored = <({Patent patent, double score})>[];
    for (final patent in _patents) {
      if (!_matchesFilters(patent, query)) {
        continue;
      }

      if (rawQuery.isEmpty) {
        scored.add((patent: patent, score: 1.0));
        continue;
      }

      if (maybeDigits != null) {
        final normalizedNum = _normalizeNumber(patent.number);
        final bareNum = _extractCoreDigits(patent.number);
        if (normalizedNum == _normalizeNumber(rawQuery) || bareNum == maybeDigits) {
          scored.add((
            patent: patent.copyWith(
              score: 100.0,
              scoreExplanation: const ScoreExplanation(
                totalScore: 100.0,
                fieldMatches: <String, double>{'number': 100.0},
                summary: 'Exact publication number match',
              ),
            ),
            score: 100.0,
          ));
          continue;
        }
      }

      final score = _scorePatent(patent, tokens);
      if (score != null) {
        scored.add((patent: score.patent, score: score.total));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 200);
    final start = (page - 1) * pageSize;
    final paged = start >= scored.length
        ? const <Patent>[]
        : scored
            .skip(start)
            .take(pageSize)
            .map((e) => e.patent)
            .toList(growable: false);

    return SearchResult(
      items: paged,
      totalCount: scored.length,
      page: page,
      pageSize: pageSize,
      hasMore: start + paged.length < scored.length,
    );
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    await _ensureFilesLoaded(cancelToken);
    _checkCancelled(cancelToken);

    final normalized = _normalizeNumber(publicationNumber);
    final direct = _byNormalizedNumber[normalized];
    if (direct != null) return direct;

    final bareDigits = _extractCoreDigits(publicationNumber);
    if (bareDigits.isEmpty) return null;
    for (final patent in _patents) {
      if (_extractCoreDigits(patent.number) == bareDigits) {
        return patent;
      }
    }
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
    final details = await getDetails(publicationNumber, cancelToken: cancelToken);
    return details?.pdfUrl;
  }

  Future<void> _ensureFilesLoaded(CancellationToken? cancelToken) async {
    if (_filesLoaded) return;
    _filesLoaded = true;
    for (final path in _dumpPaths) {
      _checkCancelled(cancelToken);
      await loadFromFile(path);
    }
  }

  void _indexPatent(Patent patent) {
    final normalized = _normalizeNumber(patent.number);
    final existingIdx = _patents.indexWhere(
      (p) => _normalizeNumber(p.number) == normalized,
    );
    if (existingIdx >= 0) {
      _patents[existingIdx] = patent;
    } else {
      _patents.add(patent);
    }
    _byNormalizedNumber[normalized] = patent;
  }

  bool _matchesFilters(Patent patent, SearchQuery query) {
    if (query.ipcCodes.isNotEmpty) {
      final matchesIpc = query.ipcCodes.any((code) {
        final upper = code.trim().toUpperCase().replaceAll(' ', '');
        return patent.ipc.any(
          (p) => p.toUpperCase().replaceAll(' ', '').startsWith(upper),
        );
      });
      if (!matchesIpc) return false;
    }

    final docDate = patent.pubDate ?? patent.filingDate;
    if (query.dateFrom != null &&
        (docDate == null || docDate.isBefore(query.dateFrom!.toUtc()))) {
      return false;
    }
    if (query.dateTo != null &&
        (docDate == null || docDate.isAfter(query.dateTo!.toUtc()))) {
      return false;
    }
    return true;
  }

  ({Patent patent, double total})? _scorePatent(
    Patent patent,
    List<String> tokens,
  ) {
    final titleLower = patent.title.toLowerCase();
    final abstractLower = (patent.abstract ?? '').toLowerCase();
    final claimsLower = (patent.claims ?? '').toLowerCase();
    final numberLower = patent.number.toLowerCase();
    final partiesLower =
        <String>[...patent.applicants, ...patent.inventors].join(' ').toLowerCase();
    final ipcLower = patent.ipc.join(' ').toLowerCase();

    var titleScore = 0.0;
    var abstractScore = 0.0;
    var claimsScore = 0.0;
    var metaScore = 0.0;

    for (final token in tokens) {
      var matched = false;
      if (titleLower.contains(token)) {
        titleScore += 3.0;
        matched = true;
      }
      if (abstractLower.contains(token)) {
        abstractScore += 2.0;
        matched = true;
      }
      if (claimsLower.contains(token)) {
        claimsScore += 1.5;
        matched = true;
      }
      if (numberLower.contains(token) ||
          partiesLower.contains(token) ||
          ipcLower.contains(token)) {
        metaScore += 1.0;
        matched = true;
      }
      if (!matched) {
        return null;
      }
    }

    final total = titleScore + abstractScore + claimsScore + metaScore;
    final fieldMatches = <String, double>{
      if (titleScore > 0) 'title': titleScore,
      if (abstractScore > 0) 'abstract': abstractScore,
      if (claimsScore > 0) 'claims': claimsScore,
      if (metaScore > 0) 'metadata': metaScore,
    };

    return (
      patent: patent.copyWith(
        score: total,
        scoreExplanation: ScoreExplanation(
          totalScore: total,
          fieldMatches: fieldMatches,
          summary: 'Matched ${tokens.length} keyword(s) in FIPS open data',
        ),
      ),
      total: total,
    );
  }

  Patent? _patentFromCsvRow(Map<String, String> row) {
    final rawNumber = _pickField(row, const <String>[
      'publication_number',
      'registration number',
      'registration_number',
      'patent_number',
      'number',
      'номер патента',
      'номер документа',
      'номер регистрации',
      'номер',
    ]);
    if (rawNumber == null || rawNumber.isEmpty) {
      return null;
    }

    final kind = _pickField(row, const <String>['kind', 'kind_code', 'вид']);
    final cleanNum = rawNumber.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final prefixed = cleanNum.startsWith('RU') ? cleanNum : 'RU$cleanNum';
    final fullNumber = (kind != null &&
            kind.isNotEmpty &&
            !prefixed.endsWith(kind.toUpperCase()))
        ? '$prefixed${kind.toUpperCase()}'
        : prefixed;

    final title = _pickField(row, const <String>[
          'title',
          'invention name',
          'invention_name',
          'название',
          'наименование',
          'название изобретения',
        ]) ??
        fullNumber;

    final abstractText = _pickField(row, const <String>[
      'abstract',
      'реферат',
    ]);
    final claims = _pickField(row, const <String>[
      'claims',
      'формула',
      'формула изобретения',
    ]);
    final applicantsRaw = _pickField(row, const <String>[
      'applicants',
      'patent holders',
      'patent_holders',
      'патентообладатели',
      'правообладатели',
      'заявители',
    ]);
    final inventorsRaw = _pickField(row, const <String>[
      'inventors',
      'authors',
      'авторы',
      'автор',
    ]);
    final ipcRaw = _pickField(row, const <String>[
      'ipc',
      'мпки',
      'мпк',
    ]);

    final pubDate = _parseFlexibleDate(
      _pickField(row, const <String>[
        'publication_date',
        'publication date',
        'pub_date',
        'registration date',
        'дата публикации',
        'дата регистрации',
      ]),
    );
    final filingDate = _parseFlexibleDate(
      _pickField(row, const <String>[
        'filing_date',
        'application date',
        'application_date',
        'дата подачи',
      ]),
    );

    final rawStatus = _pickField(row, const <String>[
      'status',
      'actual',
      'статус',
      'действует',
      'состояние',
    ]);
    final status = _normalizeFipsStatus(rawStatus);

    final sourceUrl = _pickField(row, const <String>[
          'source_url',
          'url',
          'ссылка',
        ]) ??
        'https://searchplatform.rospatent.gov.ru/doc/$fullNumber';

    return Patent(
      id: '$providerId:$fullNumber',
      source: providerId,
      number: fullNumber,
      country: 'RU',
      kind: kind?.toUpperCase(),
      title: title,
      abstract: abstractText,
      claims: claims,
      language: 'ru',
      status: status,
      statusRaw: rawStatus,
      filingDate: filingDate,
      pubDate: pubDate,
      applicants: _splitMultiValue(applicantsRaw),
      inventors: _splitMultiValue(inventorsRaw),
      ipc: _splitMultiValue(ipcRaw),
      sourceUrl: sourceUrl,
    );
  }

  Patent? _patentFromXmlElement(XmlElement element) {
    String? readTag(List<String> names) {
      for (final name in names) {
        for (final desc in element.descendants.whereType<XmlElement>()) {
          if (desc.name.local.toLowerCase() == name) {
            final text = desc.innerText.trim();
            if (text.isNotEmpty) return text;
          }
        }
      }
      return null;
    }

    final rawNumber = readTag(const <String>[
      'publication_number',
      'registration_number',
      'number',
      'doc_number',
    ]);
    if (rawNumber == null) return null;

    final kind = readTag(const <String>['kind', 'kind_code']);
    final cleanNum = rawNumber.toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final prefixed = cleanNum.startsWith('RU') ? cleanNum : 'RU$cleanNum';
    final fullNumber = (kind != null && !prefixed.endsWith(kind.toUpperCase()))
        ? '$prefixed${kind.toUpperCase()}'
        : prefixed;

    final title = readTag(const <String>['title', 'invention_name']) ?? fullNumber;
    final rawStatus = readTag(const <String>['status', 'actual']);

    return Patent(
      id: '$providerId:$fullNumber',
      source: providerId,
      number: fullNumber,
      country: 'RU',
      kind: kind?.toUpperCase(),
      title: title,
      abstract: readTag(const <String>['abstract']),
      claims: readTag(const <String>['claims']),
      language: 'ru',
      status: _normalizeFipsStatus(rawStatus),
      statusRaw: rawStatus,
      filingDate: _parseFlexibleDate(
        readTag(const <String>['filing_date', 'application_date']),
      ),
      pubDate: _parseFlexibleDate(
        readTag(const <String>['publication_date', 'pub_date']),
      ),
      applicants: _splitMultiValue(
        readTag(const <String>['applicants', 'patent_holders']),
      ),
      inventors: _splitMultiValue(
        readTag(const <String>['inventors', 'authors']),
      ),
      ipc: _splitMultiValue(readTag(const <String>['ipc'])),
      sourceUrl: 'https://searchplatform.rospatent.gov.ru/doc/$fullNumber',
    );
  }

  static PatentStatus _normalizeFipsStatus(String? rawStatus) {
    if (rawStatus == null || rawStatus.trim().isEmpty) {
      return PatentStatus.unknown;
    }
    final lower = rawStatus.trim().toLowerCase();
    if (lower == 'true' || lower == '1' || lower == 'да') {
      return PatentStatus.active;
    }
    if (lower == 'false' || lower == '0' || lower == 'нет') {
      return PatentStatus.expired;
    }
    return PatentStatusNormalizer.normalize(rawStatus);
  }

  static String? _pickField(Map<String, String> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.isNotEmpty) {
        return value;
      }
    }
    return null;
  }

  static List<String> _splitMultiValue(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const <String>[];
    }
    return List<String>.unmodifiable(
      raw
          .split(RegExp(r'\s*[;|]\s*'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty),
    );
  }

  static String _detectDelimiter(String headerLine) {
    final semiCount = ';'.allMatches(headerLine).length;
    final commaCount = ','.allMatches(headerLine).length;
    return semiCount >= commaCount ? ';' : ',';
  }

  static List<String> _parseCsvRow(String line, String delimiter) {
    final fields = <String>[];
    final current = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          current.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        fields.add(current.toString());
        current.clear();
      } else {
        current.write(ch);
      }
    }
    fields.add(current.toString());
    return fields;
  }

  static String _normalizeNumber(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
  }

  static String _extractCoreDigits(String raw) {
    final cleaned = _normalizeNumber(raw);
    final match =
        RegExp(r'^(?:RU|SU|EA)?(\d{5,10})(?:[A-Z]\d?)?$').firstMatch(cleaned);
    return match?.group(1) ?? cleaned.replaceAll(RegExp(r'[^0-9]'), '');
  }

  static String? _extractDigitsIfPatentNumber(String raw) {
    final cleaned = _normalizeNumber(raw);
    final match = RegExp(r'^(?:RU)?(\d{5,10})(?:[A-Z]\d?)?$').firstMatch(cleaned);
    return match?.group(1);
  }

  static DateTime? _parseFlexibleDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();

    // YYYY.MM.DD or YYYY-MM-DD or YYYY/MM/DD
    final dotMatch = RegExp(r'^(\d{4})[.\-/](\d{2})[.\-/](\d{2})$').firstMatch(trimmed);
    if (dotMatch != null) {
      return DateTime.utc(
        int.parse(dotMatch.group(1)!),
        int.parse(dotMatch.group(2)!),
        int.parse(dotMatch.group(3)!),
      );
    }

    // DD.MM.YYYY
    final ruMatch = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(trimmed);
    if (ruMatch != null) {
      return DateTime.utc(
        int.parse(ruMatch.group(3)!),
        int.parse(ruMatch.group(2)!),
        int.parse(ruMatch.group(1)!),
      );
    }

    // YYYYMMDD
    final compact = RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(trimmed);
    if (compact != null) {
      return DateTime.utc(
        int.parse(compact.group(1)!),
        int.parse(compact.group(2)!),
        int.parse(compact.group(3)!),
      );
    }

    try {
      return DateTime.parse(trimmed).toUtc();
    } on FormatException {
      return null;
    }
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException.forProvider(providerId: providerId);
    }
  }
}

/// REST/JSON adapter for Rospatent Search Platform
/// (`searchplatform.rospatent.gov.ru/patsearch/v0.2/search` and `/docs/{id}`).
/// Works in RF without a token and optionally attaches a `Bearer` token when configured.
class RospatentApiProvider implements PatentProvider {
  RospatentApiProvider({
    String? accessToken,
    String? bearerToken,
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = 'https://searchplatform.rospatent.gov.ru/patsearch/v0.2',
    AppLogger? logger,
  })  : accessToken = accessToken ?? bearerToken,
        _logger = logger ?? AppLogger('RospatentApiProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 30,
                    perDuration: const Duration(minutes: 1),
                    maxConcurrent: 2,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'rospatent_api';

  final String? accessToken;
  String? get bearerToken => accessToken;
  final String baseUrl;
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
        supportsPdf: false,
        supportsLegalStatus: true,
        supportsFamily: false,
        supportedCountries: <String>[
          'WO',
          'EP',
          'US',
          'RU',
          'CN',
          'JP',
          'KR',
          'DE',
          'EA',
          'SU',
        ],
      );

  /// Builds the JSON request body for `/patsearch/v0.2/search`.
  static Map<String, dynamic> buildSearchPayload(SearchQuery query) {
    final page = query.page < 1 ? 1 : query.page;
    final pageSize = query.pageSize.clamp(1, 100);
    final filter = <String, dynamic>{};

    if (query.countries.isNotEmpty) {
      final countryList = query.countries
          .map((c) => c.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .toList(growable: false);
      if (countryList.isNotEmpty) {
        filter['country'] = <String, dynamic>{'values': countryList};
      }
    }

    if (query.dateFrom != null || query.dateTo != null) {
      final dateFilter = <String, String>{};
      if (query.dateFrom != null) {
        dateFilter['gte'] = _formatCompactDate(query.dateFrom!);
      }
      if (query.dateTo != null) {
        dateFilter['lte'] = _formatCompactDate(query.dateTo!);
      }
      filter['date_published'] = dateFilter;
    }

    if (query.ipcCodes.isNotEmpty) {
      filter['classification_ipc'] = query.ipcCodes
          .map((c) => c.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .toList(growable: false);
    }

    return <String, dynamic>{
      'q': query.query.trim(),
      'limit': pageSize,
      'offset': (page - 1) * pageSize,
      if (filter.isNotEmpty) 'filter': filter,
    };
  }

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    final payload = buildSearchPayload(query);
    final response = await _http.post(
      Uri.parse('$baseUrl/search'),
      headers: _buildHeaders(includeContentType: true),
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
        'Rospatent API search failed with HTTP ${response.statusCode}: ${utf8.decode(response.bodyBytes, allowMalformed: true)}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    return parseSearchResponse(
      utf8.decode(response.bodyBytes, allowMalformed: true),
      page: query.page < 1 ? 1 : query.page,
      pageSize: query.pageSize.clamp(1, 100),
    );
  }

  @override
  Future<Patent?> getDetails(
    String idOrNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);

    var cleanInput = idOrNumber.trim();
    if (cleanInput.startsWith('$providerId:')) {
      cleanInput = cleanInput.substring(providerId.length + 1).trim();
    }
    if (cleanInput.isEmpty) {
      return null;
    }

    // Rospatent doc IDs contain `_` (e.g. `RU2798412C1_20230621`); query `/docs/{id}` directly.
    if (cleanInput.contains('_')) {
      return _fetchDocById(cleanInput, cancelToken: cancelToken);
    }

    // Otherwise search by publication number first to resolve `docId`, then fetch `/docs/{docId}`.
    final normalized =
        cleanInput.toUpperCase().replaceAll(RegExp(r'[\s\-/]+'), '');
    final searchResponse = await _http.post(
      Uri.parse('$baseUrl/search'),
      headers: _buildHeaders(includeContentType: true),
      body: jsonEncode(<String, dynamic>{
        'q': normalized,
        'limit': 5,
        'offset': 0,
      }),
      cancelToken: cancelToken,
    );

    if (searchResponse.statusCode == 404) {
      return null;
    }
    if (searchResponse.statusCode < 200 || searchResponse.statusCode >= 300) {
      throw ProviderException(
        'Rospatent API search failed with HTTP ${searchResponse.statusCode}: ${utf8.decode(searchResponse.bodyBytes, allowMalformed: true)}',
        providerId: providerId,
        statusCode: searchResponse.statusCode,
      );
    }

    final decodedSearch = jsonDecode(
      utf8.decode(searchResponse.bodyBytes, allowMalformed: true),
    ) as Map<String, dynamic>;
    final rawHits =
        decodedSearch['hits'] as List<dynamic>? ?? const <dynamic>[];
    final hitMaps = rawHits.whereType<Map<String, dynamic>>().toList();
    if (hitMaps.isEmpty) {
      return null;
    }

    final matchedHit = _pickBestNumberMatch(hitMaps, normalized);
    final docId = (matchedHit['id'] as String?)?.trim();
    if (docId != null && docId.isNotEmpty) {
      try {
        final detailed = await _fetchDocById(docId, cancelToken: cancelToken);
        if (detailed != null) {
          return detailed;
        }
      } on ProviderCancelledException {
        rethrow;
      } catch (error) {
        _logger.fine(
          'Rospatent docs lookup fallback to search hit for $docId: $error',
        );
      }
    }

    return parseHit(matchedHit);
  }

  Future<Patent?> _fetchDocById(
    String docId, {
    CancellationToken? cancelToken,
  }) async {
    final response = await _http.get(
      Uri.parse('$baseUrl/docs/${Uri.encodeComponent(docId)}'),
      headers: _buildHeaders(),
      cancelToken: cancelToken,
    );
    if (response.statusCode == 404) {
      return null;
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'Rospatent API docs failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }
    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    ) as Map<String, dynamic>;
    return parseHit(decoded);
  }

  @override
  Future<List<PatentImage>> getImages(
    String idOrNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    final details = await getDetails(idOrNumber, cancelToken: cancelToken);
    return details?.images ?? const <PatentImage>[];
  }

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken);
    return null;
  }

  /// Parses a `/patsearch/v0.2/search` JSON response into [SearchResult].
  SearchResult parseSearchResponse(
    String jsonBody, {
    int page = 1,
    int pageSize = 25,
  }) {
    final decoded = jsonDecode(jsonBody) as Map<String, dynamic>;
    final total = (decoded['total'] as num?)?.toInt() ?? 0;
    final rawHits = decoded['hits'] as List<dynamic>? ?? const <dynamic>[];
    final items = rawHits
        .whereType<Map<String, dynamic>>()
        .map(parseHit)
        .toList(growable: false);

    final effectiveTotal = total > 0 ? total : items.length;
    final fetchedUpTo = (page - 1) * pageSize + items.length;
    return SearchResult(
      items: items,
      totalCount: effectiveTotal,
      page: page,
      pageSize: pageSize,
      hasMore: effectiveTotal > fetchedUpTo,
    );
  }

  /// Parses a single Rospatent API hit or `/docs/{id}` object into [Patent].
  Patent parseHit(Map<String, dynamic> hit) {
    final common =
        hit['common'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final rawCountry =
        (common['publishing_office'] as String?)?.trim().toUpperCase();
    final country =
        (rawCountry != null && rawCountry.isNotEmpty) ? rawCountry : 'RU';
    final docNumber = common['document_number']?.toString().trim() ?? '';
    final rawKind = (common['kind'] as String?)?.trim().toUpperCase();
    final kind = (rawKind != null && rawKind.isNotEmpty) ? rawKind : null;
    final docId = (hit['id'] as String?)?.trim();

    final String fullNumber;
    if (docNumber.isNotEmpty) {
      final upperNum = docNumber.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      final withCountry =
          upperNum.startsWith(country) ? upperNum : '$country$upperNum';
      fullNumber = (kind != null && !withCountry.endsWith(kind))
          ? '$withCountry$kind'
          : withCountry;
    } else if (docId != null && docId.isNotEmpty) {
      fullNumber = docId.contains('_') ? docId.split('_').first : docId;
    } else {
      fullNumber = country;
    }

    final biblio =
        hit['biblio'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final ruBiblio = biblio['ru'] as Map<String, dynamic>?;
    final enBiblio = biblio['en'] as Map<String, dynamic>?;
    Map<String, dynamic>? otherBiblio;
    if (ruBiblio == null && enBiblio == null) {
      for (final value in biblio.values) {
        if (value is Map<String, dynamic>) {
          otherBiblio = value;
          break;
        }
      }
    }
    final activeBiblio =
        ruBiblio ?? enBiblio ?? otherBiblio ?? const <String, dynamic>{};
    final fallbackBiblio =
        (ruBiblio != null ? enBiblio : ruBiblio) ?? const <String, dynamic>{};
    final language = ruBiblio != null
        ? 'ru'
        : (enBiblio != null
            ? 'en'
            : (biblio.keys.isNotEmpty ? biblio.keys.first.toLowerCase() : 'ru'));

    final snippet =
        hit['snippet'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    String? rawTitle = _extractLocalizedText(
          activeBiblio['title'],
          preferredLang: language,
        ) ??
        _extractLocalizedText(
          fallbackBiblio['title'],
          preferredLang: language,
        );
    if (rawTitle == null || rawTitle.trim().isEmpty) {
      for (final value in biblio.values) {
        if (value is Map<String, dynamic>) {
          rawTitle = _extractLocalizedText(
            value['title'],
            preferredLang: language,
          );
          if (rawTitle != null && rawTitle.trim().isNotEmpty) {
            break;
          }
        }
      }
    }
    rawTitle ??= _extractLocalizedText(
          snippet['title'],
          preferredLang: language,
        ) ??
        _extractLocalizedText(
          snippet['description'],
          preferredLang: language,
        );
    final strippedTitle = _stripHtml(rawTitle);
    final title =
        (strippedTitle != null && strippedTitle.isNotEmpty)
            ? strippedTitle
            : fullNumber;

    final applicants = _mergeUniqueStrings(<List<String>>[
      _extractNames(activeBiblio['applicant'] as List<dynamic>?),
      _extractNames(activeBiblio['patentee'] as List<dynamic>?),
      if (activeBiblio['applicant'] == null && activeBiblio['patentee'] == null)
        ...<List<String>>[
          _extractNames(fallbackBiblio['applicant'] as List<dynamic>?),
          _extractNames(fallbackBiblio['patentee'] as List<dynamic>?),
        ],
    ]);
    var inventors = _extractNames(activeBiblio['inventor'] as List<dynamic>?);
    if (inventors.isEmpty) {
      inventors = _extractNames(fallbackBiblio['inventor'] as List<dynamic>?);
    }

    final classification =
        common['classification'] as Map<String, dynamic>? ??
            const <String, dynamic>{};
    final ipcList =
        _extractClassificationCodes(classification['ipc'] as List<dynamic>?);
    final cpcList =
        _extractClassificationCodes(classification['cpc'] as List<dynamic>?);

    final abstractText = _stripHtml(
      _extractLocalizedText(hit['abstract'], preferredLang: language) ??
          _extractLocalizedText(snippet['abstract'], preferredLang: language) ??
          _extractLocalizedText(
            snippet['description'],
            preferredLang: language,
          ),
    );
    final claims = _stripHtml(
      _extractLocalizedText(hit['claims'], preferredLang: language) ??
          _extractLocalizedText(snippet['claims'], preferredLang: language),
    );
    final description = _stripHtml(
      _extractLocalizedText(hit['description'], preferredLang: language),
    );

    final legalStatusValue = common['legal_status'];
    final statusTextRaw = (common['status'] as String?)?.trim() ??
        (hit['status'] as String?)?.trim();
    final String? statusRaw;
    final PatentStatus status;
    if (legalStatusValue is num) {
      final code = legalStatusValue.toInt();
      statusRaw = statusTextRaw ?? code.toString();
      status = _mapLegalStatusCode(code, fallbackRaw: statusTextRaw);
    } else if (legalStatusValue is String &&
        legalStatusValue.trim().isNotEmpty) {
      final trimmed = legalStatusValue.trim();
      final parsedInt = int.tryParse(trimmed);
      statusRaw = statusTextRaw ?? trimmed;
      status = parsedInt != null
          ? _mapLegalStatusCode(
              parsedInt,
              fallbackRaw: statusTextRaw ?? trimmed,
            )
          : PatentStatusNormalizer.normalize(trimmed);
    } else {
      statusRaw = statusTextRaw;
      status = PatentStatusNormalizer.normalize(statusRaw);
    }

    final pubDate = RospatentOpenDataProvider._parseFlexibleDate(
      common['publication_date']?.toString(),
    );
    final application =
        common['application'] as Map<String, dynamic>? ??
            const <String, dynamic>{};
    final filingDate = RospatentOpenDataProvider._parseFlexibleDate(
      application['filing_date']?.toString(),
    );

    DateTime? priorityDate;
    final rawPriority = common['priority'];
    if (rawPriority is List && rawPriority.isNotEmpty) {
      final firstPriority = rawPriority.first;
      if (firstPriority is Map<String, dynamic>) {
        priorityDate = RospatentOpenDataProvider._parseFlexibleDate(
          firstPriority['filing_date']?.toString(),
        );
      }
    }

    final images = _parseDrawings(hit['drawings'] as List<dynamic>?);
    final citations = _parsePrototypeDocs(
      (hit['prototype_docs'] as List<dynamic>?) ??
          (common['prototype_docs'] as List<dynamic>?),
      preferredLang: language,
    );

    final effectiveDocId =
        (docId != null && docId.isNotEmpty) ? docId : fullNumber;
    final origin = Uri.parse(baseUrl).origin;

    return Patent(
      id: '$providerId:$fullNumber',
      source: providerId,
      number: fullNumber,
      country: country,
      kind: kind,
      title: title,
      abstract: abstractText,
      claims: claims,
      description: description,
      language: language,
      status: status,
      statusRaw: statusRaw,
      filingDate: filingDate,
      pubDate: pubDate,
      priorityDate: priorityDate,
      applicants: applicants,
      inventors: inventors,
      ipc: ipcList,
      cpc: cpcList,
      images: images,
      citations: citations,
      sourceUrl: '$origin/doc/$effectiveDocId',
    );
  }

  Map<String, String> _buildHeaders({bool includeContentType = false}) {
    final token = accessToken?.trim();
    return <String, String>{
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      if (includeContentType) 'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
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

  static Map<String, dynamic> _pickBestNumberMatch(
    List<Map<String, dynamic>> hits,
    String normalizedNumber,
  ) {
    final targetDigits =
        normalizedNumber.replaceAll(RegExp(r'[^0-9]'), '');
    for (final hit in hits) {
      final hitId = (hit['id'] as String?)?.trim().toUpperCase() ?? '';
      if (hitId == normalizedNumber || hitId.startsWith('${normalizedNumber}_')) {
        return hit;
      }
      final common = hit['common'] as Map<String, dynamic>?;
      if (common != null) {
        final country =
            (common['publishing_office'] as String?)?.trim().toUpperCase() ??
                '';
        final docNum = common['document_number']?.toString().trim() ?? '';
        final kind = (common['kind'] as String?)?.trim().toUpperCase() ?? '';
        final full = '$country$docNum$kind'.toUpperCase();
        if (full == normalizedNumber ||
            (targetDigits.isNotEmpty && docNum == targetDigits)) {
          return hit;
        }
      }
    }
    return hits.first;
  }

  static PatentStatus _mapLegalStatusCode(int code, {String? fallbackRaw}) {
    switch (code) {
      case 1:
        return PatentStatus.active;
      case 2:
        return PatentStatus.pending;
      case 3:
      case 4:
        return PatentStatus.expired;
      case 5:
        return PatentStatus.revoked;
      default:
        return PatentStatusNormalizer.normalize(fallbackRaw ?? code.toString());
    }
  }

  static List<String> _extractClassificationCodes(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return const <String>[];
    final codes = <String>[];
    for (final entry in raw) {
      if (entry is Map<String, dynamic>) {
        final name = (entry['fullname'] as String?)?.trim() ??
            (entry['code'] as String?)?.trim();
        if (name != null && name.isNotEmpty && !codes.contains(name)) {
          codes.add(name);
        }
      } else if (entry is String && entry.trim().isNotEmpty) {
        final name = entry.trim();
        if (!codes.contains(name)) {
          codes.add(name);
        }
      }
    }
    return List<String>.unmodifiable(codes);
  }

  static String? _extractLocalizedText(
    dynamic field, {
    String preferredLang = 'ru',
  }) {
    if (field == null) return null;
    if (field is String) {
      final trimmed = field.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (field is List) {
      final parts = field
          .map((e) => _extractLocalizedText(e, preferredLang: preferredLang))
          .whereType<String>()
          .toList(growable: false);
      return parts.isEmpty ? null : parts.join('\n');
    }
    if (field is Map) {
      for (final key in <String>[preferredLang, 'ru', 'en']) {
        final val = _extractLocalizedText(
          field[key],
          preferredLang: preferredLang,
        );
        if (val != null && val.isNotEmpty) {
          return val;
        }
      }
      for (final value in field.values) {
        final val = _extractLocalizedText(value, preferredLang: preferredLang);
        if (val != null && val.isNotEmpty) {
          return val;
        }
      }
    }
    return null;
  }

  static String? _stripHtml(String? raw) {
    if (raw == null) return null;
    var text = raw.trim();
    if (text.isEmpty) return null;

    text = text
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</(?:p|div|li|tr|h[1-6])>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");

    final lines = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    final cleaned = lines.join('\n').trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  List<PatentImage> _parseDrawings(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return const <PatentImage>[];
    final baseOrigin = Uri.parse(baseUrl);
    final rootUri = Uri(
      scheme: baseOrigin.scheme,
      host: baseOrigin.host,
      port: baseOrigin.hasPort ? baseOrigin.port : null,
      path: '/',
    );
    final images = <PatentImage>[];
    for (var i = 0; i < raw.length; i++) {
      final entry = raw[i];
      String? rawUrl;
      int? pageNumber;
      String? description;
      String mimeType = 'image/png';

      if (entry is String) {
        rawUrl = entry.trim();
      } else if (entry is Map<String, dynamic>) {
        rawUrl = (entry['url'] as String?)?.trim() ??
            (entry['src'] as String?)?.trim() ??
            (entry['path'] as String?)?.trim() ??
            (entry['href'] as String?)?.trim();
        pageNumber = (entry['page'] as num?)?.toInt() ??
            (entry['pageNumber'] as num?)?.toInt();
        description = _stripHtml(
          (entry['description'] as String?) ?? (entry['title'] as String?),
        );
        final rawMime =
            (entry['mimeType'] as String?) ?? (entry['mime_type'] as String?);
        if (rawMime != null && rawMime.trim().isNotEmpty) {
          mimeType = rawMime.trim();
        }
      }

      if (rawUrl == null || rawUrl.isEmpty) continue;
      final resolvedUrl = rootUri.resolve(rawUrl).toString();
      images.add(
        PatentImage(
          url: resolvedUrl,
          pageNumber: pageNumber ?? (i + 1),
          description: description,
          mimeType: mimeType,
        ),
      );
    }
    return List<PatentImage>.unmodifiable(images);
  }

  static List<PatentCitation> _parsePrototypeDocs(
    List<dynamic>? raw, {
    String preferredLang = 'ru',
  }) {
    if (raw == null || raw.isEmpty) return const <PatentCitation>[];
    final citations = <PatentCitation>[];
    for (final entry in raw) {
      if (entry is String) {
        final trimmed = entry.trim();
        if (trimmed.isNotEmpty) {
          citations.add(
            PatentCitation(number: trimmed, rawText: trimmed),
          );
        }
      } else if (entry is Map<String, dynamic>) {
        final docId = (entry['id'] as String?)?.trim();
        final office =
            (entry['publishing_office'] as String?)?.trim().toUpperCase() ?? '';
        final docNum = entry['document_number']?.toString().trim() ?? '';
        final kind = (entry['kind'] as String?)?.trim().toUpperCase() ?? '';
        final composedNum = (office.isNotEmpty && docNum.isNotEmpty)
            ? '$office$docNum$kind'
            : null;
        final number = (entry['number'] as String?)?.trim() ??
            (entry['doc_number'] as String?)?.trim() ??
            composedNum ??
            (docId != null && docId.isNotEmpty ? docId.split('_').first : null);
        final title = _stripHtml(
          _extractLocalizedText(entry['title'], preferredLang: preferredLang),
        );
        final category = (entry['category'] as String?)?.trim();
        final isNpl = entry['is_npl'] as bool? ?? entry['isNpl'] as bool? ?? false;
        final rawText = _stripHtml(
              _extractLocalizedText(
                entry['raw_text'] ?? entry['text'] ?? entry['description'],
                preferredLang: preferredLang,
              ),
            ) ??
            number ??
            docId;
        if (number != null || title != null || rawText != null) {
          citations.add(
            PatentCitation(
              number: number,
              title: title,
              category: category,
              isNpl: isNpl,
              rawText: rawText,
            ),
          );
        }
      }
    }
    return List<PatentCitation>.unmodifiable(citations);
  }

  static List<String> _mergeUniqueStrings(List<List<String>> lists) {
    final merged = <String>[];
    for (final list in lists) {
      for (final item in list) {
        if (!merged.contains(item)) {
          merged.add(item);
        }
      }
    }
    return List<String>.unmodifiable(merged);
  }

  static List<String> _extractNames(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return const <String>[];
    final names = <String>[];
    for (final item in raw) {
      if (item is Map<String, dynamic>) {
        final name = (item['name'] as String?)?.trim();
        if (name != null && name.isNotEmpty && !names.contains(name)) {
          names.add(name);
        }
      } else if (item is String && item.trim().isNotEmpty) {
        final name = item.trim();
        if (!names.contains(name)) {
          names.add(name);
        }
      }
    }
    return List<String>.unmodifiable(names);
  }

  static String _formatCompactDate(DateTime date) {
    final utc = date.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y$m$d';
  }
}
