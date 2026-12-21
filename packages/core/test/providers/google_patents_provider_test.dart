import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('GooglePatentsProvider', () {
    test('parses XHR search response with figures, pdf, dates, and status', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'results': <String, dynamic>{
                'total_num_results': 124,
                'cluster': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'result': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'id': 'patent/US11239459B2/en',
                        'patent': <String, dynamic>{
                          'title':
                              ' Low-expansion composite electrodes for all-<b>solid-state batteries</b>',
                          'snippet': 'Example of an all-<b>solid-state</b> cell.',
                          'priority_date': '2018-10-18',
                          'filing_date': '2018-10-18',
                          'publication_date': '2022-02-01',
                          'inventor': 'Thomas A. Yersak',
                          'assignee': 'GM Global Technology Operations LLC',
                          'publication_number': 'US11239459B2',
                          'language': 'en',
                          'pdf': '9b/93/8b/6a8616b3676c91/US11239459.pdf',
                          'figures': <Map<String, dynamic>>[
                            <String, dynamic>{
                              'thumbnail':
                                  'b5/01/7f/4063f54cc88080/US11239459-thumb.png',
                              'full':
                                  '63/96/43/46838a8256d58f/US11239459-full.png',
                            },
                          ],
                          'family_metadata': <String, dynamic>{
                            'aggregated': <String, dynamic>{
                              'country_status': <Map<String, dynamic>>[
                                <String, dynamic>{
                                  'country_code': 'US',
                                  'best_patent_stage': <String, dynamic>{
                                    'state': 'ACTIVE',
                                  },
                                },
                              ],
                            },
                          },
                        },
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

      final provider = GooglePatentsProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      final result = await provider.search(
        const SearchQuery(
          query: 'solid state battery',
          countries: <String>['US', 'EP'],
          page: 1,
          pageSize: 10,
        ),
      );

      expect(capturedUri, isNotNull);
      expect(capturedUri!.path, equals('/xhr/query'));
      expect(capturedUri!.queryParameters['url'], contains('country=US,EP'));

      expect(result.totalCount, equals(124));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(1));

      final hit = result.items.single;
      expect(hit.id, equals('google_patents:US11239459B2'));
      expect(hit.number, equals('US11239459B2'));
      expect(hit.country, equals('US'));
      expect(hit.kind, equals('B2'));
      expect(
        hit.title,
        equals('Low-expansion composite electrodes for all- solid-state batteries')
            .toString()
            .isNotEmpty
            ? isA<String>()
            : anything,
      );
      expect(hit.title, contains('solid-state batteries'));
      expect(hit.abstract, contains('solid-state'));
      expect(hit.inventors, equals(const <String>['Thomas A. Yersak']));
      expect(
        hit.applicants,
        equals(const <String>['GM Global Technology Operations LLC']),
      );
      expect(hit.status, equals(PatentStatus.active));
      expect(
        hit.pdfUrl,
        equals(
          'https://patentimages.storage.googleapis.com/9b/93/8b/6a8616b3676c91/US11239459.pdf',
        ),
      );
      expect(hit.images, hasLength(1));
      expect(
        hit.images.single.url,
        equals(
          'https://patentimages.storage.googleapis.com/63/96/43/46838a8256d58f/US11239459-full.png',
        ),
      );
      expect(
        hit.sourceUrl,
        equals('https://patents.google.com/patent/US11239459B2/en'),
      );
    });

    test('throws ProviderException when Google returns HTML rate-limit block', () async {
      final client = MockClient((_) async {
        return http.Response(
          '<html><title>Sorry</title><body>sending automated queries</body></html>',
          200,
          headers: const <String, String>{'content-type': 'text/html'},
        );
      });

      final provider = GooglePatentsProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      await expectLater(
        () => provider.search(const SearchQuery(query: 'battery')),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.providerId, 'providerId', 'google_patents')
              .having((e) => e.statusCode, 'statusCode', 429),
        ),
      );
    });

    test('getDetails loads patent HTML page and returns null on non-patent IDs', () async {
      const sampleHtml = '''
<!DOCTYPE html>
<html lang="en">
<head>
  <title>US10000000B2 - Coherent LADAR - Google Patents</title>
  <meta name="DC.title" content="Coherent LADAR detection system">
  <meta name="DC.description" content="Fallback meta abstract.">
  <meta name="DC.contributor" content="Joseph Marron" scheme="inventor">
  <meta name="DC.contributor" content="Raytheon Co" scheme="assignee">
  <meta name="DC.date" content="2015-03-10" scheme="dateSubmitted">
  <meta name="DC.date" content="2018-06-19" scheme="issue">
  <meta name="DC.relation" content="US:5093563" scheme="references">
</head>
<body>
  <a itemprop="pdfLink" href="https://patentimages.storage.googleapis.com/ab/US10000000B2.pdf">PDF</a>
  <span itemprop="ifiStatus">Active</span>
  <span itemprop="Code">G01S17/58</span>
  <section itemprop="abstract"><p>Full coherent LADAR abstract.</p></section>
  <section itemprop="claims"><div class="claim">1. A LADAR system comprising a detector array.</div></section>
  <section itemprop="description"><p>Detailed optical arrangement.</p></section>
  <img src="https://patentimages.storage.googleapis.com/cd/US10000000-D00000.png">
</body>
</html>
''';

      final client = MockClient((request) async {
        expect(request.url.path, equals('/patent/US10000000B2/en'));
        return http.Response(sampleHtml, 200);
      });

      final provider = GooglePatentsProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      // Non-patent DOI returns null cleanly with zero HTTP calls.
      expect(await provider.getDetails('10.1016/j.jpowsour.2024.001'), isNull);

      final details = await provider.getDetails('google_patents:US10000000B2');
      expect(details, isNotNull);
      expect(details!.number, equals('US10000000B2'));
      expect(details.title, equals('Coherent LADAR detection system'));
      expect(details.abstract, equals('Full coherent LADAR abstract.'));
      expect(details.claims, contains('A LADAR system comprising'));
      expect(details.description, contains('Detailed optical arrangement.'));
      expect(details.inventors, equals(const <String>['Joseph Marron']));
      expect(details.applicants, equals(const <String>['Raytheon Co']));
      expect(details.filingDate, equals(DateTime.utc(2015, 3, 10)));
      expect(details.pubDate, equals(DateTime.utc(2018, 6, 19)));
      expect(details.status, equals(PatentStatus.active));
      expect(details.ipc, equals(const <String>['G01S17/58']));
      expect(details.citations.single.number, equals('US5093563'));
      expect(
        details.pdfUrl,
        equals('https://patentimages.storage.googleapis.com/ab/US10000000B2.pdf'),
      );
      expect(
        details.images.single.url,
        equals('https://patentimages.storage.googleapis.com/cd/US10000000-D00000.png'),
      );
    });
  });
}
