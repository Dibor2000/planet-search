import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import 'international_registry_provider.dart';
import 'provider_html_utils.dart';
import 'resilient_http_client.dart';

/// All 16 live-verified, zero-API-key international patent and prior-art
/// registries built into the search engine.
const List<String> kInternationalRegistryIds = <String>[
  'osti_us',
  'nasa_ntrs',
  'pubmed_us',
  'clinicaltrials_us',
  'hal_fr',
  'econbiz_de',
  'datacite_de',
  'europe_pmc',
  'ukri_uk',
  'openaire_eu',
  'doaj',
  'cinii_jp',
  'open_canada',
  'csiro_au',
  'internet_archive',
  'plos',
];

/// Declarative specs for all 15 REST/JSON [InternationalRegistryProvider]
/// endpoints (`pubmed_us` uses two-step [PubMedPatentProvider]).
final Map<String, InternationalRegistrySpec> kInternationalRegistrySpecs =
    Map<String, InternationalRegistrySpec>.unmodifiable(
  <String, InternationalRegistrySpec>{
    'osti_us': _ostiSpec,
    'nasa_ntrs': _nasaNtrsSpec,
    'clinicaltrials_us': _clinicalTrialsSpec,
    'hal_fr': _halFrSpec,
    'econbiz_de': _econbizDeSpec,
    'datacite_de': _dataciteDeSpec,
    'europe_pmc': _europePmcSpec,
    'ukri_uk': _ukriUkSpec,
    'openaire_eu': _openaireEuSpec,
    'doaj': _doajSpec,
    'cinii_jp': _ciniiJpSpec,
    'open_canada': _openCanadaSpec,
    'csiro_au': _csiroAuSpec,
    'internet_archive': _internetArchiveSpec,
    'plos': _plosSpec,
  },
);

/// Instantiates a [PatentProvider] for any supported [providerId] in
/// [kInternationalRegistryIds], throwing [ArgumentError] if unknown.
PatentProvider createInternationalRegistryProvider(
  String providerId, {
  ResilientHttpClient? httpClient,
  http.Client? rawClient,
}) {
  if (providerId == PubMedPatentProvider.providerId) {
    return PubMedPatentProvider(httpClient: httpClient, rawClient: rawClient);
  }
  final spec = kInternationalRegistrySpecs[providerId];
  if (spec == null) {
    throw ArgumentError.value(
      providerId,
      'providerId',
      'Unknown international registry provider',
    );
  }
  return InternationalRegistryProvider(
    spec,
    httpClient: httpClient,
    rawClient: rawClient,
  );
}

// ---------------------------------------------------------------------------
// 1. OSTI.GOV (US Department of Energy)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _ostiSpec = InternationalRegistrySpec(
  id: 'osti_us',
  defaultCountry: 'US',
  supportedCountries: const <String>['US'],
  baseUrl: 'https://www.osti.gov/api/v1/records',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'rows': '${query.pageSize}',
      'page': '${query.page}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! List<dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final items = <Patent>[];
    for (final raw in decoded) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final ostiId = _str(map['osti_id']) ??
          _str(map['identifier']) ??
          _str(map['doi']) ??
          _str(map['report_number']);
      if (ostiId == null) continue;
      final title = stripHtmlTags(_str(map['title'])) ?? ostiId;
      final description = stripHtmlTags(_str(map['description']));
      final authors = _stringList(map['authors']);
      final orgs = _uniqueStrings(<String?>[
        _str(map['publisher']),
        ..._stringList(map['sponsor_org']),
        ..._stringList(map['research_orgs']),
      ]);
      final subjects = _stringList(map['subjects']);
      final pubDate = _parseFlexibleDate(
        _str(map['publication_date']) ?? _str(map['entry_date']),
      );

      String? sourceUrl;
      final rawLinks = map['links'];
      if (rawLinks is List) {
        for (final entry in rawLinks) {
          if (entry is! Map) continue;
          final rel = _str(entry['rel'])?.toLowerCase();
          final href = _str(entry['href']);
          if (href != null && (rel == 'fulltext' || rel == 'citation')) {
            sourceUrl ??= href;
          }
        }
      }
      sourceUrl ??= 'https://www.osti.gov/biblio/$ostiId';

      items.add(
        Patent(
          id: 'osti_us:$ostiId',
          source: 'osti_us',
          number: _str(map['doi']) ?? ostiId,
          country: 'US',
          kind: _str(map['journal_type']) ?? 'DOE',
          title: title,
          abstract: description,
          language: _langCode(_str(map['language'])) ?? 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: orgs,
          inventors: authors,
          ipc: subjects,
          sourceUrl: sourceUrl,
        ),
      );
    }
    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: items.length,
      page: page,
      pageSize: pageSize,
      hasMore: items.length >= pageSize,
    );
  },
);

