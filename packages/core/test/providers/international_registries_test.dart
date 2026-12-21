import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('International registries catalog (16 zero-key providers)', () {
    final fixtures = <String, ({String body, String expectedCountry, String expectedId})>{
      'osti_us': (
        expectedCountry: 'US',
        expectedId: 'osti_us:99001',
        body: jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{
            'osti_id': '99001',
            'doi': '10.2172/99001',
            'title': 'Solid-State Cathode Interlayer',
            'description': '<p>DOE battery report.</p>',
            'authors': <String>['Doe, Jane'],
            'publisher': 'DOE',
            'publication_date': '2025-02-10',
            'subjects': <String>['Materials Science'],
            'links': <Map<String, dynamic>>[
              <String, dynamic>{
                'rel': 'fulltext',
                'href': 'https://www.osti.gov/servlets/purl/99001',
              },
            ],
          },
        ]),
      ),
      'nasa_ntrs': (
        expectedCountry: 'US',
        expectedId: 'nasa_ntrs:2025001',
        body: jsonEncode(<String, dynamic>{
          'stats': <String, dynamic>{'total': 12},
          'results': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 2025001,
              'title': 'Aerospace High-Energy Battery',
              'abstract': 'Tested in orbit.',
              'authorAffiliations': <Map<String, dynamic>>[
                <String, dynamic>{
                  'meta': <String, dynamic>{
                    'author': <String, dynamic>{'name': 'Mueller, R.'},
                    'organization': <String, dynamic>{'name': 'NASA JPL'},
                  },
                },
              ],
              'publications': <Map<String, dynamic>>[
                <String, dynamic>{'publicationDate': '2024-06-01'},
              ],
              'downloads': <Map<String, dynamic>>[
                <String, dynamic>{
                  'links': <String, dynamic>{'pdf': '/api/citations/2025001/downloads/report.pdf'},
                },
              ],
            },
          ],
        }),
      ),
      'clinicaltrials_us': (
        expectedCountry: 'US',
        expectedId: 'clinicaltrials_us:NCT05913947',
        body: jsonEncode(<String, dynamic>{
          'studies': <Map<String, dynamic>>[
            <String, dynamic>{
              'protocolSection': <String, dynamic>{
                'identificationModule': <String, dynamic>{
                  'nctId': 'NCT05913947',
                  'briefTitle': 'Lithium Formulation Trial',
                  'organization': <String, dynamic>{'fullName': 'NIH Clinical Center'},
                },
                'descriptionModule': <String, dynamic>{
                  'briefSummary': 'Clinical evaluation.',
                },
                'statusModule': <String, dynamic>{
                  'overallStatus': 'RECRUITING',
                  'startDateStruct': <String, dynamic>{'date': '2024-03-01'},
                },
                'conditionsModule': <String, dynamic>{
                  'conditions': <String>['Neurology'],
                },
              },
            },
          ],
        }),
      ),
      'hal_fr': (
        expectedCountry: 'FR',
        expectedId: 'hal_fr:1935923',
        body: jsonEncode(<String, dynamic>{
          'response': <String, dynamic>{
            'numFound': 18,
            'docs': <Map<String, dynamic>>[
              <String, dynamic>{
                'docid': '1935923',
                'title_s': <String>['Gestion thermique batterie'],
                'abstract_s': <String>['Architecture CNRS.'],
                'authFullName_s': <String>['Dupont, Jean'],
                'producedDate_s': '2024-01-15',
                'uri_s': 'https://hal.science/hal-01935923',
                'fileMain_s': 'https://hal.science/hal-01935923/document',
                'language_s': <String>['fr'],
              },
            ],
          },
        }),
      ),
      'econbiz_de': (
        expectedCountry: 'DE',
        expectedId: 'econbiz_de:100156',
        body: jsonEncode(<String, dynamic>{
          'hits': <String, dynamic>{
            'total': 5,
            'hits': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': '100156',
                'title': 'Batterieproduktion in Europa',
                'creator': <String>['Weber, Klaus'],
                'publisher': <String>['ZBW Kiel'],
                'date': <String>['2025'],
                'identifier_url': <String>[
                  'https://example.de/doc.pdf',
                  'https://example.de/record',
                ],
              },
            ],
          },
        }),
      ),
      'datacite_de': (
        expectedCountry: 'DE',
        expectedId: 'datacite_de:10.5281/datacite.1',
        body: jsonEncode(<String, dynamic>{
          'meta': <String, dynamic>{'total': 3},
          'data': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': '10.5281/datacite.1',
              'attributes': <String, dynamic>{
                'doi': '10.5281/datacite.1',
                'titles': <Map<String, dynamic>>[
                  <String, dynamic>{'title': 'TIB Solid Electrolyte Dataset'},
                ],
                'creators': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'Schmidt, Anna'},
                ],
                'publisher': 'TIB Hannover',
                'publicationYear': 2025,
                'url': 'https://doi.org/10.5281/datacite.1',
              },
            },
          ],
        }),
      ),
      'europe_pmc': (
        expectedCountry: 'EP',
        expectedId: 'europe_pmc:43171478',
        body: jsonEncode(<String, dynamic>{
          'hitCount': 9,
          'resultList': <String, dynamic>{
            'result': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': '43171478',
                'pmid': '43171478',
                'doi': '10.1126/sciadv.1',
                'title': 'Electrochemical Engine',
                'abstractText': 'European study.',
                'authorString': 'Kwon M, Maier R',
                'firstPublicationDate': '2025-04-02',
                'fullTextUrlList': <String, dynamic>{
                  'fullTextUrl': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'documentStyle': 'pdf',
                      'url': 'https://europepmc.org/pdf/1.pdf',
                    },
                  ],
                },
              },
            ],
          },
        }),
      ),
      'ukri_uk': (
        expectedCountry: 'GB',
        expectedId: 'ukri_uk:EP/V0001/1',
        body: jsonEncode(<String, dynamic>{
          'facetedSearchResultBean': <String, dynamic>{
            'totalResults': 11,
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'projectComposition': <String, dynamic>{
                  'leadResearchOrganisation': <String, dynamic>{'name': 'Oxford Univ'},
                  'project': <String, dynamic>{
                    'id': 'uuid-1',
                    'grantReference': 'EP/V0001/1',
                    'title': 'UK Battery Passport Project',
                    'abstractText': 'Faraday Institution research.',
                  },
                },
              },
            ],
          },
        }),
      ),
      'openaire_eu': (
        expectedCountry: 'EP',
        expectedId: 'openaire_eu:oaf-1',
        body: jsonEncode(<String, dynamic>{
          'response': <String, dynamic>{
            'header': <String, dynamic>{
              'total': <String, dynamic>{r'$': 20},
            },
            'results': <String, dynamic>{
              'result': <Map<String, dynamic>>[
                <String, dynamic>{
                  'metadata': <String, dynamic>{
                    'oaf:entity': <String, dynamic>{
                      'oaf:header': <String, dynamic>{
                        'dri:objIdentifier': <String, dynamic>{r'$': 'oaf-1'},
                      },
                      'oaf:result': <String, dynamic>{
                        'title': <String, dynamic>{r'$': 'Horizon EU Solid State Cell'},
                        'description': <String, dynamic>{r'$': 'EU funded research.'},
                        'creator': <String, dynamic>{r'$': 'Rossi, Marco'},
                        'publisher': <String, dynamic>{r'$': 'EC Horizon'},
                        'dateofacceptance': <String, dynamic>{r'$': '2025-05-01'},
                      },
                    },
                  },
                },
              ],
            },
          },
        }),
      ),
      'doaj': (
        expectedCountry: 'BR',
        expectedId: 'doaj:10.1155/2025/1',
        body: jsonEncode(<String, dynamic>{
          'total': 15,
          'results': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'doaj-abc',
              'bibjson': <String, dynamic>{
                'title': 'Latin American Bio-Battery Journal Paper',
                'abstract': 'Open access paper.',
                'year': '2025',
                'journal': <String, dynamic>{
                  'country': 'BR',
                  'publisher': 'SciELO Partner',
                },
                'identifier': <Map<String, dynamic>>[
                  <String, dynamic>{'type': 'doi', 'id': '10.1155/2025/1'},
                ],
                'author': <Map<String, dynamic>>[
                  <String, dynamic>{'name': 'Silva, Carlos'},
                ],
              },
            },
          ],
        }),
      ),
      'cinii_jp': (
        expectedCountry: 'JP',
        expectedId: 'cinii_jp:1040566',
        body: jsonEncode(<String, dynamic>{
          'opensearch:totalResults': '4',
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              '@id': 'https://cir.nii.ac.jp/crid/1040566',
              'title': '全固体電池の開発',
              'description': 'Japanese NII project.',
              'dc:creator': <String>['Sato, Kenji'],
              'link': <String, dynamic>{'@id': 'https://cir.nii.ac.jp/crid/1040566'},
            },
          ],
        }),
      ),
      'open_canada': (
        expectedCountry: 'CA',
        expectedId: 'open_canada:ca-123',
        body: jsonEncode(<String, dynamic>{
          'success': true,
          'result': <String, dynamic>{
            'count': 2,
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'ca-123',
                'title': 'Canadian Clean Energy Storage Registry',
                'notes': 'NRC Canada report.',
                'organization': <String, dynamic>{'title': 'Natural Resources Canada'},
                'metadata_modified': '2025-01-20T00:00:00',
                'resources': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'format': 'PDF',
                    'url': 'https://open.canada.ca/data/report.pdf',
                  },
                ],
              },
            ],
          },
        }),
      ),
      'csiro_au': (
        expectedCountry: 'AU',
        expectedId: 'csiro_au:50577',
        body: jsonEncode(<String, dynamic>{
          'totalResults': '14',
          'dataCollections': <Map<String, dynamic>>[
            <String, dynamic>{
              'dataCollectionId': 50577,
              'doi': '10.25919/50577',
              'title': 'CSIRO Lead-Acid & Lithium Testing Dataset',
              'description': 'Australian energy trials.',
              'leadResearcher': 'Moore, Tim',
              'published': '2024-09-01T00:00:00Z',
              'landingPage': <String, dynamic>{
                'href': 'https://data.csiro.au/collection/csiro:50577',
              },
            },
          ],
        }),
      ),
      'internet_archive': (
        expectedCountry: 'US',
        expectedId: 'internet_archive:uspat10077569',
        body: jsonEncode(<String, dynamic>{
          'response': <String, dynamic>{
            'numFound': 44,
            'docs': <Map<String, dynamic>>[
              <String, dynamic>{
                'identifier': 'uspat10077569',
                'title': 'USPTO Archive Patent 10077569',
                'description': <String>['Lithium battery separator patent archive.'],
                'creator': 'United States Patent Office',
                'date': '2021-01-01T00:00:00Z',
              },
            ],
          },
        }),
      ),
      'plos': (
        expectedCountry: 'US',
        expectedId: 'plos:10.1371/journal.pone.0058',
        body: jsonEncode(<String, dynamic>{
          'response': <String, dynamic>{
            'numFound': 33,
            'docs': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': '10.1371/journal.pone.0058',
                'title_display': 'Open Access Cathode Kinetics',
                'abstract': <String>['Electrochemical characterization.'],
                'author_display': <String>['Fakhar, K.'],
                'journal': 'PLoS ONE',
                'publication_date': '2024-08-12T00:00:00Z',
              },
            ],
          },
        }),
      ),
    };

    test('catalog registers all 16 unique IDs', () {
      expect(kInternationalRegistryIds, hasLength(16));
      expect(kInternationalRegistryIds.toSet(), hasLength(16));
    });

    for (final entry in fixtures.entries) {
      final providerId = entry.key;
      final fixture = entry.value;
      test('$providerId searches and normalizes mock JSON cleanly', () async {
        final client = MockClient((request) async {
          expect(request.method, equals('GET'));
          return http.Response.bytes(
            utf8.encode(fixture.body),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        });

        final provider = createInternationalRegistryProvider(
          providerId,
          httpClient: ResilientHttpClient(
            client: client,
            maxRetries: 0,
            providerId: providerId,
          ),
        );
        addTearDown((provider as InternationalRegistryProvider).close);

        final res = await provider.search(
          const SearchQuery(query: 'solid state battery', pageSize: 5),
        );
        expect(res.items, hasLength(1));
        expect(res.items.single.id, equals(fixture.expectedId));
        expect(res.items.single.source, equals(providerId));
        expect(res.items.single.country, equals(fixture.expectedCountry));
        expect(res.items.single.title, isNotEmpty);
      });
    }

    test('pubmed_us runs two-step esearch + esummary and parses Patent items',
        () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('esearch.fcgi')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'esearchresult': <String, dynamic>{
                'count': '2',
                'idlist': <String>['43206225'],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('esummary.fcgi')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'result': <String, dynamic>{
                'uids': <String>['43206225'],
                '43206225': <String, dynamic>{
                  'uid': '43206225',
                  'title': 'Solid-state lithium biomedical sensor.',
                  'pubdate': '2026 Nov 24',
                  'source': 'Sci Bull',
                  'authors': <Map<String, dynamic>>[
                    <String, dynamic>{'name': 'Wu H'},
                  ],
                  'articleids': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'idtype': 'doi',
                      'value': '10.1016/j.scib.2026.01',
                    },
                  ],
                },
              },
            }),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final provider = createInternationalRegistryProvider(
        'pubmed_us',
        httpClient: ResilientHttpClient(
          client: client,
          maxRetries: 0,
          providerId: 'pubmed_us',
        ),
      );
      addTearDown((provider as PubMedPatentProvider).close);

      final res = await provider.search(
        const SearchQuery(query: 'solid state lithium', pageSize: 5),
      );
      expect(res.totalCount, equals(2));
      expect(res.items, hasLength(1));
      expect(res.items.single.id, equals('pubmed_us:43206225'));
      expect(res.items.single.country, equals('US'));
      expect(res.items.single.inventors, equals(const <String>['Wu H']));
      expect(
        res.items.single.sourceUrl,
        equals('https://pubmed.ncbi.nlm.nih.gov/43206225/'),
      );
    });

    test('InternationalRegistryProvider maps HTTP errors to ProviderException',
        () async {
      final client = MockClient((_) async => http.Response('Server Error', 500));
      final provider = createInternationalRegistryProvider(
        'osti_us',
        httpClient: ResilientHttpClient(
          client: client,
          maxRetries: 0,
          providerId: 'osti_us',
        ),
      );
      addTearDown((provider as InternationalRegistryProvider).close);

      await expectLater(
        () => provider.search(const SearchQuery(query: 'battery')),
        throwsA(
          isA<ProviderException>()
              .having((e) => e.providerId, 'providerId', 'osti_us')
              .having((e) => e.statusCode, 'statusCode', 500),
        ),
      );
    });
  });
}
