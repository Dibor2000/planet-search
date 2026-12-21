import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('CustomSiteSource', () {
    test('supports JSON roundtrip, copyWith, and value equality', () {
      const source = CustomSiteSource(
        id: 'lens',
        name: 'Lens.org',
        urlTemplate: 'https://www.lens.org/lens/search/patent/list?q={query}',
      );

      final roundtrip = CustomSiteSource.fromJson(source.toJson());
      expect(roundtrip, equals(source));
      expect(roundtrip.hashCode, equals(source.hashCode));
      expect(roundtrip.enabled, isTrue);

      final fromMinimalJson = CustomSiteSource.fromJson(const <String, dynamic>{
        'id': 'google',
        'name': 'Google Patents',
        'urlTemplate': 'https://patents.google.com/?q={query}',
      });
      expect(fromMinimalJson.enabled, isTrue);

      final disabled = source.copyWith(enabled: false, name: 'Lens Updated');
      expect(disabled.enabled, isFalse);
      expect(disabled.name, equals('Lens Updated'));
      expect(disabled.id, equals(source.id));
    });

    test('buildSearchUri replaces {query} placeholder with encoded component',
        () {
      const source = CustomSiteSource(
        id: 'custom1',
        name: 'Custom Patent Search',
        urlTemplate: 'https://example.org/search?text={query}&lang=en',
      );

      final uri = source.buildSearchUri('solid state & battery');
      expect(
        uri.toString(),
        equals(
          'https://example.org/search?text=solid+state+%26+battery&lang=en',
        ),
      );
    });

    test('buildSearchUri appends q query parameter when {query} is absent', () {
      const bareSource = CustomSiteSource(
        id: 'bare',
        name: 'Bare Site',
        urlTemplate: 'https://example.org/patents',
      );
      expect(
        bareSource.buildSearchUri('lithium ion').toString(),
        equals('https://example.org/patents?q=lithium+ion'),
      );

      const paramSource = CustomSiteSource(
        id: 'with_params',
        name: 'With Params',
        urlTemplate: 'https://example.org/patents?type=granted',
      );
      final uri = paramSource.buildSearchUri('electrolyte');
      expect(uri.queryParameters['type'], equals('granted'));
      expect(uri.queryParameters['q'], equals('electrolyte'));
    });
  });

  group('CustomSitePatentProvider', () {
    test('exposes custom_<site.id> id and search-only capabilities', () {
      const site = CustomSiteSource(
        id: 'my_site',
        name: 'My Site',
        urlTemplate: 'https://example.org/search?q={query}',
      );
      final provider = CustomSitePatentProvider(
        site,
        rawClient: MockClient((_) async => http.Response('{}', 200)),
      );
      addTearDown(provider.close);

      expect(provider.id, equals('custom_my_site'));
      expect(provider.capabilities.supportsSearch, isTrue);
      expect(provider.capabilities.supportsDetails, isTrue);
      expect(provider.capabilities.supportsImages, isFalse);
      expect(provider.capabilities.supportsPdf, isFalse);
    });

    test('returns empty result on blank query without making HTTP request',
        () async {
      var called = false;
      const site = CustomSiteSource(
        id: 'empty_check',
        name: 'Empty Check',
        urlTemplate: 'https://example.org/search?q={query}',
      );
      final provider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient((_) async {
            called = true;
            return http.Response('{}', 200);
          }),
          maxRetries: 0,
        ),
      );

      final result = await provider.search(const SearchQuery(query: '   '));
      expect(result.items, isEmpty);
      expect(result.totalCount, equals(0));
      expect(called, isFalse);
    });

    test('parses JSON responses across supported array container keys',
        () async {
      const site = CustomSiteSource(
        id: 'json_repo',
        name: 'JSON Repo',
        urlTemplate: 'https://api.example.org/search?q={query}',
      );

      for (final key in const <String>[
        'items',
        'results',
        'hits',
        'works',
        'docs',
        'patents',
      ]) {
        final payload = jsonEncode(<String, dynamic>{
          'total': 10,
          key: <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'doc-1',
              'number': 'US11223344B2',
              'title': 'Solid-state lithium electrolyte',
              'abstract': 'High conductivity sulfide electrolyte.',
              'url': '/patents/US11223344B2',
              'country': 'US',
              'inventors': <String>['Alice Vance'],
              'applicants': <String>['Battery Labs'],
              'publication_date': '2024-02-15',
            },
          ],
        });

        final provider = CustomSitePatentProvider(
          site,
          httpClient: ResilientHttpClient(
            client: MockClient(
              (_) async => http.Response(
                payload,
                200,
                headers: const <String, String>{
                  'content-type': 'application/json',
                },
              ),
            ),
            maxRetries: 0,
          ),
        );

        final result = await provider.search(
          const SearchQuery(query: 'electrolyte', page: 1, pageSize: 5),
        );

        expect(result.totalCount, equals(10), reason: 'key=$key');
        expect(result.hasMore, isTrue, reason: 'key=$key');
        expect(result.items, hasLength(1), reason: 'key=$key');

        final item = result.items.first;
        expect(item.source, equals('custom_json_repo'));
        expect(item.id, equals('custom_json_repo:doc-1'));
        expect(item.number, equals('US11223344B2'));
        expect(item.country, equals('US'));
        expect(item.title, equals('Solid-state lithium electrolyte'));
        expect(item.abstract, equals('High conductivity sulfide electrolyte.'));
        expect(
          item.sourceUrl,
          equals('https://api.example.org/patents/US11223344B2'),
        );
        expect(item.inventors, equals(const <String>['Alice Vance']));
        expect(item.applicants, equals(const <String>['Battery Labs']));
        expect(item.pubDate, equals(DateTime.utc(2024, 2, 15)));
      }
    });

    test(
        'parses HTML search page with title, meta description, h2/h3 and links',
        () async {
      const site = CustomSiteSource(
        id: 'html_portal',
        name: 'HTML Portal',
        urlTemplate: 'https://patents.example.com/find?q={query}',
      );

      const htmlBody = '''
<!doctype html>
<html>
  <head>
    <title>Patent Search &amp; Prior Art</title>
    <meta name="description" content="Prior art results for solid electrolyte">
    <script>var ignored = "<a href='/fake'>Fake</a>";</script>
  </head>
  <body>
    <nav><a href="#top">Top</a><a href="javascript:void(0)">Reset</a></nav>
    <div class="hit">
      <h2><a href="/patent/US10987654B1">Sulfide Solid Electrolyte</a></h2>
    </div>
    <div class="hit">
      <h3><a href="https://mirror.example.org/doc/EP3456789A1">Ceramic Separator &amp; Cell</a></h3>
    </div>
    <div class="hit">
      <a href="details/item3">Relative Path Result</a>
    </div>
    <div class="hit">
      <a href="/patent/US10987654B1">Duplicate link text</a>
    </div>
  </body>
</html>
''';

      final provider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient(
            (_) async => http.Response(
              htmlBody,
              200,
              headers: const <String, String>{
                'content-type': 'text/html; charset=utf-8',
              },
            ),
          ),
          maxRetries: 0,
        ),
      );

      final result = await provider.search(
        const SearchQuery(query: 'solid electrolyte', pageSize: 10),
      );

      expect(result.totalCount, equals(3));
      expect(result.items, hasLength(3));

      expect(result.items[0].source, equals('custom_html_portal'));
      expect(result.items[0].title, equals('Sulfide Solid Electrolyte'));
      expect(result.items[0].number, equals('US10987654B1'));
      expect(result.items[0].country, equals('US'));
      expect(
        result.items[0].sourceUrl,
        equals('https://patents.example.com/patent/US10987654B1'),
      );
      expect(
        result.items[0].abstract,
        equals('Prior art results for solid electrolyte'),
      );

      expect(result.items[1].title, equals('Ceramic Separator & Cell'));
      expect(result.items[1].number, equals('EP3456789A1'));
      expect(result.items[1].country, equals('EP'));
      expect(
        result.items[1].sourceUrl,
        equals('https://mirror.example.org/doc/EP3456789A1'),
      );

      expect(result.items[2].title, equals('Relative Path Result'));
      expect(
        result.items[2].sourceUrl,
        equals('https://patents.example.com/details/item3'),
      );
    });

    test('falls back to HTML title and meta description when no links exist',
        () async {
      const site = CustomSiteSource(
        id: 'summary_html',
        name: 'Summary HTML',
        urlTemplate: 'https://summary.example.com/search?q={query}',
      );

      const htmlBody = '''
<html>
  <head>
    <title>Patent Summary Page</title>
    <meta content="Overview of battery separator patents" name="description">
  </head>
  <body><p>Static summary content.</p></body>
</html>
''';

      final provider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient(
            (_) async => http.Response(
              htmlBody,
              200,
              headers: const <String, String>{'content-type': 'text/html'},
            ),
          ),
          maxRetries: 0,
        ),
      );

      final result = await provider.search(const SearchQuery(query: 'battery'));
      expect(result.items, hasLength(1));
      expect(result.items.first.title, equals('Patent Summary Page'));
      expect(
        result.items.first.abstract,
        equals('Overview of battery separator patents'),
      );
      expect(result.items.first.source, equals('custom_summary_html'));
      expect(
        result.items.first.sourceUrl,
        equals('https://summary.example.com/search?q=battery'),
      );
    });

    test('retries transient errors and surfaces HTTP, JSON, timeout, and cancel errors',
        () async {
      const site = CustomSiteSource(
        id: 'err_site',
        name: 'Error Site',
        urlTemplate: 'https://err.example.com/search?q={query}',
      );

      // Transient 503 succeeds on retry
      var attempts = 0;
      final retryProvider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient((_) async {
            attempts++;
            if (attempts == 1) {
              return http.Response('Busy', 503);
            }
            return http.Response(
              '{"items":[{"title":"Recovered Patent","url":"/p/1"}]}',
              200,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            );
          }),
          maxRetries: 1,
          sleep: (_) async {},
          providerId: 'custom_err_site',
        ),
      );
      final recovered =
          await retryProvider.search(const SearchQuery(query: 'battery'));
      expect(attempts, equals(2));
      expect(recovered.items, hasLength(1));

      // HTTP 404 throws ProviderException
      final notFoundProvider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient((_) async => http.Response('Not found', 404)),
          maxRetries: 0,
          providerId: 'custom_err_site',
        ),
      );
      await expectLater(
        () => notFoundProvider.search(const SearchQuery(query: 'battery')),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.providerId, 'providerId', 'custom_err_site')
              .having((e) => e.statusCode, 'statusCode', 404),
        ),
      );

      // Malformed JSON throws ProviderException
      final badJsonProvider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient(
            (_) async => http.Response(
              '{not-valid-json',
              200,
              headers: const <String, String>{
                'content-type': 'application/json',
              },
            ),
          ),
          maxRetries: 0,
          providerId: 'custom_err_site',
        ),
      );
      await expectLater(
        () => badJsonProvider.search(const SearchQuery(query: 'battery')),
        throwsA(isA<ProviderException>()),
      );

      // Timeout throws ProviderTimeoutException
      final timeoutProvider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient((_) => Completer<http.Response>().future),
          timeout: const Duration(milliseconds: 20),
          maxRetries: 0,
          providerId: 'custom_err_site',
        ),
      );
      await expectLater(
        () => timeoutProvider.search(const SearchQuery(query: 'battery')),
        throwsA(isA<ProviderTimeoutException>()),
      );

      // CancellationToken throws ProviderCancelledException
      final token = CancellationToken()..cancel();
      await expectLater(
        () => notFoundProvider.search(
          const SearchQuery(query: 'battery'),
          cancelToken: token,
        ),
        throwsA(isA<ProviderCancelledException>()),
      );
    });

    test('getDetails loads page HTML title, description, body text, and images',
        () async {
      const site = CustomSiteSource(
        id: 'detail_site',
        name: 'Detail Site',
        urlTemplate: 'https://example.org/search?q={query}',
      );
      const html = '''
<!DOCTYPE html>
<html>
<head>
  <title>Ignored title</title>
  <meta name="description" content="Solid electrolyte overview abstract.">
</head>
<body>
  <main>
    <h1>EP4123456A1 Solid Electrolyte Architecture</h1>
    <p>Detailed fabrication steps for ceramic lithium conductors.</p>
    <img src="/figures/fig1.png" alt="Cell Diagram">
  </main>
</body>
</html>
''';
      final provider = CustomSitePatentProvider(
        site,
        httpClient: ResilientHttpClient(
          client: MockClient((request) async {
            expect(
              request.url.toString(),
              equals('https://example.org/patents/EP4123456A1'),
            );
            return http.Response(html, 200);
          }),
          maxRetries: 0,
          providerId: 'custom_detail_site',
        ),
      );
      addTearDown(provider.close);

      expect(await provider.getDetails('EP4123456A1'), isNull);

      final detail = await provider.getDetails(
        'https://example.org/patents/EP4123456A1',
      );
      expect(detail, isNotNull);
      expect(detail!.title, contains('Solid Electrolyte Architecture'));
      expect(detail.abstract, equals('Solid electrolyte overview abstract.'));
      expect(
        detail.description,
        contains('Detailed fabrication steps for ceramic lithium conductors.'),
      );
      expect(
        detail.images.single.url,
        equals('https://example.org/figures/fig1.png'),
      );
    });
  });
}
