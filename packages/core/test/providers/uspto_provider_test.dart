import 'dart:async';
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
  group('UsptoPatentProvider', () {
    late String pvSearchJson;
    late String odpDetailsJson;

    setUpAll(() {
      pvSearchJson = _readFixture('uspto_patentsview_search.json');
      odpDetailsJson = _readFixture('uspto_odp_details.json');
    });

    test('builds PatentsView JSON DSL for numbers, keywords, IPC, and dates',
        () {
      final numberPayload = UsptoPatentProvider.buildPatentsViewPayload(
        const SearchQuery(query: 'US11625641B2'),
      );
      expect(
        numberPayload['q'],
        equals(<String, dynamic>{
          '_eq': <String, dynamic>{'patent_id': '11625641'},
        }),
      );

      final keywordPayload = UsptoPatentProvider.buildPatentsViewPayload(
        SearchQuery(
          query: 'machine learning',
          ipcCodes: const <String>['G06N'],
          dateFrom: DateTime.utc(2023, 1, 1),
          dateTo: DateTime.utc(2023, 12, 31),
          page: 2,
          pageSize: 10,
        ),
      );
      final andList =
          (keywordPayload['q'] as Map<String, dynamic>)['_and'] as List<dynamic>;
      expect(andList, hasLength(4));
      expect(
        keywordPayload['o'],
        equals(<String, dynamic>{'size': 10, 'offset': 10}),
      );
    });

    test('parses PatentsView search fixture and sends X-Api-Key header',
        () async {
      final client = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(request.headers['X-Api-Key'], equals('pv-key'));
        return http.Response(pvSearchJson, 200);
      });

      final provider = UsptoPatentProvider(
        patentsViewApiKey: 'pv-key',
        patentsViewClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final result = await provider.search(
        const SearchQuery(query: 'machine learning', pageSize: 2),
      );

      expect(result.totalCount, equals(418));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(2));

      final first = result.items.first;
      expect(first.id, equals('uspto:US11625641'));
      expect(first.number, equals('US11625641'));
      expect(first.country, equals('US'));
      expect(first.title, equals('Machine learning system for patent classification'));
      expect(first.applicants, equals(const <String>['LexTech Innovations Inc.']));
      expect(first.inventors, equals(const <String>['Elena Vance', 'Marcus Chen']));
      expect(first.cpc, equals(const <String>['G06N 20/00', 'G06F 40/30']));
      expect(first.ipc, equals(const <String>['G06N 20/00']));
      expect(first.citations, hasLength(2));
      expect(first.citations.first.number, equals('US10984210'));
      expect(first.citations.last.number, equals('EP3610402'));
    });

    test('returns empty result early when country filter excludes US', () async {
      var called = false;
      final provider = UsptoPatentProvider(
        patentsViewApiKey: 'pv-key',
        patentsViewClient: ResilientHttpClient(
          client: MockClient((_) async {
            called = true;
            return http.Response(pvSearchJson, 200);
          }),
        ),
      );

      final result = await provider.search(
        const SearchQuery(query: 'neural', countries: <String>['EP', 'RU']),
      );
      expect(result.items, isEmpty);
      expect(called, isFalse);
    });

    test('merges PatentsView metadata with USPTO ODP status and PDF URL',
        () async {
      final client = MockClient((request) async {
        if (request.url.host == 'search.patentsview.org') {
          expect(request.headers['X-Api-Key'], equals('pv-key'));
          return http.Response(pvSearchJson, 200);
        }
        if (request.url.host == 'api.uspto.gov') {
          expect(request.headers['x-api-key'], equals('odp-key'));
          return http.Response(odpDetailsJson, 200);
        }
        return http.Response('Not found', 404);
      });

      final provider = UsptoPatentProvider(
        patentsViewApiKey: 'pv-key',
        odpApiKey: 'odp-key',
        patentsViewClient: ResilientHttpClient(client: client, maxRetries: 0),
        odpClient: ResilientHttpClient(
          client: client,
          maxRetries: 0,
          rateLimiter: RateLimiter(
            maxRequests: 60,
            perDuration: const Duration(minutes: 1),
            maxConcurrent: 1,
          ),
        ),
      );

      final details = await provider.getDetails('US11625641B2');
      expect(details, isNotNull);
      expect(details!.status, equals(PatentStatus.active));
      expect(details.statusRaw, equals('Patented Case'));
      expect(details.citations, hasLength(2));
      expect(
        details.pdfUrl,
        equals(
          'https://api.uspto.gov/api/v1/patent/applications/17205123/documents/ISSUE-11625641.pdf',
        ),
      );

      final pdfUrl = await provider.getPdfUrl('11625641');
      expect(pdfUrl, equals(details.pdfUrl));
    });

    test('enforces strict maxConcurrent: 1 on USPTO ODP client', () async {
      var activeOdp = 0;
      var maxObservedOdp = 0;

      final mockClient = MockClient((request) async {
        activeOdp++;
        if (activeOdp > maxObservedOdp) {
          maxObservedOdp = activeOdp;
        }
        await Future<void>.delayed(const Duration(milliseconds: 25));
        activeOdp--;
        return http.Response(odpDetailsJson, 200);
      });

      final provider = UsptoPatentProvider(
        odpApiKey: 'odp-key',
        rawClient: mockClient,
      );

      await Future.wait(<Future<String?>>[
        provider.getPdfUrl('11625641'),
        provider.getPdfUrl('11748632'),
        provider.getPdfUrl('10123456'),
      ]);

      expect(maxObservedOdp, equals(1));
    });

    test('throws ProviderAuthException when API keys are missing', () async {
      final provider = UsptoPatentProvider(
        rawClient: MockClient((_) async => http.Response(jsonEncode(<String, dynamic>{}), 200)),
      );

      await expectLater(
        () => provider.search(const SearchQuery(query: 'neural')),
        throwsA(isA<ProviderAuthException>()),
      );
      await expectLater(
        () => provider.getDetails('11625641'),
        throwsA(isA<ProviderAuthException>()),
      );
      await expectLater(
        () => provider.getPdfUrl('11625641'),
        throwsA(isA<ProviderAuthException>()),
      );
    });
  });
}
