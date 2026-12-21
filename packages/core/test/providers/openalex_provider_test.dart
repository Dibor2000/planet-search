import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

String _readFixture(String name) {
  final direct = File('test/fixtures/$name');
  if (direct.existsSync()) {
    return direct.readAsStringSync();
  }
  return File('packages/core/test/fixtures/$name').readAsStringSync();
}

void main() {
  group('OpenAlexOnlineProvider', () {
    late String searchJson;
    late String singleWorkJson;

    setUpAll(() {
      searchJson = _readFixture('openalex_search.json');
      final decoded = jsonDecode(searchJson) as Map<String, dynamic>;
      final firstWork = (decoded['results'] as List<dynamic>).first;
      singleWorkJson = jsonEncode(firstWork);
    });

    test('declares expected providerId and capabilities', () {
      final provider = OpenAlexOnlineProvider(
        rawClient: MockClient((_) async => http.Response(searchJson, 200)),
      );
      addTearDown(provider.close);

      expect(provider.id, equals('openalex'));
      expect(provider.capabilities.supportsSearch, isTrue);
      expect(provider.capabilities.supportsDetails, isTrue);
      expect(provider.capabilities.supportsImages, isFalse);
      expect(provider.capabilities.supportsPdf, isTrue);
    });

    test('searches OpenAlex with Polite Pool User-Agent and maps all fields',
        () async {
      late Uri capturedUri;
      late Map<String, String> capturedHeaders;

      final client = MockClient((request) async {
        capturedUri = request.url;
        capturedHeaders = request.headers;
        return http.Response(searchJson, 200);
      });

      final provider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final result = await provider.search(
        SearchQuery(
          query: 'solid state electrolyte',
          countries: const <String>['WO', 'EP', 'US', 'RU'],
          dateFrom: DateTime.utc(2020, 1, 1),
          dateTo: DateTime.utc(2024, 12, 31),
          page: 1,
          pageSize: 10,
        ),
      );

      expect(capturedUri.path, equals('/works'));
      expect(
        capturedUri.queryParameters['search'],
        equals('solid state electrolyte'),
      );
      expect(capturedUri.queryParameters['per-page'], equals('10'));
      expect(capturedUri.queryParameters['page'], equals('1'));
      // Broad >2 country list should not restrict search, while publication_year is applied.
      expect(
        capturedUri.queryParameters['filter'],
        equals('publication_year:2020-2024'),
      );
      expect(
        capturedHeaders['User-Agent'],
        equals(OpenAlexOnlineProvider.defaultUserAgent),
      );
      expect(capturedHeaders['Accept'], equals('application/json'));

      expect(result.totalCount, equals(42));
      expect(result.page, equals(1));
      expect(result.pageSize, equals(10));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(2));

      final first = result.items[0];
      expect(first.id, equals('openalex:W2741809807'));
      expect(first.source, equals('openalex'));
      expect(first.number, equals('W2741809807'));
      expect(
        first.title,
        equals('Solid-state sulfide electrolytes for high-energy lithium batteries'),
      );
      expect(
        first.abstract,
        equals(
          'A solid-state sulfide electrolyte improves lithium battery safety and electrolyte conductivity.',
        ),
      );
      expect(first.inventors, equals(const <String>['Elena Vance', 'Marcus Chen']));
      expect(
        first.applicants,
        equals(const <String>['MIT Materials Lab', 'TU Munich']),
      );
      expect(first.country, equals('US'));
      expect(first.pubDate, equals(DateTime.utc(2023, 5, 15)));
      expect(
        first.pdfUrl,
        equals('https://example.org/papers/solid-state-electrolyte.pdf'),
      );
      expect(
        first.sourceUrl,
        equals('https://doi.org/10.1038/s41560-023-01234-5'),
      );
      expect(
        first.ipc,
        equals(const <String>['Solid-state electrolyte', 'Lithium-ion battery']),
      );
      expect(first.citations, hasLength(2));
      expect(first.citations.first.number, equals('W2100837269'));
      expect(first.citations.first.isNpl, isTrue);
      expect(first.kind, equals('article'));
      expect(first.status, equals(PatentStatus.active));

      final second = result.items[1];
      expect(second.id, equals('openalex:W3112233445'));
      expect(
        second.title,
        equals('Polymer separator membrane for electrochemical cells'),
      );
      expect(
        second.abstract,
        equals('Separator membrane with high thermal stability.'),
      );
      expect(second.country, equals('RU'));
      expect(second.pdfUrl, equals('https://arxiv.org/pdf/2211.00123'));
      expect(second.sourceUrl, equals('https://openalex.org/W3112233445'));
      expect(second.kind, equals('preprint'));
      expect(second.status, equals(PatentStatus.active));
    });

    test('groups bilingual Cyrillic+Latin search queries with OR and supports small country subset',
        () async {
      late Uri capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(searchJson, 200);
      });

      final provider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      await provider.search(
        const SearchQuery(
          query: 'литий ионный аккумулятор lithium ion battery',
          countries: <String>['RU'],
        ),
      );

      expect(
        capturedUri.queryParameters['search'],
        equals('(lithium ion battery) OR (литий ионный аккумулятор)'),
      );
      expect(
        capturedUri.queryParameters['filter'],
        equals('authorships.countries:RU'),
      );
    });

    test('reconstructAbstract handles null, empty, and sparse maps', () {
      expect(OpenAlexOnlineProvider.reconstructAbstract(null), isNull);
      expect(
        OpenAlexOnlineProvider.reconstructAbstract(<String, dynamic>{}),
        isNull,
      );
      expect(
        OpenAlexOnlineProvider.reconstructAbstract(<String, dynamic>{
          'world': <int>[5],
          'Hello': <int>[0],
        }),
        equals('Hello world'),
      );
    });

    test('getDetails, getPdfUrl, and getImages behave as expected', () async {
      final requestedPaths = <String>[];
      final client = MockClient((request) async {
        requestedPaths.add(request.url.path);
        if (request.url.path.endsWith('/W2741809807')) {
          return http.Response(singleWorkJson, 200);
        }
        return http.Response('{"error":"not found"}', 404);
      });

      final provider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final details = await provider.getDetails('openalex:W2741809807');
      expect(details, isNotNull);
      expect(details!.id, equals('openalex:W2741809807'));
      expect(
        details.pdfUrl,
        equals('https://example.org/papers/solid-state-electrolyte.pdf'),
      );

      final missing = await provider.getDetails('https://openalex.org/W999999');
      expect(missing, isNull);

      final pdfUrl = await provider.getPdfUrl('W2741809807');
      expect(
        pdfUrl,
        equals('https://example.org/papers/solid-state-electrolyte.pdf'),
      );

      final images = await provider.getImages('W2741809807');
      expect(images, isEmpty);
      expect(
        requestedPaths,
        equals(const <String>[
          '/works/W2741809807',
          '/works/W999999',
          '/works/W2741809807',
        ]),
      );
    });

    test('throws ProviderException on HTTP errors and malformed JSON', () async {
      final errorProvider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(
          client: MockClient((_) async => http.Response('Server Error', 503)),
          maxRetries: 0,
          providerId: OpenAlexOnlineProvider.providerId,
        ),
      );
      await expectLater(
        () => errorProvider.search(const SearchQuery(query: 'battery')),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.providerId, 'providerId', 'openalex')
              .having((e) => e.statusCode, 'statusCode', 503),
        ),
      );

      final badJsonProvider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(
          client: MockClient((_) async => http.Response('not-json', 200)),
          maxRetries: 0,
          providerId: OpenAlexOnlineProvider.providerId,
        ),
      );
      await expectLater(
        () => badJsonProvider.getDetails('W2741809807'),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.providerId, 'providerId', 'openalex'),
        ),
      );
    });

    test('honors CancellationToken before and during calls', () async {
      final token = CancellationToken()..cancel();
      var called = false;
      final provider = OpenAlexOnlineProvider(
        httpClient: ResilientHttpClient(
          client: MockClient((_) async {
            called = true;
            return http.Response(searchJson, 200);
          }),
          maxRetries: 0,
        ),
      );

      await expectLater(
        () => provider.search(
          const SearchQuery(query: 'battery'),
          cancelToken: token,
        ),
        throwsA(isA<ProviderCancelledException>()),
      );
      await expectLater(
        () => provider.getDetails('W2741809807', cancelToken: token),
        throwsA(isA<ProviderCancelledException>()),
      );
      await expectLater(
        () => provider.getImages('W2741809807', cancelToken: token),
        throwsA(isA<ProviderCancelledException>()),
      );
      await expectLater(
        () => provider.getPdfUrl('W2741809807', cancelToken: token),
        throwsA(isA<ProviderCancelledException>()),
      );
      expect(called, isFalse);
    });
  });
}
