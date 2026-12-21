import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _StubCopyrightProvider implements CopyrightProvider {
  _StubCopyrightProvider({
    required this.id,
    required this.onSearch,
  });

  @override
  final String id;

  final Future<List<CopyrightWork>> Function(
    String query,
    int limit,
    CancellationToken? cancelToken,
  ) onSearch;

  @override
  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  }) =>
      onSearch(query, limit, cancelToken);
}

void main() {
  group('CopyrightWork model', () {
    test('supports JSON roundtrip, copyWith, and value equality', () {
      final work = CopyrightWork(
        id: 'crossref:10.1000/xyz',
        source: 'crossref',
        title: 'Neural Patent Indexing',
        authors: const <String>['Alice Smith', 'Bob Jones'],
        publisher: 'IEEE',
        publishedDate: DateTime.utc(2024, 3, 10),
        registrationNumber: 'REG-42',
        doi: '10.1000/xyz',
        isbn: '9780123456789',
        type: CopyrightWorkType.article,
        abstractText: 'Compact neural indexing.',
        url: 'https://doi.org/10.1000/xyz',
        country: 'US',
        license: 'CC-BY-4.0',
      );

      final roundtrip = CopyrightWork.fromJson(work.toJson());
      expect(roundtrip, equals(work));
      expect(roundtrip.hashCode, equals(work.hashCode));

      final updated = work.copyWith(type: CopyrightWorkType.software);
      expect(updated.type, equals(CopyrightWorkType.software));
      expect(updated.title, equals(work.title));
    });

    test('CopyrightWorkType.fromString maps Russian and English categories', () {
      expect(
        CopyrightWorkType.fromString('Программа для ЭВМ'),
        equals(CopyrightWorkType.software),
      );
      expect(
        CopyrightWorkType.fromString('База данных'),
        equals(CopyrightWorkType.database),
      );
      expect(
        CopyrightWorkType.fromString('journal-article'),
        equals(CopyrightWorkType.article),
      );
      expect(
        CopyrightWorkType.fromString('monograph'),
        equals(CopyrightWorkType.book),
      );
      expect(
        CopyrightWorkType.fromString('other-unknown'),
        equals(CopyrightWorkType.unknown),
      );
    });
  });

  group('CrossRefCopyrightProvider', () {
    test('parses recorded CrossRef JSON fixture and sends query params', () async {
      final fixture =
          await File('test/fixtures/crossref_search.json').readAsString();

      Uri? capturedUri;
      String? capturedUa;
      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedUa = request.headers['User-Agent'];
        return http.Response.bytes(
          utf8.encode(fixture),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final provider = CrossRefCopyrightProvider(
        rawClient: client,
        mailto: 'research@example.org',
      );
      addTearDown(provider.dispose);

      final results = await provider.search('quantized neural', limit: 5);
      expect(capturedUri?.path, equals('/works'));
      expect(capturedUri?.queryParameters['query'], equals('quantized neural'));
      expect(capturedUri?.queryParameters['rows'], equals('5'));
      expect(
        capturedUri?.queryParameters['mailto'],
        equals('research@example.org'),
      );
      expect(capturedUa, contains('research@example.org'));

      expect(results, hasLength(2));

      final first = results[0];
      expect(first.id, equals('crossref:10.1109/tnnls.2023.1004210'));
      expect(first.source, equals('crossref'));
      expect(
        first.title,
        equals(
          'Quantized Convolutional Neural Networks for Edge Patent Classification',
        ),
      );
      expect(first.authors, equals(const <String>['Elena Smirnova', 'Marcus Chen']));
      expect(
        first.publisher,
        equals('Institute of Electrical and Electronics Engineers (IEEE)'),
      );
      expect(first.publishedDate, equals(DateTime.utc(2023, 5, 14)));
      expect(first.doi, equals('10.1109/tnnls.2023.1004210'));
      expect(first.type, equals(CopyrightWorkType.article));
      expect(
        first.abstractText,
        equals(
          'We present an 8-bit quantized convolutional architecture for fast prior-art document retrieval.',
        ),
      );
      expect(first.license, equals('https://creativecommons.org/licenses/by/4.0/'));

      final second = results[1];
      expect(second.type, equals(CopyrightWorkType.book));
      expect(second.isbn, equals('9783031123456'));
      expect(second.publishedDate, equals(DateTime.utc(2022, 1, 1)));
    });

    test('throws ProviderCancelledException when token is cancelled', () async {
      final provider = CrossRefCopyrightProvider(
        rawClient: MockClient((_) async => http.Response('{}', 200)),
      );
      addTearDown(provider.dispose);

      final token = CancellationToken()..cancel();
      await expectLater(
        () => provider.search('neural', cancelToken: token),
        throwsA(isA<ProviderCancelledException>()),
      );
    });

    test('throws ProviderException on HTTP 400 error', () async {
      final provider = CrossRefCopyrightProvider(
        httpClient: ResilientHttpClient(
          client: MockClient((_) async => http.Response('Bad request', 400)),
          maxRetries: 0,
        ),
      );
      addTearDown(provider.dispose);

      await expectLater(
        () => provider.search('neural'),
        throwsA(isA<ProviderException>()),
      );
    });
  });

  group('OpenLibraryCopyrightProvider', () {
    test('parses recorded OpenLibrary search.json fixture', () async {
      final fixture =
          await File('test/fixtures/openlibrary_search.json').readAsString();

      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response.bytes(
          utf8.encode(fixture),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final provider = OpenLibraryCopyrightProvider(rawClient: client);
      addTearDown(provider.dispose);

      final results = await provider.search('patent search', limit: 10);
      expect(capturedUri?.path, equals('/search.json'));
      expect(capturedUri?.queryParameters['q'], equals('patent search'));
      expect(capturedUri?.queryParameters['limit'], equals('10'));

      expect(results, hasLength(2));

      final first = results[0];
      expect(first.id, equals('openlibrary:/works/OL27482W'));
      expect(first.source, equals('openlibrary'));
      expect(
        first.title,
        equals('Deep Learning for Information Retrieval: Principles and Patent Search'),
      );
      expect(
        first.authors,
        equals(const <String>['Alice Johnson', 'Dmitry Sokolov']),
      );
      expect(first.publisher, equals('MIT Press'));
      expect(first.publishedDate, equals(DateTime.utc(2021)));
      expect(first.isbn, equals('9780262045674'));
      expect(first.type, equals(CopyrightWorkType.book));
      expect(
        first.abstractText,
        equals('Modern neural retrieval blends dense embeddings with lexical BM25 scoring.'),
      );
      expect(first.url, equals('https://openlibrary.org/works/OL27482W'));

      final second = results[1];
      expect(second.publishedDate, equals(DateTime.utc(2020)));
      expect(second.abstractText, startsWith('Subjects:'));
    });

    test('returns empty list on blank query without HTTP call', () async {
      var called = false;
      final provider = OpenLibraryCopyrightProvider(
        rawClient: MockClient((_) async {
          called = true;
          return http.Response('{}', 200);
        }),
      );
      addTearDown(provider.dispose);

      final results = await provider.search('   ');
      expect(results, isEmpty);
      expect(called, isFalse);
    });
  });

  group('RospatentSoftwareProvider', () {
    test('loads FIPS software & database CSV fixture and searches by keyword and registration number', () async {
      final provider = RospatentSoftwareProvider(
        dumpPaths: const <String>['test/fixtures/rospatent_software_sample.csv'],
      );

      final bm25Hits = await provider.search('BM25');
      expect(provider.recordCount, equals(3));
      expect(bm25Hits, hasLength(1));
      expect(bm25Hits.first.registrationNumber, equals('2024610123'));
      expect(bm25Hits.first.type, equals(CopyrightWorkType.software));
      expect(
        bm25Hits.first.authors,
        equals(const <String>['Иванов И.И.', 'Петрова А.С.']),
      );
      expect(bm25Hits.first.publisher, equals('ООО «ТехноПоиск»'));
      expect(bm25Hits.first.publishedDate, equals(DateTime.utc(2024, 2, 15)));
      expect(bm25Hits.first.country, equals('RU'));

      final dbHits = await provider.search('2023620456');
      expect(dbHits, hasLength(1));
      expect(dbHits.first.type, equals(CopyrightWorkType.database));
      expect(dbHits.first.title, contains('Корпус двуязычных'));

      final enHits = await provider.search('patentability');
      expect(enHits, hasLength(1));
      expect(enHits.first.license, equals('MIT'));
      expect(enHits.first.registrationNumber, equals('2024610789'));
    });

    test('parses comma-delimited CSV with UTF-8 BOM via fromCsv factory', () {
      const csv = '\uFEFFregistration_number,type,title,authors,right_holders,registration_date\n'
          '2025610001,software,"Vector Index Engine","Kim A.","Search Corp",2025-01-20\n';
      final provider = RospatentSoftwareProvider.fromCsv(csv);
      expect(provider.recordCount, equals(1));
      expect(provider.works.first.publishedDate, equals(DateTime.utc(2025, 1, 20)));
      expect(provider.works.first.type, equals(CopyrightWorkType.software));
    });
  });

  group('FederatedCopyrightSearchService', () {
    test('merges concurrent provider results, deduplicates by DOI, and isolates failures', () async {
      final crossrefJson =
          await File('test/fixtures/crossref_search.json').readAsString();
      final openLibraryJson =
          await File('test/fixtures/openlibrary_search.json').readAsString();

      final crossref = CrossRefCopyrightProvider(
        rawClient: MockClient(
          (_) async => http.Response.bytes(utf8.encode(crossrefJson), 200),
        ),
      );
      final openLibrary = OpenLibraryCopyrightProvider(
        rawClient: MockClient(
          (_) async => http.Response.bytes(utf8.encode(openLibraryJson), 200),
        ),
      );
      final rospatent = RospatentSoftwareProvider.fromCsv(
        await File('test/fixtures/rospatent_software_sample.csv')
            .readAsString(),
      );
      final duplicateStub = _StubCopyrightProvider(
        id: 'duplicate_stub',
        onSearch: (query, limit, cancelToken) async => const <CopyrightWork>[
          CopyrightWork(
            id: 'dup:1',
            source: 'duplicate_stub',
            title: 'Duplicate DOI paper',
            doi: '10.1109/tnnls.2023.1004210',
            type: CopyrightWorkType.article,
          ),
        ],
      );
      final failingStub = _StubCopyrightProvider(
        id: 'failing_stub',
        onSearch: (query, limit, cancelToken) async {
          throw const ProviderException(
            'Upstream timeout',
            providerId: 'failing_stub',
          );
        },
      );

      addTearDown(crossref.dispose);
      addTearDown(openLibrary.dispose);

      final service = FederatedCopyrightSearchService(
        <CopyrightProvider>[
          crossref,
          openLibrary,
          rospatent,
          duplicateStub,
          failingStub,
        ],
      );

      final result = await service.search('neural');
      expect(result.hasErrors, isTrue);
      expect(result.isPartial, isTrue);
      expect(result.providerErrors, hasLength(1));
      expect(result.providerErrors.first.providerId, equals('failing_stub'));
      expect(
        result.succeededProviders,
        containsAll(<String>[
          'crossref',
          'openlibrary',
          'rospatent_software',
          'duplicate_stub',
        ]),
      );
      // 2 from CrossRef + 2 from OpenLibrary + 1 from Rospatent + 0 new from duplicateStub
      expect(result.items.where((w) => w.doi == '10.1109/tnnls.2023.1004210'), hasLength(1));
      expect(result.items.any((w) => w.source == 'rospatent_software'), isTrue);
      expect(result.items.length, equals(5));
    });

    test('propagates ProviderCancelledException instead of swallowing it', () async {
      final cancellingStub = _StubCopyrightProvider(
        id: 'cancelling',
        onSearch: (query, limit, cancelToken) async {
          throw const ProviderCancelledException.forProvider(
            providerId: 'cancelling',
          );
        },
      );
      final service = FederatedCopyrightSearchService(
        <CopyrightProvider>[cancellingStub],
      );

      await expectLater(
        () => service.search('neural'),
        throwsA(isA<ProviderCancelledException>()),
      );
    });
  });
}