// ---------------------------------------------------------------------------
// 2. NASA Technical Reports Server (NTRS)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _nasaNtrsSpec = InternationalRegistrySpec(
  id: 'nasa_ntrs',
  defaultCountry: 'US',
  supportedCountries: const <String>['US'],
  baseUrl: 'https://ntrs.nasa.gov/api/citations/search',
  supportsPdf: true,
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'page[size]': '${query.pageSize}',
      'page[from]': '${(query.page - 1) * query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final stats = _asMap(decoded['stats']);
    final total = (stats['total'] as num?)?.toInt();
    final rawResults =
        decoded['results'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rawResults) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final rawId = map['id']?.toString().trim();
      if (rawId == null || rawId.isEmpty) continue;
      final title = stripHtmlTags(_str(map['title'])) ?? rawId;
      final abstractText = stripHtmlTags(_str(map['abstract']));

      final authors = <String>[];
      final orgs = <String>[];
      final rawAff = map['authorAffiliations'] as List<dynamic>?;
      if (rawAff != null) {
        for (final entry in rawAff) {
          if (entry is! Map) continue;
          final meta = _asMap(entry['meta']);
          final authorName = _str(_asMap(meta['author'])['name']);
          final orgName = _str(_asMap(meta['organization'])['name']);
          if (authorName != null && !authors.contains(authorName)) {
            authors.add(authorName);
          }
          if (orgName != null && !orgs.contains(orgName)) {
            orgs.add(orgName);
          }
        }
      }

      DateTime? pubDate;
      final pubs = map['publications'] as List<dynamic>?;
      if (pubs != null && pubs.isNotEmpty && pubs.first is Map) {
        pubDate = _parseFlexibleDate(
          _str(_asMap(pubs.first)['publicationDate']),
        );
      }

      String? pdfUrl;
      final downloads = map['downloads'] as List<dynamic>?;
      if (downloads != null) {
        for (final d in downloads) {
          if (d is! Map) continue;
          final pdf = _str(_asMap(d['links'])['pdf']);
          if (pdf != null) {
            pdfUrl = pdf.startsWith('/') ? 'https://ntrs.nasa.gov$pdf' : pdf;
            break;
          }
        }
      }

      items.add(
        Patent(
          id: 'nasa_ntrs:$rawId',
          source: 'nasa_ntrs',
          number: 'NASA-$rawId',
          country: 'US',
          kind: _str(map['stiType']) ?? 'NTRS',
          title: title,
          abstract: abstractText,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: List<String>.unmodifiable(orgs),
          inventors: List<String>.unmodifiable(authors),
          ipc: _stringList(map['subjectCategories']),
          pdfUrl: pdfUrl,
          sourceUrl: 'https://ntrs.nasa.gov/citations/$rawId',
        ),
      );
    }

    final totalCount = total ?? items.length;
    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < totalCount && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 3. ClinicalTrials.gov v2 (US NIH)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _clinicalTrialsSpec =
    InternationalRegistrySpec(
  id: 'clinicaltrials_us',
  defaultCountry: 'US',
  supportedCountries: const <String>['US'],
  baseUrl: 'https://clinicaltrials.gov/api/v2/studies',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'query.term': query.query.trim(),
      'pageSize': '${query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final studies = decoded['studies'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in studies) {
      if (raw is! Map) continue;
      final protocol = _asMap(raw['protocolSection']);
      final idMod = _asMap(protocol['identificationModule']);
      final nctId = _str(idMod['nctId']);
      if (nctId == null) continue;
      final title = stripHtmlTags(
            _str(idMod['briefTitle']) ?? _str(idMod['officialTitle']),
          ) ??
          nctId;
      final org = _str(_asMap(idMod['organization'])['fullName']);
      final descMod = _asMap(protocol['descriptionModule']);
      final summary = stripHtmlTags(_str(descMod['briefSummary']));
      final statusMod = _asMap(protocol['statusModule']);
      final overallStatus = _str(statusMod['overallStatus']);
      final startDate = _parseFlexibleDate(
        _str(_asMap(statusMod['startDateStruct'])['date']),
      );
      final condMod = _asMap(protocol['conditionsModule']);
      final conditions = _stringList(condMod['conditions']);

      items.add(
        Patent(
          id: 'clinicaltrials_us:$nctId',
          source: 'clinicaltrials_us',
          number: nctId,
          country: 'US',
          kind: 'TRIAL',
          title: title,
          abstract: summary,
          language: 'en',
          status: _mapTrialStatus(overallStatus),
          statusRaw: overallStatus,
          pubDate: startDate,
          applicants: org != null
              ? List<String>.unmodifiable(<String>[org])
              : const <String>[],
          ipc: conditions,
          sourceUrl: 'https://clinicaltrials.gov/study/$nctId',
        ),
      );
    }

    final totalCount =
        (decoded['totalCount'] as num?)?.toInt() ?? items.length;
    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: totalCount,
      page: page,
      pageSize: pageSize,
      hasMore: items.length >= pageSize,
    );
  },
);

