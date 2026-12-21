import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('CrossRefPatentProvider', () {
    test('searches CrossRef works and parses Patent records', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'status': 'ok',
              'message': <String, dynamic>{
                'total-results': 42,
                'items': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'DOI': '10.1016/j.jpowsour.2024.234567',
                    'title': <String>['Sulfide solid electrolyte membrane'],
                    'abstract': '<jats:p>High ionic conductivity membrane.</jats:p>',
                    'type': 'journal-article',
                    'publisher': 'Elsevier',
                    'language': 'en',
                    'URL': 'https://doi.org/10.1016/j.jpowsour.2024.234567',
                    'issued': <String, dynamic>{
                      'date-parts': <List<int>>[
                        <int>[2024, 5, 12],
                      ],
                    },
                    'author': <Map<String, dynamic>>[
                      <String, dynamic>{'given': 'Alice', 'family': 'Smith'},
                    ],
                    'subject': <String>['Electrochemistry'],
                    'link': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'URL': 'https://example.org/paper.pdf',
                        'content-type': 'application/pdf',
                      },
                    ],
                  },
                ],
              },
            }),
          ),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });

      final provider = CrossRefPatentProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      final result = await provider.search(
        SearchQuery(
          query: 'solid electrolyte',
          dateFrom: DateTime.utc(2023, 1, 1),
          pageSize: 10,
        ),
      );

      expect(capturedUri?.queryParameters['query'], equals('solid electrolyte'));
      expect(
        capturedUri?.queryParameters['filter'],
        equals('from-pub-date:2023-01-01'),
      );
      expect(result.totalCount, equals(42));
      expect(result.items, hasLength(1));

      final hit = result.items.single;
      expect(hit.id, equals('crossref:10.1016/j.jpowsour.2024.234567'));
      expect(hit.number, equals('10.1016/j.jpowsour.2024.234567'));
      expect(hit.country, equals('WO'));
      expect(hit.title, equals('Sulfide solid electrolyte membrane'));
      expect(hit.abstract, equals('High ionic conductivity membrane.'));
      expect(hit.inventors, equals(const <String>['Alice Smith']));
      expect(hit.applicants, equals(const <String>['Elsevier']));
      expect(hit.ipc, equals(const <String>['Electrochemistry']));
      expect(hit.pdfUrl, equals('https://example.org/paper.pdf'));
      expect(hit.pubDate, equals(DateTime.utc(2024, 5, 12)));
    });

    test('getDetails fetches by DOI and skips non-DOI numbers', () async {
      final client = MockClient((request) async {
        expect(
          request.url.path,
          contains('10.1016'),
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'message': <String, dynamic>{
              'DOI': '10.1016/j.demo.1',
              'title': <String>['Demo Work'],
            },
          }),
          200,
        );
      });

      final provider = CrossRefPatentProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      expect(await provider.getDetails('US10000000B2'), isNull);
      final details = await provider.getDetails('crossref:10.1016/j.demo.1');
      expect(details, isNotNull);
      expect(details!.title, equals('Demo Work'));
    });
  });
}
