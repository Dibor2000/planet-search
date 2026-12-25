import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

Directory _resolveDictionariesDir() {
  for (final path in const <String>[
    '../../data/dictionaries',
    'data/dictionaries',
  ]) {
    final dir = Directory(path);
    if (dir.existsSync()) return dir;
  }
  throw StateError('Dictionaries directory not found');
}

class _FakePatentProvider implements PatentProvider {
  _FakePatentProvider({
    required this.id,
    required this.onSearch,
  });

  @override
  final String id;

  final Future<SearchResult> Function(
    SearchQuery query,
    CancellationToken? cancelToken,
  ) onSearch;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) =>
      onSearch(query, cancelToken);

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      null;

  @override
  Future<List<PatentImage>> getImages(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      const <PatentImage>[];

  @override
  Future<String?> getPdfUrl(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async =>
      null;
}

void main() {
  late PatentDictionary dictionary;
  late QueryPreparationService service;

  setUpAll(() async {
    dictionary = await PatentDictionary.fromDirectory(_resolveDictionariesDir());
    service = QueryPreparationService(dictionary: dictionary);
  });

  test('streams ordered SearchProgress events and skips expanded tier when exact hits >= threshold', () async {
    final receivedQueries = <String>[];
    final provider = _FakePatentProvider(
      id: 'uspto',
      onSearch: (query, _) async {
        receivedQueries.add(query.query);
        return SearchResult(
          totalCount: 5,
          items: List<Patent>.generate(
            5,
            (i) => Patent(
              id: 'us-$i',
              source: 'uspto',
              number: 'US1100000${i}B2',
              country: 'US',
              title: 'Neural network catalyst sensor $i',
              abstract: 'Deep neural network for chemical sensor analysis.',
              language: 'en',
              ipc: const <String>['G06N 3/08'],
            ),
          ),
        );
      },
    );

    final events = await service
        .executeSearch(
          query: 'нейронная сеть датчик',
          providers: <PatentProvider>[provider],
          exactThreshold: 5,
        )
        .toList();

    // Collapse consecutive duplicate stages emitted during progressive streaming.
    final collapsedStages = <SearchStage>[];
    for (final stage in events.map((e) => e.stage)) {
      if (collapsedStages.isEmpty || collapsedStages.last != stage) {
        collapsedStages.add(stage);
      }
    }
    expect(
      collapsedStages,
      <SearchStage>[
        SearchStage.preparing,
        SearchStage.translating,
        SearchStage.classifying,
        SearchStage.buildingQueries,
        SearchStage.searchingExact,
        SearchStage.deduplicating,
        SearchStage.ranking,
        SearchStage.completed,
      ],
    );

    final completed = events.last;
    expect(completed.progress, 1.0);
    expect(completed.result, isNotNull);
    expect(completed.result!.usedExpandedTier, isFalse);
    expect(completed.result!.items.length, 5);
    expect(receivedQueries.length, 1);
  });

  test('triggers expanded tier fallback when exact hits < threshold and merges results', () async {
    final provider = _FakePatentProvider(
      id: 'epo_ops',
      onSearch: (query, _) async {
        final q = query.query;
        // Exact tier uses 'apparatus' + 'filtration' (plus optional DE/FR translations).
        if (!q.contains('device') &&
            !q.contains('filtering') &&
            !q.contains('membrane')) {
          // Return 1 hit for the English exact query (< threshold 3), empty for DE/FR.
          if (!q.contains('apparatus')) {
            return const SearchResult(totalCount: 0, items: <Patent>[]);
          }
          return const SearchResult(
            totalCount: 1,
            items: <Patent>[
              Patent(
                id: 'ep-1',
                source: 'epo_ops',
                number: 'EP3910531A1',
                country: 'EP',
                title: 'Apparatus for optical filtration',
                language: 'en',
                ipc: <String>['B01D'],
              ),
            ],
          );
        }
        // Expanded tier finds additional synonym hits + duplicate EP3910531A1 on EN query.
        if (!q.contains('apparatus')) {
          return const SearchResult(totalCount: 0, items: <Patent>[]);
        }
        return const SearchResult(
          totalCount: 3,
          items: <Patent>[
            Patent(
              id: 'ep-1-rich',
              source: 'epo_ops',
              number: 'EP 3910531 A1',
              country: 'EP',
              title: 'Apparatus for optical filtration',
              abstract: 'Membrane apparatus for optical fluid filtration.',
              language: 'en',
              ipc: <String>['B01D'],
            ),
            Patent(
              id: 'ep-2',
              source: 'epo_ops',
              number: 'EP3922000A1',
              country: 'EP',
              title: 'Membrane device for fluid filtering',
              abstract: 'Device using semipermeable membrane.',
              language: 'en',
              ipc: <String>['B01D'],
            ),
          ],
        );
      },
    );

    final events = await service
        .executeSearch(
          query: 'apparatus filtration',
          providers: <PatentProvider>[provider],
          exactThreshold: 3,
        )
        .toList();

    expect(
      events.map((e) => e.stage).toList(),
      containsAllInOrder(<SearchStage>[
        SearchStage.searchingExact,
        SearchStage.searchingExpanded,
        SearchStage.deduplicating,
        SearchStage.ranking,
        SearchStage.completed,
      ]),
    );
    final result = events.last.result!;
    expect(result.usedExpandedTier, isTrue);
    expect(result.totalRawHits, 3);
    expect(result.deduplicatedCount, 2);
    expect(result.items.length, 2);
  });

  test('honors CancellationToken mid-stream and stops subsequent tiers', () async {
    final cancelToken = CancellationToken();
    var calls = 0;

    final provider = _FakePatentProvider(
      id: 'uspto',
      onSearch: (query, token) async {
        calls++;
        cancelToken.cancel();
        return const SearchResult(
          totalCount: 1,
          items: <Patent>[
            Patent(
              id: 'us-1',
              source: 'uspto',
              number: 'US11111111B2',
              country: 'US',
              title: 'Sensor device',
              language: 'en',
            ),
          ],
        );
      },
    );

    final events = await service
        .executeSearch(
          query: 'sensor device',
          providers: <PatentProvider>[provider],
          cancelToken: cancelToken,
        )
        .toList();

    expect(calls, 1);
    expect(events.last.stage, SearchStage.cancelled);
    expect(
      events.any((e) => e.stage == SearchStage.searchingExpanded),
      isFalse,
    );
    expect(events.any((e) => e.stage == SearchStage.completed), isFalse);
  });

  test('returns partial results when one provider fails', () async {
    final failingProvider = _FakePatentProvider(
      id: 'epo_ops',
      onSearch: (_, __) async {
        throw const ProviderRateLimitException(
          '429 quota exceeded',
          providerId: 'epo_ops',
        );
      },
    );

    final healthyProvider = _FakePatentProvider(
      id: 'rospatent_opendata',
      onSearch: (_, __) async {
        return const SearchResult(
          totalCount: 2,
          items: <Patent>[
            Patent(
              id: 'ru-1',
              source: 'rospatent_opendata',
              number: 'RU2789456C1',
              country: 'RU',
              title: 'Датчик давления с полимерной мембраной',
              abstract: 'Чувствительный элемент датчика давления.',
              language: 'ru',
              ipc: <String>['G01L 9/00'],
            ),
          ],
        );
      },
    );

    final events = await service
        .executeSearch(
          query: 'датчик давления мембрана',
          providers: <PatentProvider>[failingProvider, healthyProvider],
          exactThreshold: 1,
        )
        .toList();

    final completed = events.last;
    expect(completed.stage, SearchStage.completed);
    final result = completed.result!;
    expect(result.isPartial, isTrue);
    expect(result.hasErrors, isTrue);
    expect(result.succeededProviders, <String>['rospatent_opendata']);
    expect(result.providerErrors.single.providerId, 'epo_ops');
    expect(result.items.length, 1);
    expect(result.items.single.number, 'RU2789456C1');
  });

  test('ranks exact-title patent #1 with >= 95% score and records exact boosts in ScoreExplanation', () async {
    const exactTitle = 'Solid state sulfide electrolyte for lithium metal battery';
    final provider = _FakePatentProvider(
      id: 'uspto',
      onSearch: (query, _) async {
        return const SearchResult(
          totalCount: 3,
          items: <Patent>[
            Patent(
              id: 'us-partial',
              source: 'uspto',
              number: 'US11000001B2',
              country: 'US',
              title: 'Lithium metal battery cathode separator',
              abstract:
                  'A battery with a solid state sulfide electrolyte for lithium metal battery separator.',
              language: 'en',
              ipc: <String>['H01M 10/052'],
            ),
            Patent(
              id: 'us-substring',
              source: 'uspto',
              number: 'US11000002B2',
              country: 'US',
              title: 'Method of making solid state sulfide electrolyte for lithium metal battery cells',
              abstract: 'Manufacturing method.',
              language: 'en',
              ipc: <String>['H01M 10/0562'],
            ),
            Patent(
              id: 'us-exact',
              source: 'uspto',
              number: 'US11000003B2',
              country: 'US',
              title: exactTitle,
              abstract: 'Sulfide glass-ceramic solid electrolyte.',
              language: 'en',
              ipc: <String>['H01M 10/0562'],
            ),
          ],
        );
      },
    );

    final events = await service
        .executeSearch(
          query: '"$exactTitle"',
          providers: <PatentProvider>[provider],
          exactThreshold: 1,
        )
        .toList();

    final result = events.last.result!;
    expect(result.preparedQuery.exactPhrase, exactTitle);
    expect(result.items.first.id, 'us-exact');
    expect(result.items.first.score, greaterThanOrEqualTo(95.0));
    expect(
      result.items.first.scoreExplanation!.fieldMatches['exactTitle'],
      greaterThanOrEqualTo(98.0),
    );
    expect(result.items[1].id, 'us-substring');
    expect(
      result.items[1].scoreExplanation!.fieldMatches['exactTitleSubstring'],
      35.0,
    );
    expect(result.items[2].id, 'us-partial');
    expect(
      result.items[2].scoreExplanation!.fieldMatches['exactAbstractPhrase'],
      18.0,
    );
  });

  test('dispatches multilingual native-language queries per registry via Gemini and falls back cleanly on Gemini error', () async {
    final dispatchedByProvider = <String, List<String>>{};

    _FakePatentProvider makeRegistry(String id, String sampleTitle) {
      return _FakePatentProvider(
        id: id,
        onSearch: (query, _) async {
          dispatchedByProvider.putIfAbsent(id, () => <String>[]).add(query.query);
          return SearchResult(
            totalCount: 1,
            items: <Patent>[
              Patent(
                id: '$id-1',
                source: id,
                number: id == 'rospatent_api' ? 'RU2799999C1' : 'EP3999999A1',
                country: id == 'rospatent_api' ? 'RU' : 'EP',
                title: sampleTitle,
                abstract: 'Solid electrolyte for battery.',
                language: id == 'rospatent_api' ? 'ru' : 'en',
                familyId: id == 'uspto' ? 'FAM-SHARED' : null,
              ),
            ],
          );
        },
      );
    }

    // 1. With Gemini AI refinement & reranking succeeding
    final mockGeminiHttp = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final prompt =
          ((body['contents'] as List).first as Map)['parts'][0]['text'] as String;
      if (prompt.contains('reranking')) {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'candidates': <Map<String, dynamic>>[
              <String, dynamic>{
                'content': <String, dynamic>{
                  'parts': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'text': jsonEncode(<String, dynamic>{
                        'results': <Map<String, dynamic>>[
                          <String, dynamic>{
                            'id': 'rospatent_api-1',
                            'score': 94.0,
                            'explanation': 'Точное соответствие по твердому электролиту',
                          },
                        ],
                      }),
                    },
                  ],
                },
              },
            ],
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      }
      return http.Response(
        jsonEncode(<String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'text': jsonEncode(<String, dynamic>{
                      'exactPhrase': null,
                      'translations': <String, String>{
                        'en': 'solid electrolyte',
                        'ru': 'твердый электролит',
                        'zh': '固体电解质',
                        'ja': '固体電解質',
                        'ko': '고체 전해질',
                        'de': 'Festkörperelektrolyt',
                        'fr': 'électrolyte solide',
                        'es': 'electrolito sólido',
                      },
                      'ipcCodes': <String>['H01M10/0562'],
                      'synonyms': <String>['ceramic electrolyte'],
                    }),
                  },
                ],
              },
            },
          ],
        }),
        200,
        headers: const <String, String>{
          'content-type': 'application/json; charset=utf-8',
        },
      );
    });

    final geminiProvider = GeminiAiProvider(
      apiKey: 'fake-key',
      httpClient: ResilientHttpClient(client: mockGeminiHttp, maxRetries: 0),
    );
    final aiService = QueryPreparationService(
      dictionary: dictionary,
      aiProvider: geminiProvider,
    );

    final providers = <PatentProvider>[
      makeRegistry('rospatent_api', 'Твердый электролит для аккумулятора'),
      makeRegistry('epo_ops', 'Solid electrolyte'),
      makeRegistry('uspto', 'Solid electrolyte'),
      makeRegistry('openalex', 'Solid electrolyte paper'),
    ];

    final aiEvents = await aiService
        .executeSearch(
          query: 'твердый электролит',
          providers: providers,
          exactThreshold: 1,
        )
        .toList();

    final aiResult = aiEvents.last.result!;
    expect(
      aiResult.preparedQuery.translatedQueriesByLang.keys,
      containsAll(QueryPreparationService.defaultTargetLanguages),
    );
    expect(
      dispatchedByProvider['rospatent_api'],
      containsAll(<String>['твердый электролит', 'solid electrolyte']),
    );
    expect(
      dispatchedByProvider['epo_ops']!.any((q) => q.contains('solid')),
      isTrue,
    );
    expect(
      dispatchedByProvider['epo_ops']!.any((q) => q.contains('Festkörperelektrolyt')),
      isTrue,
    );
    expect(
      dispatchedByProvider['epo_ops']!.any((q) => q.contains('électrolyte')),
      isTrue,
    );
    expect(dispatchedByProvider['uspto'], <String>['solid electrolyte']);
    expect(
      dispatchedByProvider['openalex'],
      containsAll(<String>['solid electrolyte', 'твердый электролит']),
    );
    final ruHit =
        aiResult.items.firstWhere((p) => p.id == 'rospatent_api-1');
    expect(ruHit.scoreExplanation!.semanticContribution, 94.0);
    expect(
      ruHit.scoreExplanation!.summary,
      contains('Точное соответствие по твердому электролиту'),
    );

    // 2. Fallback cleanly when Gemini fails with HTTP 429
    dispatchedByProvider.clear();
    final failingGemini = GeminiAiProvider(
      apiKey: 'fake-key',
      httpClient: ResilientHttpClient(
        client: MockClient((_) async => http.Response('Too Many Requests', 429)),
        maxRetries: 0,
      ),
    );
    final fallbackService = QueryPreparationService(
      dictionary: dictionary,
      aiProvider: failingGemini,
    );

    final fallbackEvents = await fallbackService
        .executeSearch(
          query: 'твердый электролит',
          providers: providers,
          exactThreshold: 1,
        )
        .toList();
    final fallbackResult = fallbackEvents.last.result!;
    expect(fallbackEvents.last.stage, SearchStage.completed);
    expect(
      fallbackResult.preparedQuery.translatedQueriesByLang['de'],
      isNotEmpty,
    );
    expect(
      fallbackResult.preparedQuery.translatedQueriesByLang['fr'],
      isNotEmpty,
    );
    expect(
      dispatchedByProvider['epo_ops']!.any((q) => q.contains('Elektrolyt')),
      isTrue,
    );
  });

  test('streams partialResult from fast provider before slow provider completes', () async {
    final dictionary = PatentDictionary.fromJsonStrings(
      glossaryJson: '{}',
      synonymsEnJson: '{}',
      synonymsRuJson: '{}',
      ipcCpcJson: '{}',
    );
    final slowGate = Completer<SearchResult>();

    final fastProvider = _FakePatentProvider(
      id: 'fast_provider',
      onSearch: (_, __) async => const SearchResult(
        items: <Patent>[
          Patent(
            id: 'fast:1',
            source: 'fast_provider',
            number: 'US1000001A1',
            country: 'US',
            title: 'Fast lithium battery separator',
            language: 'en',
          ),
        ],
        totalCount: 1,
      ),
    );
    final slowProvider = _FakePatentProvider(
      id: 'slow_provider',
      onSearch: (_, __) => slowGate.future,
    );

    final service = QueryPreparationService(dictionary: dictionary);
    final events = <SearchProgress>[];
    final partialSeen = Completer<void>();

    final sub = service
        .executeSearch(
          query: 'lithium battery',
          providers: <PatentProvider>[fastProvider, slowProvider],
          enableExpandedFallback: false,
        )
        .listen((event) {
          events.add(event);
          if (event.stage != SearchStage.completed &&
              event.partialResult != null &&
              event.partialResult!.items.isNotEmpty &&
              !partialSeen.isCompleted) {
            partialSeen.complete();
          }
        });

    await partialSeen.future.timeout(const Duration(seconds: 5));
    expect(
      events.any(
        (e) =>
            e.stage == SearchStage.searchingExact &&
            e.partialResult != null &&
            e.partialResult!.items.any((p) => p.number == 'US1000001A1'),
      ),
      isTrue,
    );
    expect(events.any((e) => e.stage == SearchStage.completed), isFalse);

    slowGate.complete(
      const SearchResult(
        items: <Patent>[
          Patent(
            id: 'slow:2',
            source: 'slow_provider',
            number: 'EP2000002A1',
            country: 'EP',
            title: 'Slow lithium battery cathode',
            language: 'en',
          ),
        ],
        totalCount: 1,
      ),
    );

    await sub.asFuture<void>();
    await sub.cancel();
    final finalEvent = events.last;
    expect(finalEvent.stage, SearchStage.completed);
    expect(
      finalEvent.result!.items.map((p) => p.number).toSet(),
      <String>{'US1000001A1', 'EP2000002A1'},
    );
  });

  test('circuit-breaks provider after first timeout or transport failure in batch', () async {
    final limiter = RateLimiter(
      maxRequests: 10,
      perDuration: const Duration(seconds: 1),
      maxConcurrent: 1,
    );
    addTearDown(limiter.dispose);

    var failingCalls = 0;
    final failingProvider = _FakePatentProvider(
      id: 'epo_ops',
      onSearch: (_, cancelToken) => limiter.run(
        () async {
          failingCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          throw const ProviderTimeoutException(
            'connection timed out',
            providerId: 'epo_ops',
          );
        },
        cancelToken: cancelToken,
      ),
    );
    final healthyProvider = _FakePatentProvider(
      id: 'rospatent_opendata',
      onSearch: (_, __) async => const SearchResult(
        totalCount: 1,
        items: <Patent>[
          Patent(
            id: 'ru-cb-1',
            source: 'rospatent_opendata',
            number: 'RU2800001C1',
            country: 'RU',
            title: 'Датчик температуры',
            language: 'ru',
          ),
        ],
      ),
    );

    final events = await service
        .executeSearch(
          query: 'датчик температуры мембрана электролит',
          providers: <PatentProvider>[failingProvider, healthyProvider],
          exactThreshold: 5,
          enableExpandedFallback: false,
        )
        .toList();

    final completed = events.last;
    expect(completed.stage, SearchStage.completed);
    expect(failingCalls, equals(1));
    final epoErrors = completed.result!.providerErrors
        .where((e) => e.providerId == 'epo_ops')
        .toList();
    expect(epoErrors, hasLength(1));
    expect(epoErrors.single.error, isA<ProviderTimeoutException>());
    expect(completed.result!.items.map((p) => p.number), contains('RU2800001C1'));
  });
}
