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
  group('EpoOpsPatentProvider', () {
    late String searchXml;
    late String biblioXml;
    late String legalXml;
    late String imagesXml;

    setUpAll(() {
      searchXml = _readFixture('epo_ops_search.xml');
      biblioXml = _readFixture('epo_ops_biblio.xml');
      legalXml = _readFixture('epo_ops_legal.xml');
      imagesXml = _readFixture('epo_ops_images.xml');
    });

    group('CQL query builder', () {
      test('builds CQL for keyword query with countries, IPC, and dates', () {
        final cql = EpoOpsPatentProvider.buildCqlQuery(
          SearchQuery(
            query: 'neural network',
            countries: const <String>['EP', 'WO'],
            ipcCodes: const <String>['G06N3/08'],
            dateFrom: DateTime.utc(2021, 1, 1),
            dateTo: DateTime.utc(2023, 12, 31),
          ),
        );

        expect(cql, contains('ta="neural network"'));
        expect(cql, contains('(pn="EP" or pn="WO")'));
        expect(cql, contains('(ic="G06N3/08" or cpc="G06N3/08")'));
        expect(cql, contains('pd within "20210101 20231231"'));
      });

      test('builds pn= query for publication numbers', () {
        expect(
          EpoOpsPatentProvider.buildCqlQuery(
            const SearchQuery(query: 'EP3910531A1'),
          ),
          equals('pn="EP3910531A1"'),
        );
        expect(
          EpoOpsPatentProvider.buildCqlQuery(
            const SearchQuery(query: 'WO2023101234'),
          ),
          equals('pn="WO2023101234"'),
        );
      });
    });

    test('fetches and caches OAuth2 token and refreshes on 401', () async {
      var authCalls = 0;
      var searchCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/auth/accesstoken')) {
          authCalls++;
          expect(request.method, equals('POST'));
          expect(request.headers['Authorization'], startsWith('Basic '));
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'token-$authCalls',
              'expires_in': '1200',
            }),
            200,
          );
        }

        searchCalls++;
        if (searchCalls == 2) {
          return http.Response('Unauthorized', 401);
        }
        expect(
          request.headers['Authorization'],
          equals('Bearer token-$authCalls'),
        );
        return http.Response(searchXml, 200);
      });

      final provider = EpoOpsPatentProvider(
        consumerKey: 'key-123',
        consumerSecret: 'secret-456',
        httpClient: ResilientHttpClient(
          client: client,
          maxRetries: 0,
          providerId: EpoOpsPatentProvider.providerId,
        ),
      );

      // First search fetches token-1.
      final first = await provider.search(const SearchQuery(query: 'neural'));
      expect(first.items, hasLength(2));
      expect(authCalls, equals(1));

      // Second search hits 401, refreshes to token-2, and retries.
      final second = await provider.search(const SearchQuery(query: 'neural'));
      expect(second.items, hasLength(2));
      expect(authCalls, equals(2));
      expect(searchCalls, equals(3));

      // Third search reuses cached token-2.
      await provider.search(const SearchQuery(query: 'neural'));
      expect(authCalls, equals(2));
    });

    test('throws ProviderAuthException when credentials are empty', () async {
      final provider = EpoOpsPatentProvider(
        consumerKey: '',
        consumerSecret: '',
        rawClient: MockClient((_) async => http.Response('', 200)),
      );

      await expectLater(
        () => provider.search(const SearchQuery(query: 'neural')),
        throwsA(isA<ProviderAuthException>()),
      );
    });

    test('parses /published-data/search XML fixture accurately', () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/auth/accesstoken')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok',
              'expires_in': 1200,
            }),
            200,
          );
        }
        expect(request.headers['X-OPS-Range'], equals('1-25'));
        expect(request.headers['Accept'], equals('application/exchange+xml'));
        return http.Response(searchXml, 200);
      });

      final provider = EpoOpsPatentProvider(
        consumerKey: 'k',
        consumerSecret: 's',
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final result = await provider.search(
        const SearchQuery(query: 'neural', page: 1, pageSize: 25),
      );

      expect(result.totalCount, equals(1842));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(2));

      final ep = result.items.first;
      expect(ep.id, equals('epo_ops:EP3910531A1'));
      expect(ep.number, equals('EP3910531A1'));
      expect(ep.country, equals('EP'));
      expect(ep.kind, equals('A1'));
      expect(ep.title, equals('Neural network training method and apparatus'));
      expect(ep.abstract, contains('quantizing weights'));
      expect(ep.pubDate, equals(DateTime.utc(2021, 11, 17)));
      expect(ep.filingDate, equals(DateTime.utc(2020, 5, 12)));
      expect(ep.applicants, equals(const <String>['DEEPVISION GMBH']));
      expect(ep.inventors, equals(const <String>['MUELLER LUKAS']));
      expect(ep.ipc, equals(const <String>['G06N 3/08']));
      expect(ep.cpc, equals(const <String>['G06N 3/08']));
      expect(ep.familyId, equals('67891234'));
      expect(ep.sourceUrl, contains('worldwide.espacenet.com'));
    });

    test('enriches getDetails with biblio, claims, legal, and images fixtures',
        () async {
      const claimsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<ops:world-patent-data xmlns:ops="http://ops.epo.org" xmlns="http://www.epo.org/exchange">
  <ftxt:fulltext-documents xmlns:ftxt="http://www.epo.org/fulltext">
    <ftxt:fulltext-document>
      <ftxt:claims lang="en">
        <ftxt:claim num="1">
          <ftxt:claim-text>1. A computer-implemented method for quantizing neural network weights.</ftxt:claim-text>
        </ftxt:claim>
      </ftxt:claims>
    </ftxt:fulltext-document>
  </ftxt:fulltext-documents>
</ops:world-patent-data>''';

      final client = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/auth/accesstoken')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok',
              'expires_in': 1200,
            }),
            200,
          );
        }
        if (path.endsWith('/EP.3910531.A1/biblio')) {
          return http.Response(biblioXml, 200);
        }
        if (path.endsWith('/EP.3910531.A1/claims')) {
          return http.Response(claimsXml, 200);
        }
        if (path.endsWith('/legal/publication/docdb/EP.3910531.A1')) {
          return http.Response(legalXml, 200);
        }
        if (path.endsWith('/EP.3910531.A1/images')) {
          return http.Response(imagesXml, 200);
        }
        return http.Response('Not found', 404);
      });

      final provider = EpoOpsPatentProvider(
        consumerKey: 'k',
        consumerSecret: 's',
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final patent = await provider.getDetails('EP3910531A1');
      expect(patent, isNotNull);
      expect(patent!.number, equals('EP3910531A1'));
      expect(patent.priorityDate, equals(DateTime.utc(2019, 5, 14)));
      expect(patent.inventors, equals(const <String>['MUELLER LUKAS', 'WEBER ANNA']));
      expect(patent.citations, hasLength(2));
      expect(patent.citations.first.number, equals('US10423882B2'));
      expect(patent.citations.first.category, equals('X'));
      expect(patent.citations.last.isNpl, isTrue);
      expect(patent.claims, contains('quantizing neural network weights'));
      expect(patent.status, equals(PatentStatus.active));
      expect(patent.statusRaw, startsWith('PG25:'));
      expect(patent.images, hasLength(16));
      expect(
        patent.images.first.url,
        equals(
          'https://ops.epo.org/3.2/rest-services/published-data/images/EP/3910531/A1/drawing?Range=1',
        ),
      );
      expect(
        patent.pdfUrl,
        equals(
          'https://ops.epo.org/3.2/rest-services/published-data/images/EP/3910531/A1/fullimage.pdf',
        ),
      );

      final pdfUrl = await provider.getPdfUrl('EP3910531A1');
      expect(pdfUrl, equals(patent.pdfUrl));

      final images = await provider.getImages('EP3910531A1');
      expect(images, hasLength(16));
    });

    test('returns null from getDetails on 404 biblio', () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('/auth/accesstoken')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'access_token': 'tok',
              'expires_in': 1200,
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final provider = EpoOpsPatentProvider(
        consumerKey: 'k',
        consumerSecret: 's',
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      expect(await provider.getDetails('EP9999999A1'), isNull);
    });
  });
}
