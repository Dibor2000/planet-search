import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

String _fixturePath(String name) {
  final direct = File('test/fixtures/$name');
  if (direct.existsSync()) {
    return direct.path;
  }
  return File('packages/core/test/fixtures/$name').path;
}

void main() {
  group('RospatentOpenDataProvider', () {
    late String sampleCsvPath;

    setUpAll(() {
      sampleCsvPath = _fixturePath('rospatent_opendata_sample.csv');
    });

    test('loads FIPS CSV fixture, parses quoted fields, and searches locally',
        () async {
      final provider = RospatentOpenDataProvider(
        dumpPaths: <String>[sampleCsvPath],
      );

      final keywordResult = await provider.search(
        const SearchQuery(query: 'нейронной сети'),
      );
      expect(keywordResult.totalCount, equals(1));
      expect(keywordResult.items.single.number, equals('RU2798412C1'));
      expect(keywordResult.items.single.status, equals(PatentStatus.active));
      expect(
        keywordResult.items.single.inventors,
        equals(const <String>['Иванов И.И.', 'Петров П.П.']),
      );
      expect(
        keywordResult.items.single.applicants,
        equals(const <String>['ООО «Технологии анализа»']),
      );
      expect(keywordResult.items.single.ipc, equals(const <String>['G06N 3/08']));
      expect(keywordResult.items.single.scoreExplanation, isNotNull);

      final numberResult = await provider.search(
        const SearchQuery(query: '2751004'),
      );
      expect(numberResult.totalCount, equals(1));
      expect(numberResult.items.single.number, equals('RU2751004C1'));
      expect(numberResult.items.single.status, equals(PatentStatus.expired));

      final ipcResult = await provider.search(
        const SearchQuery(query: '', ipcCodes: <String>['G06N 20/00']),
      );
      expect(ipcResult.totalCount, equals(1));
      expect(ipcResult.items.single.number, equals('RU2801234C2'));

      final details = await provider.getDetails('RU2798412C1');
      expect(details, isNotNull);
      expect(details!.pubDate, equals(DateTime.utc(2023, 6, 21)));
      expect(details.filingDate, equals(DateTime.utc(2022, 4, 19)));
    });

    test('parses FIPS XML dump and respects non-RU country filter', () async {
      const xml = '''<?xml version="1.0" encoding="UTF-8"?>
<fips-open-data>
  <patent>
    <publication_number>2810001</publication_number>
    <kind>C1</kind>
    <title>Квантовый генератор случайных чисел</title>
    <abstract>Устройство формирования энтропии на базе фотонного детектора.</abstract>
    <ipc>G06F 7/58</ipc>
    <authors>Смирнов К.А.</authors>
    <patent_holders>ПАО «Квант»</patent_holders>
    <publication_date>2024.01.15</publication_date>
    <status>Действует</status>
  </patent>
</fips-open-data>''';

      final provider = RospatentOpenDataProvider.fromXml(xml);
      final hit = await provider.getDetails('2810001');
      expect(hit, isNotNull);
      expect(hit!.number, equals('RU2810001C1'));
      expect(hit.status, equals(PatentStatus.active));

      final nonRu = await provider.search(
        const SearchQuery(query: 'квантовый', countries: <String>['US']),
      );
      expect(nonRu.items, isEmpty);
    });
  });

  group('RospatentApiProvider', () {
    late String apiSearchJson;

    setUpAll(() {
      apiSearchJson = File(_fixturePath('rospatent_api_search.json'))
          .readAsStringSync();
    });

    test('searches with Bearer token and parses Rospatent JSON fixture',
        () async {
      final client = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(request.url.path, endsWith('/patsearch/v0.2/search'));
        expect(request.headers['Authorization'], equals('Bearer user-token-1'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['q'], equals('нейронная сеть'));
        return http.Response.bytes(
          utf8.encode(apiSearchJson),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });

      final provider = RospatentApiProvider(
        accessToken: 'user-token-1',
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final result = await provider.search(
        SearchQuery(
          query: 'нейронная сеть',
          countries: const <String>['RU'],
          dateFrom: DateTime.utc(2023, 1, 1),
        ),
      );

      expect(result.totalCount, equals(142));
      expect(result.hasMore, isTrue);
      expect(result.items, hasLength(1));

      final hit = result.items.single;
      expect(hit.id, equals('rospatent_api:RU2798412C1'));
      expect(hit.number, equals('RU2798412C1'));
      expect(hit.country, equals('RU'));
      expect(hit.kind, equals('C1'));
      expect(hit.title, equals('Способ обучения сверточной нейронной сети'));
      expect(hit.status, equals(PatentStatus.active));
      expect(hit.pubDate, equals(DateTime.utc(2023, 6, 21)));
      expect(hit.filingDate, equals(DateTime.utc(2022, 4, 19)));
      expect(hit.ipc, equals(const <String>['G06N 3/08']));
      expect(hit.applicants, equals(const <String>['ООО «Технологии анализа»']));
      expect(hit.inventors, equals(const <String>['Иванов И.И.']));
    });

    test('works without token, omits Authorization header, and parses live search JSON',
        () async {
      final liveSearchJson = jsonEncode(<String, dynamic>{
        'total': 5,
        'hits': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'RU2800001C1_20240210',
            'common': <String, dynamic>{
              'publishing_office': 'RU',
              'document_number': '2800001',
              'kind': 'C1',
              'publication_date': '2024.02.10',
              'legal_status': 1,
              'application': <String, dynamic>{'filing_date': '2023.01.15'},
              'priority': <Map<String, dynamic>>[
                <String, dynamic>{'filing_date': '2022.12.01'},
              ],
              'classification': <String, dynamic>{
                'ipc': <Map<String, dynamic>>[
                  <String, dynamic>{'fullname': 'H01M 10/0525'},
                ],
                'cpc': <Map<String, dynamic>>[
                  <String, dynamic>{'fullname': 'Y02E 60/10'},
                ],
              },
            },
            'biblio': <String, dynamic>{
              'ru': <String, dynamic>{
                'title': 'Твердотельный <em>литиевый</em> аккумулятор',
                'patentee': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'ПАО «Энергия»'},
                ],
                'inventor': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'Сидоров А.В.'},
                ],
              },
            },
            'snippet': <String, dynamic>{
              'title': 'Твердотельный <em>литиевый</em> аккумулятор',
              'description':
                  'Предложен <b>твердый электролит</b> с повышенной проводимостью.',
            },
            'drawings': <Map<String, dynamic>>[
              <String, dynamic>{
                'url': '/media/RU/2800001C1/fig1.png',
                'page': 1,
              },
            ],
          },
          <String, dynamic>{
            'id': 'RU2800002A_20240301',
            'common': <String, dynamic>{
              'publishing_office': 'RU',
              'document_number': '2800002',
              'kind': 'A',
              'legal_status': 2,
            },
          },
          <String, dynamic>{
            'id': 'RU2500003C1_20150401',
            'common': <String, dynamic>{
              'publishing_office': 'RU',
              'document_number': '2500003',
              'kind': 'C1',
              'legal_status': 3,
            },
          },
          <String, dynamic>{
            'id': 'RU2500004C1_20150402',
            'common': <String, dynamic>{
              'publishing_office': 'RU',
              'document_number': '2500004',
              'kind': 'C1',
              'legal_status': 4,
            },
          },
          <String, dynamic>{
            'id': 'RU2500005C1_20150403',
            'common': <String, dynamic>{
              'publishing_office': 'RU',
              'document_number': '2500005',
              'kind': 'C1',
              'legal_status': 5,
            },
          },
        ],
      });

      final client = MockClient((request) async {
        expect(request.headers.containsKey('Authorization'), isFalse);
        return http.Response.bytes(
          utf8.encode(liveSearchJson),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });

      final provider = RospatentApiProvider(
        accessToken: ' ',
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final result = await provider.search(
        const SearchQuery(query: 'литиевый аккумулятор'),
      );
      expect(result.items, hasLength(5));

      final first = result.items[0];
      expect(first.number, equals('RU2800001C1'));
      expect(first.title, equals('Твердотельный литиевый аккумулятор'));
      expect(
        first.abstract,
        equals('Предложен твердый электролит с повышенной проводимостью.'),
      );
      expect(first.status, equals(PatentStatus.active));
      expect(first.priorityDate, equals(DateTime.utc(2022, 12, 1)));
      expect(first.ipc, equals(const <String>['H01M 10/0525']));
      expect(first.cpc, equals(const <String>['Y02E 60/10']));
      expect(first.applicants, equals(const <String>['ПАО «Энергия»']));
      expect(first.inventors, equals(const <String>['Сидоров А.В.']));
      expect(
        first.sourceUrl,
        equals('https://searchplatform.rospatent.gov.ru/doc/RU2800001C1_20240210'),
      );
      expect(first.images, hasLength(1));
      expect(
        first.images.single.url,
        equals('https://searchplatform.rospatent.gov.ru/media/RU/2800001C1/fig1.png'),
      );
      expect(first.images.single.mimeType, equals('image/png'));

      expect(result.items[1].status, equals(PatentStatus.pending));
      expect(result.items[2].status, equals(PatentStatus.expired));
      expect(result.items[3].status, equals(PatentStatus.expired));
      expect(result.items[4].status, equals(PatentStatus.revoked));
    });

    test('getDetails calls /docs/{id} directly for docId and resolves via search for number',
        () async {
      final requestedPaths = <String>[];
      final docPayload = jsonEncode(<String, dynamic>{
        'id': 'RU2798412C1_20230621',
        'common': <String, dynamic>{
          'publishing_office': 'RU',
          'document_number': '2798412',
          'kind': 'C1',
          'publication_date': '2023.06.21',
          'legal_status': 1,
        },
        'biblio': <String, dynamic>{
          'ru': <String, dynamic>{
            'title': 'Способ обучения нейронной сети',
            'applicant': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'ООО «ИИ»'},
            ],
          },
        },
        'abstract': <String, dynamic>{
          'ru': '<p>Реферат изобретения на русском языке.</p>',
          'en': '<p>Invention abstract in English.</p>',
        },
        'claims': <String, dynamic>{
          'ru': '1. Способ обучения сети, отличающийся тем, что...',
        },
        'description': <String, dynamic>{
          'ru': 'Подробное описание устройства и метода.',
        },
        'drawings': <String>['/media/RU/2798412C1/d1.png'],
        'prototype_docs': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'RU2700000C1_20190901',
            'number': 'RU2700000C1',
            'title': 'Прототип нейросетевого классификатора',
            'category': 'X',
          },
        ],
      });

      final client = MockClient((request) async {
        requestedPaths.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/patsearch/v0.2/search')) {
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(<String, dynamic>{
                'total': 1,
                'hits': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'RU2798412C1_20230621',
                    'common': <String, dynamic>{
                      'publishing_office': 'RU',
                      'document_number': '2798412',
                      'kind': 'C1',
                    },
                  },
                ],
              }),
            ),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        if (request.url.path.endsWith('/patsearch/v0.2/docs/RU2798412C1_20230621')) {
          return http.Response.bytes(
            utf8.encode(docPayload),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }
        return http.Response('Not Found', 404);
      });

      final provider = RospatentApiProvider(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );

      final direct = await provider.getDetails('RU2798412C1_20230621');
      expect(direct, isNotNull);
      expect(direct!.abstract, equals('Реферат изобретения на русском языке.'));
      expect(
        direct.claims,
        equals('1. Способ обучения сети, отличающийся тем, что...'),
      );
      expect(direct.description, equals('Подробное описание устройства и метода.'));
      expect(direct.images.single.url,
          equals('https://searchplatform.rospatent.gov.ru/media/RU/2798412C1/d1.png'));
      expect(direct.citations, hasLength(1));
      expect(direct.citations.single.number, equals('RU2700000C1'));
      expect(direct.citations.single.category, equals('X'));
      expect(
        requestedPaths,
        equals(<String>['GET /patsearch/v0.2/docs/RU2798412C1_20230621']),
      );

      requestedPaths.clear();
      final byNumber = await provider.getDetails('RU2798412C1');
      expect(byNumber, isNotNull);
      expect(byNumber!.claims, contains('Способ обучения сети'));
      expect(
        requestedPaths,
        equals(<String>[
          'POST /patsearch/v0.2/search',
          'GET /patsearch/v0.2/docs/RU2798412C1_20230621',
        ]),
      );
    });

    test('uses v0.2 filter.country.values object and parses foreign biblio titles',
        () async {
      final payload = RospatentApiProvider.buildSearchPayload(
        const SearchQuery(
          query: 'battery',
          countries: <String>['US', 'EP', 'KR'],
        ),
      );
      expect(
        payload['filter'],
        containsPair('country', <String, dynamic>{
          'values': <String>['US', 'EP', 'KR'],
        }),
      );

      final provider = RospatentApiProvider(
        httpClient: ResilientHttpClient(
          client: MockClient((_) async => http.Response('{}', 200)),
          maxRetries: 0,
        ),
      );
      addTearDown(provider.close);

      final parsed = provider.parseHit(<String, dynamic>{
        'id': 'KR1020160055649A_20160518',
        'common': <String, dynamic>{
          'publishing_office': 'KR',
          'document_number': '1020160055649',
          'kind': 'A',
        },
        'biblio': <String, dynamic>{
          'ko': <String, dynamic>{
            'title': '배터리 제어 시스템',
          },
        },
      });
      expect(parsed.country, equals('KR'));
      expect(parsed.title, equals('배터리 제어 시스템'));
    });
  });
}