// ---------------------------------------------------------------------------
// 4. HAL (France CNRS / INRIA Open Archive)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _halFrSpec = InternationalRegistrySpec(
  id: 'hal_fr',
  defaultCountry: 'FR',
  supportedCountries: const <String>['FR', 'EP'],
  baseUrl: 'https://api.archives-ouvertes.fr/search/',
  supportsPdf: true,
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'wt': 'json',
      'rows': '${query.pageSize}',
      'start': '${(query.page - 1) * query.pageSize}',
      'fl':
          'docid,title_s,abstract_s,authFullName_s,producedDate_s,uri_s,fileMain_s,language_s,keyword_s,docType_s',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final response = _asMap(decoded['response']);
    final total = (response['numFound'] as num?)?.toInt() ?? 0;
    final docs = response['docs'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in docs) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final docId = map['docid']?.toString().trim();
      if (docId == null || docId.isEmpty) continue;
      final title =
          stripHtmlTags(_firstString(map['title_s'])) ?? 'HAL-$docId';
      final abstractText = stripHtmlTags(_firstString(map['abstract_s']));
      final authors = _stringList(map['authFullName_s']);
      final keywords = _stringList(map['keyword_s']);
      final pubDate = _parseFlexibleDate(_str(map['producedDate_s']));
      final sourceUrl =
          _str(map['uri_s']) ?? 'https://hal.science/hal-$docId';
      final pdfUrl = _str(map['fileMain_s']);
      final lang = _langCode(_firstString(map['language_s'])) ?? 'fr';

      items.add(
        Patent(
          id: 'hal_fr:$docId',
          source: 'hal_fr',
          number: 'HAL-$docId',
          country: 'FR',
          kind: _str(map['docType_s']),
          title: title,
          abstract: abstractText,
          language: lang,
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          inventors: authors,
          ipc: keywords,
          pdfUrl: pdfUrl,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 5. EconBiz (Germany ZBW Leibniz)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _econbizDeSpec = InternationalRegistrySpec(
  id: 'econbiz_de',
  defaultCountry: 'DE',
  supportedCountries: const <String>['DE', 'EP'],
  baseUrl: 'https://api.econbiz.de/v1/search',
  supportsPdf: true,
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'size': '${query.pageSize}',
      'from': '${(query.page - 1) * query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final hitsObj = _asMap(decoded['hits']);
    final total = (hitsObj['total'] as num?)?.toInt() ?? 0;
    final rawHits = hitsObj['hits'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rawHits) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final recordId = map['id']?.toString().trim();
      if (recordId == null || recordId.isEmpty) continue;
      final title = stripHtmlTags(_firstString(map['title'])) ?? recordId;
      final creators = _uniqueStrings(<String?>[
        ..._stringList(map['creator']),
        ..._stringList(map['person']),
      ]);
      final publishers = _stringList(map['publisher']);
      final subjects = _stringList(map['subject']);
      final pubDate = _parseFlexibleDate(_firstString(map['date']));

      final urls = _stringList(map['identifier_url']);
      String? pdfUrl;
      String? sourceUrl;
      for (final u in urls) {
        if (u.toLowerCase().endsWith('.pdf')) {
          pdfUrl ??= u;
        } else {
          sourceUrl ??= u;
        }
      }
      sourceUrl ??= pdfUrl ?? 'https://www.econbiz.de/Record/$recordId';

      items.add(
        Patent(
          id: 'econbiz_de:$recordId',
          source: 'econbiz_de',
          number: recordId,
          country: 'DE',
          kind: _firstString(map['type']),
          title: title,
          language: 'de',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: publishers,
          inventors: creators,
          ipc: subjects,
          pdfUrl: pdfUrl,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 6. DataCite (Germany TIB / Global DOI Registry)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _dataciteDeSpec = InternationalRegistrySpec(
  id: 'datacite_de',
  defaultCountry: 'DE',
  supportedCountries: const <String>['DE', 'WO'],
  baseUrl: 'https://api.datacite.org/dois',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'query': query.query.trim(),
      'page[size]': '${query.pageSize}',
      'page[number]': '${query.page}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final meta = _asMap(decoded['meta']);
    final total = (meta['total'] as num?)?.toInt() ?? 0;
    final data = decoded['data'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in data) {
      if (raw is! Map) continue;
      final attrs = _asMap(raw['attributes']);
      final doi = _str(attrs['doi']) ?? _str(raw['id']);
      if (doi == null) continue;

      String? title;
      final rawTitles = attrs['titles'] as List<dynamic>?;
      if (rawTitles != null && rawTitles.isNotEmpty && rawTitles.first is Map) {
        title = stripHtmlTags(_str(_asMap(rawTitles.first)['title']));
      }
      title ??= doi;

      String? desc;
      final rawDescs = attrs['descriptions'] as List<dynamic>?;
      if (rawDescs != null && rawDescs.isNotEmpty && rawDescs.first is Map) {
        desc = stripHtmlTags(_str(_asMap(rawDescs.first)['description']));
      }

      final creators = <String>[];
      final rawCreators = attrs['creators'] as List<dynamic>?;
      if (rawCreators != null) {
        for (final c in rawCreators) {
          if (c is! Map) continue;
          final name = _str(c['name']);
          if (name != null && !creators.contains(name)) {
            creators.add(name);
          }
        }
      }

      final subjects = <String>[];
      final rawSubjects = attrs['subjects'] as List<dynamic>?;
      if (rawSubjects != null) {
        for (final s in rawSubjects) {
          if (s is! Map) continue;
          final term = _str(s['subject']);
          if (term != null && !subjects.contains(term)) {
            subjects.add(term);
          }
        }
      }

      final publisher = _str(attrs['publisher']);
      final pubYear = (attrs['publicationYear'] as num?)?.toInt();
      final pubDate = pubYear != null ? DateTime.utc(pubYear) : null;
      final sourceUrl = _str(attrs['url']) ?? 'https://doi.org/$doi';

      items.add(
        Patent(
          id: 'datacite_de:$doi',
          source: 'datacite_de',
          number: doi,
          country: 'DE',
          kind: _str(_asMap(attrs['types'])['resourceTypeGeneral']),
          title: title,
          abstract: desc,
          language: _langCode(_str(attrs['language'])) ?? 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: publisher != null
              ? List<String>.unmodifiable(<String>[publisher])
              : const <String>[],
          inventors: List<String>.unmodifiable(creators),
          ipc: List<String>.unmodifiable(subjects),
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 7. Europe PMC (EMBL-EBI UK/EU)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _europePmcSpec = InternationalRegistrySpec(
  id: 'europe_pmc',
  defaultCountry: 'EP',
  supportedCountries: const <String>['EP', 'GB'],
  baseUrl: 'https://www.ebi.ac.uk/europepmc/webservices/rest/search',
  supportsPdf: true,
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'query': query.query.trim(),
      'format': 'json',
      'pageSize': '${query.pageSize}',
      'resultType': 'core',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final total = (decoded['hitCount'] as num?)?.toInt() ?? 0;
    final resultList = _asMap(decoded['resultList']);
    final results = resultList['result'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in results) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final recordId = _str(map['pmid']) ??
          _str(map['pmcid']) ??
          _str(map['id']) ??
          _str(map['doi']);
      if (recordId == null) continue;
      final doi = _str(map['doi']);
      final title = stripHtmlTags(_str(map['title'])) ?? recordId;
      final abstractText = stripHtmlTags(_str(map['abstractText']));
      final authorStr = _str(map['authorString']);
      final authors = authorStr == null
          ? const <String>[]
          : List<String>.unmodifiable(
              authorStr
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty),
            );
      final journal = _str(_asMap(_asMap(map['journalInfo'])['journal'])['title']);
      final pubDate = _parseFlexibleDate(
        _str(map['firstPublicationDate']) ?? _str(map['pubYear']),
      );

      String? pdfUrl;
      String? fullUrl;
      final fullTextList =
          _asMap(map['fullTextUrlList'])['fullTextUrl'] as List<dynamic>?;
      if (fullTextList != null) {
        for (final entry in fullTextList) {
          if (entry is! Map) continue;
          final url = _str(entry['url']);
          final style = _str(entry['documentStyle'])?.toLowerCase();
          if (url == null) continue;
          fullUrl ??= url;
          if (style == 'pdf') {
            pdfUrl ??= url;
          }
        }
      }

      final src = _str(map['source']) ?? 'MED';
      final sourceUrl = fullUrl ?? 'https://europepmc.org/article/$src/$recordId';

      items.add(
        Patent(
          id: 'europe_pmc:$recordId',
          source: 'europe_pmc',
          number: doi ?? recordId,
          country: 'EP',
          kind: _str(map['pubType']),
          title: title,
          abstract: abstractText,
          language: _langCode(_str(map['language'])) ?? 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: journal != null
              ? List<String>.unmodifiable(<String>[journal])
              : const <String>[],
          inventors: authors,
          pdfUrl: pdfUrl,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 8. UKRI Gateway to Research (United Kingdom)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _ukriUkSpec = InternationalRegistrySpec(
  id: 'ukri_uk',
  defaultCountry: 'GB',
  supportedCountries: const <String>['GB'],
  baseUrl: 'https://gtr.ukri.org/api/search/project',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'term': query.query.trim(),
      'page': '${query.page}',
      'fetchSize': '${query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final bean = _asMap(decoded['facetedSearchResultBean']);
    final total = (bean['totalResults'] as num?)?.toInt() ?? 0;
    final results = bean['results'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in results) {
      if (raw is! Map) continue;
      final comp = _asMap(raw['projectComposition']);
      final project = _asMap(comp['project']);
      final rawId = _str(project['id']);
      final ref = _str(project['grantReference']) ?? rawId;
      if (ref == null) continue;
      final title = stripHtmlTags(_str(project['title'])) ?? ref;
      final abstractText = stripHtmlTags(
        _str(project['abstractText']) ?? _str(project['potentialImpactText']),
      );
      final leadOrg = _str(_asMap(comp['leadResearchOrganisation'])['name']);
      final startMs = _asMap(project['fund'])['start'];
      final pubDate = startMs is num
          ? DateTime.fromMillisecondsSinceEpoch(startMs.toInt(), isUtc: true)
          : null;

      items.add(
        Patent(
          id: 'ukri_uk:$ref',
          source: 'ukri_uk',
          number: ref,
          country: 'GB',
          kind: _str(project['grantCategory']) ?? 'UKRI',
          title: title,
          abstract: abstractText,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: _str(project['status']) ?? 'funded',
          pubDate: pubDate,
          applicants: leadOrg != null
              ? List<String>.unmodifiable(<String>[leadOrg])
              : const <String>[],
          sourceUrl:
              'https://gtr.ukri.org/projects?ref=${Uri.encodeQueryComponent(ref)}',
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 9. OpenAIRE (European Union Open Science Portal)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _openaireEuSpec = InternationalRegistrySpec(
  id: 'openaire_eu',
  defaultCountry: 'EP',
  supportedCountries: const <String>['EP', 'DE', 'FR', 'GB'],
  baseUrl: 'https://api.openaire.eu/search/publications',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'keywords': query.query.trim(),
      'format': 'json',
      'size': '${query.pageSize}',
      'page': '${query.page}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final response = _asMap(decoded['response']);
    final header = _asMap(response['header']);
    final total = int.tryParse(_oafText(header['total']) ?? '') ?? 0;
    final rawResults = _asMap(response['results'])['result'];
    final resultList =
        rawResults is List<dynamic> ? rawResults : <dynamic>[rawResults];
    final items = <Patent>[];

    for (final raw in resultList) {
      if (raw is! Map) continue;
      final metadata = _asMap(raw['metadata']);
      final entity = _asMap(metadata['oaf:entity']);
      final res = _asMap(entity['oaf:result']);
      if (res.isEmpty) continue;

      final objId = _oafText(_asMap(entity['oaf:header'])['dri:objIdentifier']) ??
          _oafText(res['pid']) ??
          _oafText(res['title']);
      if (objId == null) continue;
      final title = stripHtmlTags(_oafText(res['title'])) ?? objId;
      final desc = stripHtmlTags(_oafText(res['description']));
      final publisher = _oafText(res['publisher']);
      final authors = _oafTextList(res['creator']);
      final pubDate = _parseFlexibleDate(_oafText(res['dateofacceptance']));
      final doi = _extractOpenAireDoi(res['pid']);
      final sourceUrl = doi != null
          ? 'https://doi.org/$doi'
          : 'https://explore.openaire.eu/search/publication?articleId=${Uri.encodeQueryComponent(objId)}';

      items.add(
        Patent(
          id: 'openaire_eu:$objId',
          source: 'openaire_eu',
          number: doi ?? objId,
          country: 'EP',
          kind: 'EU-OPEN',
          title: title,
          abstract: desc,
          language: _langCode(_oafText(_asMap(res['language'])['@classname'])) ?? 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: publisher != null
              ? List<String>.unmodifiable(<String>[publisher])
              : const <String>[],
          inventors: authors,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 10. DOAJ (Sweden / 130+ Countries Open Access Journals)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _doajSpec = InternationalRegistrySpec(
  id: 'doaj',
  defaultCountry: 'SE',
  supportedCountries: const <String>['SE', 'GB', 'DE', 'FR', 'US', 'BR', 'JP', 'CN'],
  baseUrl: 'https://doaj.org/api/search/articles',
  buildSearchUri: (query, {required baseUrl}) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final encodedQuery = Uri.encodeComponent(query.query.trim());
    return Uri.parse('$cleanBase/$encodedQuery').replace(
      queryParameters: <String, String>{
        'page': '${query.page}',
        'pageSize': '${query.pageSize}',
      },
    );
  },
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final total = (decoded['total'] as num?)?.toInt() ?? 0;
    final rawResults =
        decoded['results'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rawResults) {
      if (raw is! Map) continue;
      final bibjson = _asMap(raw['bibjson']);
      if (bibjson.isEmpty) continue;
      final rawId = _str(raw['id']) ?? _str(bibjson['title']);
      if (rawId == null) continue;

      String? doi;
      final rawIdentifiers = bibjson['identifier'] as List<dynamic>?;
      if (rawIdentifiers != null) {
        for (final entry in rawIdentifiers) {
          if (entry is! Map) continue;
          if (_str(entry['type'])?.toLowerCase() == 'doi') {
            doi = _str(entry['id']);
            break;
          }
        }
      }

      String? fulltextUrl;
      final rawLinks = bibjson['link'] as List<dynamic>?;
      if (rawLinks != null) {
        for (final l in rawLinks) {
          if (l is! Map) continue;
          fulltextUrl ??= _str(l['url']);
        }
      }

      final journal = _asMap(bibjson['journal']);
      final rawCountry = _str(journal['country'])?.toUpperCase();
      final country =
          (rawCountry != null && RegExp(r'^[A-Z]{2}$').hasMatch(rawCountry))
              ? rawCountry
              : 'SE';
      final publisher = _str(journal['publisher']);
      final title = stripHtmlTags(_str(bibjson['title'])) ?? (doi ?? rawId);
      final abstractText = stripHtmlTags(_str(bibjson['abstract']));
      final year = _parseFlexibleDate(_str(bibjson['year']));

      final authors = <String>[];
      final rawAuthors = bibjson['author'] as List<dynamic>?;
      if (rawAuthors != null) {
        for (final a in rawAuthors) {
          if (a is! Map) continue;
          final name = _str(a['name']);
          if (name != null && !authors.contains(name)) authors.add(name);
        }
      }

      final subjects = <String>[];
      final rawSubjects = bibjson['subject'] as List<dynamic>?;
      if (rawSubjects != null) {
        for (final s in rawSubjects) {
          if (s is! Map) continue;
          final term = _str(s['term']);
          if (term != null && !subjects.contains(term)) subjects.add(term);
        }
      }

      items.add(
        Patent(
          id: 'doaj:${doi ?? rawId}',
          source: 'doaj',
          number: doi ?? rawId,
          country: country,
          kind: 'DOAJ',
          title: title,
          abstract: abstractText,
          language: _langCode(_firstString(journal['language'])) ?? 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: year,
          applicants: publisher != null
              ? List<String>.unmodifiable(<String>[publisher])
              : const <String>[],
          inventors: List<String>.unmodifiable(authors),
          ipc: List<String>.unmodifiable(subjects),
          sourceUrl: fulltextUrl ??
              (doi != null ? 'https://doi.org/$doi' : 'https://doaj.org/article/$rawId'),
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 11. CiNii Research (Japan National Institute of Informatics)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _ciniiJpSpec = InternationalRegistrySpec(
  id: 'cinii_jp',
  defaultCountry: 'JP',
  supportedCountries: const <String>['JP'],
  baseUrl: 'https://cir.nii.ac.jp/opensearch/all',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'format': 'json',
      'count': '${query.pageSize}',
      'start': '${((query.page - 1) * query.pageSize) + 1}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final total =
        int.tryParse(decoded['opensearch:totalResults']?.toString() ?? '') ??
            0;
    final rawItems = decoded['items'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final linkUrl = _str(_asMap(map['link'])['@id']) ?? _str(map['@id']);
      if (linkUrl == null) continue;
      final crid = linkUrl.split('/').where((s) => s.isNotEmpty).lastOrNull ??
          linkUrl.hashCode.toString();
      final title = stripHtmlTags(_str(map['title'])) ?? crid;
      final desc = stripHtmlTags(_str(map['description']));
      final creators = _stringList(map['dc:creator']);
      final subjects = _stringList(map['dc:subject']);
      final pubDate = _parseFlexibleDate(
        _str(map['prism:publicationDate']) ?? _str(map['dc:date']),
      );

      items.add(
        Patent(
          id: 'cinii_jp:$crid',
          source: 'cinii_jp',
          number: crid,
          country: 'JP',
          kind: _firstString(map['dc:type']) ?? 'CINII',
          title: title,
          abstract: desc,
          language: RegExp(r'[\u3040-\u30FF\u4E00-\u9FFF]').hasMatch(title)
              ? 'ja'
              : 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          inventors: creators,
          ipc: subjects,
          sourceUrl: linkUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 12. Open Government Canada (Canada)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _openCanadaSpec = InternationalRegistrySpec(
  id: 'open_canada',
  defaultCountry: 'CA',
  supportedCountries: const <String>['CA'],
  baseUrl: 'https://open.canada.ca/data/en/api/3/action/package_search',
  supportsPdf: true,
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'rows': '${query.pageSize}',
      'start': '${(query.page - 1) * query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final result = _asMap(decoded['result']);
    final total = (result['count'] as num?)?.toInt() ?? 0;
    final rows = result['results'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rows) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final id = _str(map['id']) ?? _str(map['name']);
      if (id == null) continue;
      final title = stripHtmlTags(_str(map['title'])) ?? id;
      final notes = stripHtmlTags(_str(map['notes']));
      final org = _str(_asMap(map['organization'])['title']);
      final pubDate = _parseFlexibleDate(_str(map['metadata_modified']));

      final tags = <String>[];
      final rawTags = map['tags'] as List<dynamic>?;
      if (rawTags != null) {
        for (final t in rawTags) {
          if (t is! Map) continue;
          final name = _str(t['display_name']) ?? _str(t['name']);
          if (name != null && !tags.contains(name)) tags.add(name);
        }
      }

      String? pdfUrl;
      final rawRes = map['resources'] as List<dynamic>?;
      if (rawRes != null) {
        for (final r in rawRes) {
          if (r is! Map) continue;
          final fmt = _str(r['format'])?.toUpperCase() ?? '';
          final url = _str(r['url']);
          if (url != null && (fmt == 'PDF' || url.toLowerCase().endsWith('.pdf'))) {
            pdfUrl = url;
            break;
          }
        }
      }

      items.add(
        Patent(
          id: 'open_canada:$id',
          source: 'open_canada',
          number: id,
          country: 'CA',
          kind: _str(map['type']) ?? 'DATASET',
          title: title,
          abstract: notes,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: org != null
              ? List<String>.unmodifiable(<String>[org])
              : const <String>[],
          ipc: List<String>.unmodifiable(tags),
          pdfUrl: pdfUrl,
          sourceUrl: 'https://open.canada.ca/data/en/dataset/$id',
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 13. CSIRO Data Access Portal (Australia)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _csiroAuSpec = InternationalRegistrySpec(
  id: 'csiro_au',
  defaultCountry: 'AU',
  supportedCountries: const <String>['AU'],
  baseUrl: 'https://data.csiro.au/dap/ws/v2/collections',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'rpp': '${query.pageSize}',
      'p': '${query.page}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final total =
        int.tryParse(decoded['totalResults']?.toString() ?? '') ?? 0;
    final rawCols =
        decoded['dataCollections'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in rawCols) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final colId = map['dataCollectionId']?.toString().trim();
      final doi = _str(map['doi']);
      final key = colId ?? doi;
      if (key == null) continue;
      final title = stripHtmlTags(_str(map['title'])) ?? key;
      final desc = stripHtmlTags(_str(map['description']));
      final contributors = _uniqueStrings(<String?>[
        _str(map['leadResearcher']),
        ..._stringList(map['contributors']),
      ]);
      final pubDate = _parseFlexibleDate(_str(map['published']));
      final sourceUrl = _str(_asMap(map['landingPage'])['href']) ??
          'https://data.csiro.au/collection/csiro:$key';

      items.add(
        Patent(
          id: 'csiro_au:$key',
          source: 'csiro_au',
          number: doi ?? 'CSIRO-$key',
          country: 'AU',
          kind: _str(map['collectionType']) ?? 'CSIRO',
          title: title,
          abstract: desc,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          inventors: contributors,
          sourceUrl: sourceUrl,
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 14. Internet Archive (US / Global Patent & Technical Documents)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _internetArchiveSpec =
    InternationalRegistrySpec(
  id: 'internet_archive',
  defaultCountry: 'US',
  supportedCountries: const <String>['US', 'WO'],
  baseUrl: 'https://archive.org/advancedsearch.php',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': query.query.trim(),
      'fl[]': 'identifier,title,description,creator,date',
      'rows': '${query.pageSize}',
      'page': '${query.page}',
      'output': 'json',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final response = _asMap(decoded['response']);
    final total = (response['numFound'] as num?)?.toInt() ?? 0;
    final docs = response['docs'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in docs) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final identifier = _str(map['identifier']);
      if (identifier == null) continue;
      final title = stripHtmlTags(_firstString(map['title'])) ?? identifier;
      final desc = stripHtmlTags(_firstString(map['description']));
      final creators = _stringList(map['creator']);
      final pubDate = _parseFlexibleDate(_firstString(map['date']));

      items.add(
        Patent(
          id: 'internet_archive:$identifier',
          source: 'internet_archive',
          number: identifier,
          country: 'US',
          kind: 'ARCHIVE',
          title: title,
          abstract: desc,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'archived',
          pubDate: pubDate,
          inventors: creators,
          sourceUrl: 'https://archive.org/details/$identifier',
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// 15. PLOS (US / Global Open Access Science)
// ---------------------------------------------------------------------------
final InternationalRegistrySpec _plosSpec = InternationalRegistrySpec(
  id: 'plos',
  defaultCountry: 'US',
  supportedCountries: const <String>['US', 'WO'],
  baseUrl: 'https://api.plos.org/search',
  buildSearchUri: (query, {required baseUrl}) => Uri.parse(baseUrl).replace(
    queryParameters: <String, String>{
      'q': 'title:${query.query.trim()} OR abstract:${query.query.trim()}',
      'wt': 'json',
      'rows': '${query.pageSize}',
      'start': '${(query.page - 1) * query.pageSize}',
    },
  ),
  parseSearchResponse: (body, {required page, required pageSize}) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      return _emptyResult(page, pageSize);
    }
    final response = _asMap(decoded['response']);
    final total = (response['numFound'] as num?)?.toInt() ?? 0;
    final docs = response['docs'] as List<dynamic>? ?? const <dynamic>[];
    final items = <Patent>[];

    for (final raw in docs) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final doi = _str(map['id']);
      if (doi == null) continue;
      final title = stripHtmlTags(_str(map['title_display'])) ?? doi;
      final abstractText = stripHtmlTags(_firstString(map['abstract']));
      final authors = _stringList(map['author_display']);
      final journal = _str(map['journal']);
      final pubDate = _parseFlexibleDate(_str(map['publication_date']));

      items.add(
        Patent(
          id: 'plos:$doi',
          source: 'plos',
          number: doi,
          country: 'US',
          kind: _str(map['article_type']) ?? 'PLOS',
          title: title,
          abstract: abstractText,
          language: 'en',
          status: PatentStatus.active,
          statusRaw: 'published',
          pubDate: pubDate,
          applicants: journal != null
              ? List<String>.unmodifiable(<String>[journal])
              : const <String>[],
          inventors: authors,
          sourceUrl: 'https://doi.org/$doi',
        ),
      );
    }

    return SearchResult(
      items: List<Patent>.unmodifiable(items),
      totalCount: total > 0 ? total : items.length,
      page: page,
      pageSize: pageSize,
      hasMore: (page * pageSize) < total && items.isNotEmpty,
    );
  },
);

// ---------------------------------------------------------------------------
// Shared JSON parsing helpers
// ---------------------------------------------------------------------------
SearchResult _emptyResult(int page, int pageSize) {
  return SearchResult(
    items: const <Patent>[],
    totalCount: 0,
    page: page,
    pageSize: pageSize,
    hasMore: false,
  );
}

Map<String, dynamic> _asMap(Object? raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return const <String, dynamic>{};
}

String? _str(Object? raw) {
  if (raw == null) return null;
  if (raw is String) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

String? _firstString(Object? raw) {
  if (raw is String) return _str(raw);
  if (raw is List) {
    for (final entry in raw) {
      final val = _str(entry?.toString());
      if (val != null) return val;
    }
  }
  return null;
}

List<String> _stringList(Object? raw) {
  if (raw == null) return const <String>[];
  if (raw is String) {
    final parts = raw
        .split(RegExp(r'\s*[;|]\s*'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return List<String>.unmodifiable(parts);
  }
  if (raw is List) {
    final seen = <String>{};
    final out = <String>[];
    for (final entry in raw) {
      final s = entry?.toString().trim();
      if (s != null && s.isNotEmpty && seen.add(s)) {
        out.add(s);
      }
    }
    return List<String>.unmodifiable(out);
  }
  return const <String>[];
}

List<String> _uniqueStrings(List<String?> values) {
  final seen = <String>{};
  final out = <String>[];
  for (final v in values) {
    final trimmed = v?.trim();
    if (trimmed != null && trimmed.isNotEmpty && seen.add(trimmed)) {
      out.add(trimmed);
    }
  }
  return List<String>.unmodifiable(out);
}

DateTime? _parseFlexibleDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final trimmed = raw.trim();
  final iso = DateTime.tryParse(trimmed);
  if (iso != null) {
    return iso.isUtc ? iso : DateTime.utc(iso.year, iso.month, iso.day);
  }
  final yearMatch = RegExp(r'\b(19|20)\d{2}\b').firstMatch(trimmed);
  if (yearMatch != null) {
    final year = int.tryParse(yearMatch.group(0)!);
    if (year != null) return DateTime.utc(year);
  }
  return null;
}

String? _langCode(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final lower = raw.trim().toLowerCase();
  if (lower == 'english' || lower == 'eng' || lower == 'en') return 'en';
  if (lower == 'russian' || lower == 'rus' || lower == 'ru') return 'ru';
  if (lower == 'french' || lower == 'fra' || lower == 'fre' || lower == 'fr') {
    return 'fr';
  }
  if (lower == 'german' || lower == 'deu' || lower == 'ger' || lower == 'de') {
    return 'de';
  }
  if (lower == 'japanese' || lower == 'jpn' || lower == 'ja') return 'ja';
  if (lower == 'chinese' || lower == 'zho' || lower == 'chi' || lower == 'zh') {
    return 'zh';
  }
  if (lower == 'korean' || lower == 'kor' || lower == 'ko') return 'ko';
  if (lower == 'spanish' || lower == 'spa' || lower == 'es') return 'es';
  if (lower.length >= 2) return lower.substring(0, 2);
  return null;
}

PatentStatus _mapTrialStatus(String? raw) {
  final upper = raw?.trim().toUpperCase() ?? '';
  if (upper.contains('RECRUITING') ||
      upper.contains('ACTIVE') ||
      upper == 'COMPLETED') {
    return PatentStatus.active;
  }
  if (upper.contains('TERMINATED') ||
      upper.contains('WITHDRAWN') ||
      upper.contains('SUSPENDED')) {
    return PatentStatus.revoked;
  }
  return PatentStatus.pending;
}

String? _oafText(Object? raw) {
  if (raw == null) return null;
  if (raw is String) return _str(raw);
  if (raw is num) return raw.toString();
  if (raw is Map) {
    final dollar = raw[r'$'] ?? raw['text'] ?? raw['@value'];
    if (dollar != null) return _str(dollar.toString());
  }
  if (raw is List) {
    for (final entry in raw) {
      final text = _oafText(entry);
      if (text != null) return text;
    }
  }
  return null;
}

List<String> _oafTextList(Object? raw) {
  if (raw == null) return const <String>[];
  if (raw is List) {
    final out = <String>[];
    for (final entry in raw) {
      final text = _oafText(entry);
      if (text != null && !out.contains(text)) out.add(text);
    }
    return List<String>.unmodifiable(out);
  }
  final single = _oafText(raw);
  return single != null
      ? List<String>.unmodifiable(<String>[single])
      : const <String>[];
}

String? _extractOpenAireDoi(Object? rawPid) {
  final entries = rawPid is List ? rawPid : <Object?>[rawPid];
  for (final entry in entries) {
    if (entry is Map) {
      final classId = entry['@classid']?.toString().toLowerCase();
      final val = _oafText(entry);
      if (val != null && (classId == 'doi' || val.startsWith('10.'))) {
        return val;
      }
    }
  }
  return null;
}
