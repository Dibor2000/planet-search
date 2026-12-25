import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/copyright_provider.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/copyright_work.dart';
import '../../logging/app_logger.dart';
import 'federated_patent_search.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';
import 'resilient_http_client.dart';

/// Copyright / scholarly publication provider backed by the CrossRef REST API
/// (`https://api.crossref.org/works`).
class CrossRefCopyrightProvider implements CopyrightProvider {
  CrossRefCopyrightProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = 'https://api.crossref.org/works',
    this.mailto,
    this.userAgent,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('CrossRefCopyrightProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: rateLimiter ??
                  RateLimiter(
                    maxRequests: 3,
                    perDuration: const Duration(seconds: 1),
                    maxConcurrent: 3,
                    providerId: providerId,
                  ),
              providerId: providerId,
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'crossref';

  final String baseUrl;
  final String? mailto;
  final String? userAgent;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get id => providerId;

  @override
  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken, providerId);
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <CopyrightWork>[];
    }

    final effectiveLimit = limit.clamp(1, 100);
    final uri = Uri.parse(baseUrl).replace(
      queryParameters: <String, String>{
        'query': trimmed,
        'rows': '$effectiveLimit',
        if (mailto != null && mailto!.trim().isNotEmpty)
          'mailto': mailto!.trim(),
      },
    );

    final effectiveUa = userAgent ??
        (mailto != null && mailto!.trim().isNotEmpty
            ? 'PatentSearchDesktop/0.1 (mailto:${mailto!.trim()})'
            : 'PatentSearchDesktop/0.1');

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'User-Agent': effectiveUa,
      },
      cancelToken: cancelToken,
    );

    _checkCancelled(cancelToken, providerId);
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
      );
    } catch (error, stackTrace) {
      _logger.warning('CrossRef response parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse CrossRef JSON response: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Parses a CrossRef `/works` JSON response body into normalized [CopyrightWork]s.
  static List<CopyrightWork> parseSearchResponse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return const <CopyrightWork>[];
    }
    final message = decoded['message'];
    if (message is! Map<String, dynamic>) {
      return const <CopyrightWork>[];
    }
    final rawItems = message['items'];
    if (rawItems is! List<dynamic>) {
      return const <CopyrightWork>[];
    }

    final works = <CopyrightWork>[];
    for (final raw in rawItems) {
      if (raw is Map<String, dynamic>) {
        final work = parseWorkItem(raw);
        if (work != null) {
          works.add(work);
        }
      }
    }
    return List<CopyrightWork>.unmodifiable(works);
  }

  /// Parses a single CrossRef work JSON object into a [CopyrightWork].
  static CopyrightWork? parseWorkItem(Map<String, dynamic> item) {
    final doi = _nonEmptyString(item['DOI']);
    final titleList = item['title'] as List<dynamic>?;
    final title = _firstNonEmptyFromList(titleList) ?? doi;
    if (title == null || title.isEmpty) {
      return null;
    }

    final authors = <String>[];
    final rawAuthors = item['author'] as List<dynamic>?;
    if (rawAuthors != null) {
      for (final rawAuthor in rawAuthors) {
        if (rawAuthor is! Map<String, dynamic>) continue;
        final given = _nonEmptyString(rawAuthor['given']);
        final family = _nonEmptyString(rawAuthor['family']);
        final name = _nonEmptyString(rawAuthor['name']);
        if (given != null && family != null) {
          authors.add('$given $family');
        } else if (family != null) {
          authors.add(family);
        } else if (name != null) {
          authors.add(name);
        }
      }
    }

    final publishedDate = _parseDateParts(item['published']) ??
        _parseDateParts(item['published-print']) ??
        _parseDateParts(item['published-online']) ??
        _parseDateParts(item['issued']) ??
        _parseDateParts(item['created']);

    final rawType = _nonEmptyString(item['type']);
    final type = _mapCrossRefType(rawType);
    final rawAbstract = _nonEmptyString(item['abstract']);
    final abstractText =
        rawAbstract == null ? null : _stripMarkup(rawAbstract);

    final url = _nonEmptyString(item['URL']) ??
        (doi != null ? 'https://doi.org/$doi' : null);

    final isbnList = item['ISBN'] as List<dynamic>?;
    final isbn = _firstNonEmptyFromList(isbnList);

    String? license;
    final rawLicenses = item['license'] as List<dynamic>?;
    if (rawLicenses != null) {
      for (final entry in rawLicenses) {
        if (entry is Map<String, dynamic>) {
          final licUrl = _nonEmptyString(entry['URL']);
          if (licUrl != null) {
            license = licUrl;
            break;
          }
        }
      }
    }

    final idSuffix = doi ?? title.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    return CopyrightWork(
      id: '$providerId:$idSuffix',
      source: providerId,
      title: title,
      authors: List<String>.unmodifiable(authors),
      publisher: _nonEmptyString(item['publisher']),
      publishedDate: publishedDate,
      doi: doi,
      isbn: isbn,
      type: type,
      abstractText: abstractText,
      url: url,
      license: license,
    );
  }

  void dispose() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  static CopyrightWorkType _mapCrossRefType(String? rawType) {
    if (rawType == null) return CopyrightWorkType.unknown;
    switch (rawType.trim().toLowerCase()) {
      case 'journal-article':
      case 'proceedings-article':
      case 'book-chapter':
      case 'posted-content':
      case 'report':
        return CopyrightWorkType.article;
      case 'book':
      case 'monograph':
      case 'edited-book':
      case 'reference-book':
        return CopyrightWorkType.book;
      case 'dataset':
        return CopyrightWorkType.database;
      case 'component':
      case 'other':
        return CopyrightWorkType.creativeWork;
      default:
        return CopyrightWorkType.fromString(rawType);
    }
  }

  static DateTime? _parseDateParts(Object? node) {
    if (node is! Map<String, dynamic>) return null;
    final parts = node['date-parts'] as List<dynamic>?;
    if (parts == null || parts.isEmpty) return null;
    final first = parts.first;
    if (first is! List<dynamic> || first.isEmpty) return null;
    final year = (first[0] as num?)?.toInt();
    if (year == null || year <= 0) return null;
    final month = first.length > 1 ? (first[1] as num?)?.toInt() ?? 1 : 1;
    final day = first.length > 2 ? (first[2] as num?)?.toInt() ?? 1 : 1;
    return DateTime.utc(year, month.clamp(1, 12), day.clamp(1, 28));
  }

  static String _stripMarkup(String raw) {
    return raw
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

/// Copyright / book catalog provider backed by OpenLibrary Search API
/// (`https://openlibrary.org/search.json`).
class OpenLibraryCopyrightProvider implements CopyrightProvider {
  OpenLibraryCopyrightProvider({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    RateLimiter? rateLimiter,
    this.baseUrl = 'https://openlibrary.org/search.json',
    this.userAgent = 'PatentSearchDesktop/0.1',
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('OpenLibraryCopyrightProvider'),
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

  static const String providerId = 'openlibrary';

  final String baseUrl;
  final String userAgent;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get id => providerId;

  @override
  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken, providerId);
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <CopyrightWork>[];
    }

    final effectiveLimit = limit.clamp(1, 100);
    final uri = Uri.parse(baseUrl).replace(
      queryParameters: <String, String>{
        'q': trimmed,
        'limit': '$effectiveLimit',
        'fields':
            'key,title,subtitle,author_name,publisher,first_publish_year,publish_year,isbn,first_sentence,subject',
      },
    );

    final response = await _http.get(
      uri,
      headers: <String, String>{
        'Accept': 'application/json',
        'User-Agent': userAgent,
      },
      cancelToken: cancelToken,
    );

    _checkCancelled(cancelToken, providerId);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'OpenLibrary search failed with HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    try {
      return parseSearchResponse(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
    } catch (error, stackTrace) {
      _logger.warning('OpenLibrary response parse error', error, stackTrace);
      throw ProviderException(
        'Failed to parse OpenLibrary JSON response: $error',
        providerId: providerId,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Parses an OpenLibrary `search.json` response body into [CopyrightWork]s.
  static List<CopyrightWork> parseSearchResponse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return const <CopyrightWork>[];
    }
    final docs = decoded['docs'];
    if (docs is! List<dynamic>) {
      return const <CopyrightWork>[];
    }

    final works = <CopyrightWork>[];
    for (final raw in docs) {
      if (raw is Map<String, dynamic>) {
        final work = parseDocItem(raw);
        if (work != null) {
          works.add(work);
        }
      }
    }
    return List<CopyrightWork>.unmodifiable(works);
  }

  /// Parses a single OpenLibrary search document entry into a [CopyrightWork].
  static CopyrightWork? parseDocItem(Map<String, dynamic> doc) {
    final rawTitle = _nonEmptyString(doc['title']);
    if (rawTitle == null) return null;
    final subtitle = _nonEmptyString(doc['subtitle']);
    final title = subtitle == null ? rawTitle : '$rawTitle: $subtitle';

    final key = _nonEmptyString(doc['key']);
    final authors = _stringList(doc['author_name']);
    final publisher = _firstNonEmptyFromObject(doc['publisher']);
    final isbn = _firstNonEmptyFromObject(doc['isbn']);

    final year = (doc['first_publish_year'] as num?)?.toInt() ??
        _firstIntFromList(doc['publish_year']);
    final publishedDate =
        year != null && year > 0 ? DateTime.utc(year) : null;

    var abstractText = _firstNonEmptyFromObject(doc['first_sentence']);
    if (abstractText == null) {
      final subjects = _stringList(doc['subject']);
      if (subjects.isNotEmpty) {
        abstractText = 'Subjects: ${subjects.take(5).join(', ')}';
      }
    }

    final idSuffix = key ?? title.toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final url = key == null
        ? null
        : (key.startsWith('http') ? key : 'https://openlibrary.org$key');

    return CopyrightWork(
      id: '$providerId:$idSuffix',
      source: providerId,
      title: title,
      authors: authors,
      publisher: publisher,
      publishedDate: publishedDate,
      isbn: isbn,
      type: CopyrightWorkType.book,
      abstractText: abstractText,
      url: url,
    );
  }

  void dispose() {
    if (_ownsHttp) {
      _http.close();
    }
  }
}

/// Offline provider for Rospatent / FIPS open-data CSV dumps of computer
/// programs (`программы для ЭВМ`) and databases (`базы данных`).
class RospatentSoftwareProvider implements CopyrightProvider {
  RospatentSoftwareProvider({
    List<CopyrightWork> initialWorks = const <CopyrightWork>[],
    List<String> dumpPaths = const <String>[],
  }) : _dumpPaths = List<String>.unmodifiable(dumpPaths) {
    for (final work in initialWorks) {
      _indexWork(work);
    }
  }

  factory RospatentSoftwareProvider.fromCsv(String csvContent) {
    final provider = RospatentSoftwareProvider();
    provider.loadFromCsv(csvContent);
    return provider;
  }

  static const String providerId = 'rospatent_software';

  final List<String> _dumpPaths;
  final List<CopyrightWork> _works = <CopyrightWork>[];
  final Map<String, CopyrightWork> _byRegistration = <String, CopyrightWork>{};
  bool _filesLoaded = false;

  @override
  String get id => providerId;

  int get recordCount => _works.length;

  List<CopyrightWork> get works => List<CopyrightWork>.unmodifiable(_works);

  /// Loads FIPS software/database CSV records from a local file path.
  Future<int> loadFromFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw ProviderException(
        'FIPS software open data file not found: $filePath',
        providerId: providerId,
      );
    }
    final content = await file.readAsString();
    return loadFromCsv(content);
  }

  /// Parses and indexes a FIPS computer programs / databases CSV string
  /// (auto-detecting `;` or `,` delimiters and stripping optional UTF-8 BOM).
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
      final work = _workFromCsvRow(row);
      if (work != null) {
        _indexWork(work);
        added++;
      }
    }
    return added;
  }

  @override
  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  }) async {
    _checkCancelled(cancelToken, providerId);
    await _ensureFilesLoaded(cancelToken);
    _checkCancelled(cancelToken, providerId);

    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const <CopyrightWork>[];
    }

    final effectiveLimit = limit.clamp(1, 200);
    final normalizedQueryNum = _normalizeRegNumber(trimmed);
    final tokens = trimmed
        .toLowerCase()
        .split(RegExp(r'[\s,;]+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);

    final scored = <({CopyrightWork work, double score})>[];
    for (final work in _works) {
      final regNum = work.registrationNumber == null
          ? ''
          : _normalizeRegNumber(work.registrationNumber!);
      if (normalizedQueryNum.isNotEmpty &&
          regNum.isNotEmpty &&
          (regNum == normalizedQueryNum ||
              regNum.contains(normalizedQueryNum))) {
        scored.add((work: work, score: 100.0));
        continue;
      }

      final score = _scoreWork(work, tokens);
      if (score > 0) {
        scored.add((work: work, score: score));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return List<CopyrightWork>.unmodifiable(
      scored.take(effectiveLimit).map((e) => e.work),
    );
  }

  Future<void> _ensureFilesLoaded(CancellationToken? cancelToken) async {
    if (_filesLoaded) return;
    _filesLoaded = true;
    for (final path in _dumpPaths) {
      _checkCancelled(cancelToken, providerId);
      await loadFromFile(path);
    }
  }

  void _indexWork(CopyrightWork work) {
    final key = work.registrationNumber == null
        ? work.id
        : _normalizeRegNumber(work.registrationNumber!);
    if (!_byRegistration.containsKey(key)) {
      _works.add(work);
    } else {
      final idx = _works.indexWhere(
        (w) =>
            (w.registrationNumber == null
                ? w.id
                : _normalizeRegNumber(w.registrationNumber!)) ==
            key,
      );
      if (idx >= 0) {
        _works[idx] = work;
      }
    }
    _byRegistration[key] = work;
  }

  double _scoreWork(CopyrightWork work, List<String> tokens) {
    if (tokens.isEmpty) return 0.0;
    final titleLower = work.title.toLowerCase();
    final abstractLower = (work.abstractText ?? '').toLowerCase();
    final authorsLower = work.authors.join(' ').toLowerCase();
    final publisherLower = (work.publisher ?? '').toLowerCase();
    final regLower = (work.registrationNumber ?? '').toLowerCase();

    var total = 0.0;
    for (final token in tokens) {
      var matched = false;
      if (titleLower.contains(token)) {
        total += 4.0;
        matched = true;
      }
      if (abstractLower.contains(token)) {
        total += 2.0;
        matched = true;
      }
      if (authorsLower.contains(token) || publisherLower.contains(token)) {
        total += 1.5;
        matched = true;
      }
      if (regLower.contains(token)) {
        total += 5.0;
        matched = true;
      }
      if (!matched) {
        return 0.0;
      }
    }
    return total;
  }

  CopyrightWork? _workFromCsvRow(Map<String, String> row) {
    final regNum = _pickField(row, const <String>[
      'registration_number',
      'registration number',
      'certificate_number',
      'number',
      'номер регистрации',
      'номер свидетельства',
      'номер',
    ]);
    final title = _pickField(row, const <String>[
          'title',
          'program_name',
          'name',
          'название',
          'наименование',
          'наименование программы для эвм',
          'наименование базы данных',
        ]) ??
        regNum;
    if (title == null || title.isEmpty) {
      return null;
    }

    final rawType = _pickField(row, const <String>[
      'type',
      'object_type',
      'kind',
      'вид',
      'тип',
      'тип объекта',
    ]);
    var type = CopyrightWorkType.fromString(rawType);
    if (type == CopyrightWorkType.unknown) {
      final lowerTitle = title.toLowerCase();
      if (lowerTitle.contains('база данных') ||
          lowerTitle.contains('database')) {
        type = CopyrightWorkType.database;
      } else {
        type = CopyrightWorkType.software;
      }
    }

    final authorsRaw = _pickField(row, const <String>[
      'authors',
      'author',
      'авторы',
      'автор',
    ]);
    final holderRaw = _pickField(row, const <String>[
      'right_holders',
      'right holders',
      'patent_holders',
      'patent holders',
      'publisher',
      'правообладатели',
      'правообладатель',
      'заявители',
    ]);
    final dateRaw = _pickField(row, const <String>[
      'registration_date',
      'registration date',
      'publication_date',
      'publication date',
      'pub_date',
      'дата регистрации',
      'дата публикации',
    ]);
    final abstractText = _pickField(row, const <String>[
      'abstract',
      'description',
      'annotation',
      'реферат',
      'назначение',
      'аннотация',
    ]);
    final url = _pickField(row, const <String>[
          'url',
          'source_url',
          'ссылка',
        ]) ??
        (regNum == null
            ? null
            : 'https://searchplatform.rospatent.gov.ru/doc/${_normalizeRegNumber(regNum)}');
    final license = _pickField(row, const <String>['license', 'лицензия']);

    final cleanReg = regNum?.trim();
    final idSuffix = cleanReg != null && cleanReg.isNotEmpty
        ? _normalizeRegNumber(cleanReg)
        : title.toLowerCase().replaceAll(RegExp(r'\s+'), '_');

    return CopyrightWork(
      id: '$providerId:$idSuffix',
      source: providerId,
      title: title,
      authors: _splitMultiValue(authorsRaw),
      publisher: holderRaw,
      publishedDate: _parseFlexibleDate(dateRaw),
      registrationNumber: cleanReg,
      type: type,
      abstractText: abstractText,
      url: url,
      country: 'RU',
      license: license,
    );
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

  static String _normalizeRegNumber(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
  }

  static DateTime? _parseFlexibleDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();

    final isoMatch =
        RegExp(r'^(\d{4})[.\-/](\d{2})[.\-/](\d{2})$').firstMatch(trimmed);
    if (isoMatch != null) {
      return DateTime.utc(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }

    final ruMatch = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(trimmed);
    if (ruMatch != null) {
      return DateTime.utc(
        int.parse(ruMatch.group(3)!),
        int.parse(ruMatch.group(2)!),
        int.parse(ruMatch.group(1)!),
      );
    }

    return DateTime.tryParse(trimmed)?.toUtc();
  }
}

/// Aggregated copyright search result returned by [FederatedCopyrightSearchService].
@immutable
class CopyrightSearchResult {
  const CopyrightSearchResult({
    required this.items,
    this.providerErrors = const <ProviderFailure>[],
    this.succeededProviders = const <String>[],
  });

  final List<CopyrightWork> items;
  final List<ProviderFailure> providerErrors;
  final List<String> succeededProviders;

  bool get hasErrors => providerErrors.isNotEmpty;
  bool get isPartial => hasErrors && succeededProviders.isNotEmpty;
}

/// Executes concurrent searches across multiple [CopyrightProvider]s with
/// cancellation propagation and partial-failure resilience.
class FederatedCopyrightSearchService {
  FederatedCopyrightSearchService(
    List<CopyrightProvider> providers, {
    this.deduplicate = true,
    AppLogger? logger,
  })  : providers = List<CopyrightProvider>.unmodifiable(providers),
        _logger = logger ?? AppLogger('FederatedCopyrightSearchService');

  final List<CopyrightProvider> providers;
  final bool deduplicate;
  final AppLogger _logger;

  Future<CopyrightSearchResult> search(
    String query, {
    int limitPerProvider = 20,
    CancellationToken? cancelToken,
    List<String>? providerIds,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }

    final selected = providers.where((provider) {
      if (providerIds != null && !providerIds.contains(provider.id)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    if (selected.isEmpty || query.trim().isEmpty) {
      return const CopyrightSearchResult(items: <CopyrightWork>[]);
    }

    final succeeded = <String>[];
    final errors = <ProviderFailure>[];
    final rawItems = <CopyrightWork>[];

    await Future.wait(
      selected.map((provider) async {
        try {
          final items = await provider.search(
            query,
            limit: limitPerProvider,
            cancelToken: cancelToken,
          );
          succeeded.add(provider.id);
          rawItems.addAll(items);
        } on ProviderCancelledException {
          rethrow;
        } catch (error, stackTrace) {
          _logger.warning(
            'Copyright provider ${provider.id} failed',
            error,
            stackTrace,
          );
          errors.add(
            ProviderFailure(
              providerId: provider.id,
              error: error,
              stackTrace: stackTrace,
            ),
          );
        }
      }),
    );

    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }

    final merged = deduplicate
        ? _deduplicateWorks(rawItems)
        : List<CopyrightWork>.unmodifiable(rawItems);

    return CopyrightSearchResult(
      items: merged,
      providerErrors: List<ProviderFailure>.unmodifiable(errors),
      succeededProviders: List<String>.unmodifiable(succeeded),
    );
  }

  static List<CopyrightWork> _deduplicateWorks(List<CopyrightWork> works) {
    final seen = <String>{};
    final result = <CopyrightWork>[];
    for (final work in works) {
      final key = _dedupKey(work);
      if (seen.add(key)) {
        result.add(work);
      }
    }
    return List<CopyrightWork>.unmodifiable(result);
  }

  static String _dedupKey(CopyrightWork work) {
    if (work.doi != null && work.doi!.trim().isNotEmpty) {
      return 'doi:${work.doi!.trim().toLowerCase()}';
    }
    if (work.isbn != null && work.isbn!.trim().isNotEmpty) {
      return 'isbn:${work.isbn!.trim().toUpperCase().replaceAll(RegExp(r'[^0-9X]'), '')}';
    }
    if (work.registrationNumber != null &&
        work.registrationNumber!.trim().isNotEmpty) {
      return 'reg:${work.source}:${work.registrationNumber!.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '')}';
    }
    return 'title:${work.title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';
  }
}

void _checkCancelled(CancellationToken? cancelToken, String providerId) {
  if (cancelToken?.isCancelled == true) {
    throw ProviderCancelledException.forProvider(providerId: providerId);
  }
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _firstNonEmptyFromList(List<dynamic>? list) {
  if (list == null) return null;
  for (final item in list) {
    if (item is String && item.trim().isNotEmpty) {
      return item.trim();
    }
  }
  return null;
}

String? _firstNonEmptyFromObject(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    return value.trim();
  }
  if (value is List<dynamic>) {
    return _firstNonEmptyFromList(value);
  }
  return null;
}

List<String> _stringList(Object? value) {
  if (value is! List<dynamic>) return const <String>[];
  return List<String>.unmodifiable(
    value
        .whereType<String>()
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty),
  );
}

int? _firstIntFromList(Object? value) {
  if (value is! List<dynamic>) return null;
  for (final item in value) {
    if (item is num) return item.toInt();
  }
  return null;
}
