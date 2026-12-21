import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('ZenodoPatentProvider', () {
    test('searches Zenodo records and parses metadata/PDF/creators', () async {
      Uri? capturedUri;
      final client = MockClient((request) async {
        capturedUri = request.url;
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'hits': <String, dynamic>{
                'total': 7,
                'hits': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 987654,
                    'doi': '10.5281/zenodo.987654',
                    'links': <String, dynamic>{
                      'self_html': 'https://zenodo.org/records/987654',
                    },
                    'metadata': <String, dynamic>{
                      'title': 'Open dataset on solid battery electrolytes',
                      'description': '<p>European battery lab measurements.</p>',
                      'publication_date': '2024-03-15',
                      'language': 'eng',
                      'resource_type': <String, dynamic>{'type': 'dataset'},
                      'creators': <Map<String, dynamic>>[
                        <String, dynamic>{
                          'name': 'Muller, Hans',
                          'affiliation': 'TU Munich',
                        },
                      ],
                      'keywords': <String>['electrolyte', 'battery'],
                    },
                    'files': <Map<String, dynamic>>[
                      <String, dynamic>{
                        'key': 'report.pdf',
                        'links': <String, dynamic>{
                          'self': 'https://zenodo.org/api/records/987654/files/report.pdf/content',
                        },
                      },
                    ],
                  },
                ],
              },
            }),
          ),
          200,
        );
      });

      final provider = ZenodoPatentProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(provider.close);

      final result = await provider.search(
        const SearchQuery(query: 'battery electrolyte', pageSize: 10),
      );
      expect(capturedUri?.queryParameters['q'], equals('battery electrolyte'));
      expect(result.totalCount, equals(7));
      expect(result.items, hasLength(1));

      final hit = result.items.single;
      expect(hit.id, equals('zenodo:987654'));
      expect(hit.number, equals('10.5281/zenodo.987654'));
      expect(hit.country, equals('EP'));
      expect(hit.title, equals('Open dataset on solid battery electrolytes'));
      expect(hit.abstract, equals('European battery lab measurements.'));
      expect(hit.inventors, equals(const <String>['Muller, Hans']));
      expect(hit.applicants, equals(const <String>['TU Munich']));
      expect(hit.ipc, equals(const <String>['electrolyte', 'battery']));
      expect(
        hit.pdfUrl,
        equals('https://zenodo.org/api/records/987654/files/report.pdf/content'),
      );
      expect(hit.sourceUrl, equals('https://zenodo.org/records/987654'));

      // Requires explicit `zenodo:` prefix on getDetails.
      expect(await provider.getDetails('987654'), isNull);
    });
  });
}
