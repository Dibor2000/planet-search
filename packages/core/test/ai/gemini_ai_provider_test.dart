import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('GeminiAiProvider', () {
    test('refineAndTranslateQuery parses strict JSON with exactPhrase, 8-language translations, ipcCodes, and synonyms', () async {
      late Uri capturedUri;
      late Map<String, dynamic> capturedBody;

      final mockClient = MockClient((request) async {
        capturedUri = request.url;
        capturedBody = jsonDecode(request.body) as Map<String, dynamic>;

        final responsePayload = <String, dynamic>{
          'candidates': <Map<String, dynamic>>[
            <String, dynamic>{
              'content': <String, dynamic>{
                'parts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'text': jsonEncode(<String, dynamic>{
                      'exactPhrase': 'solid state sulfide electrolyte',
                      'translations': <String, String>{
                        'en': 'solid state sulfide electrolyte',
                        'ru': 'твердый сульфидный электролит',
                        'zh': '固态硫化物电解质',
                        'ja': '固体硫化物電解質',
                        'ko': '고체 황화물 전해질',
                        'de': 'Festkörper-Sulfid-Elektrolyt',
                        'fr': 'électrolyte solide au sulfure',
                        'es': 'electrolito sólido de sulfuro',
                      },
                      'ipcCodes': <String>['H01M 10/0562', 'H01M10/052'],
                      'synonyms': <String>[
                        'sulfide solid electrolyte',
                        'ceramic electrolyte',
                      ],
                    }),
                  },
                ],
              },
            },
          ],
        };
        return http.Response(
          jsonEncode(responsePayload),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      });

      final provider = GeminiAiProvider(
        apiKey: 'test-gemini-key',
        httpClient: ResilientHttpClient(
          client: mockClient,
          maxRetries: 0,
        ),
      );

      expect(provider.mode, AiMode.byok);
      expect(await provider.isAvailable(), isTrue);

      final result = await provider.refineAndTranslateQuery(
        '"solid state sulfide electrolyte"',
        targetLanguages: GeminiAiProvider.defaultTargetLanguages,
      );

      expect(
        capturedUri.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=test-gemini-key',
      );
      expect(
        (capturedBody['generationConfig'] as Map<String, dynamic>)['responseMimeType'],
        'application/json',
      );

      expect(result, isNotNull);
      expect(result!.exactPhrase, 'solid state sulfide electrolyte');
      expect(result.translations.keys, containsAll(GeminiAiProvider.defaultTargetLanguages));
      expect(result.translations['ru'], 'твердый сульфидный электролит');
      expect(result.translations['zh'], '固态硫化物电解质');
      expect(result.translations['ja'], '固体硫化物電解質');
      expect(result.translations['ko'], '고체 황화물 전해질');
      expect(result.translations['de'], 'Festkörper-Sulfid-Elektrolyt');
      expect(result.translations['fr'], 'électrolyte solide au sulfure');
      expect(result.translations['es'], 'electrolito sólido de sulfuro');
      expect(result.ipcCodes, containsAll(<String>['H01M10/0562', 'H01M10/052']));
      expect(result.synonyms, contains('sulfide solid electrolyte'));
    });

    test('rerankPatents caps candidates at 15 and parses clamped 0..100 scores and explanations', () async {
      late String capturedPrompt;

      final mockClient = MockClient((request) async {
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        final contents = decoded['contents'] as List<dynamic>;
        final parts = (contents.first as Map<String, dynamic>)['parts'] as List<dynamic>;
        capturedPrompt = (parts.first as Map<String, dynamic>)['text'] as String;

        return http.Response(
          jsonEncode(<String, dynamic>{
            'candidates': <Map<String, dynamic>>[
              <String, dynamic>{
                'content': <String, dynamic>{
                  'parts': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'text': '''```json
{
  "results": [
    {"id": "p-0", "score": 96.4, "explanation": "Прямое совпадение по сульфидному электролиту"},
    {"id": "p-1", "score": 140, "explanation": "Сверхвысокий балл должен ограничиваться 100"},
    {"id": "p-2", "score": -10, "explanation": "Отрицательный балл должен ограничиваться 0"}
  ]
}
```''',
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

      final provider = GeminiAiProvider(
        apiKey: 'test-key',
        httpClient: ResilientHttpClient(client: mockClient, maxRetries: 0),
      );

      final candidates = List<Patent>.generate(
        20,
        (i) => Patent(
          id: 'p-$i',
          source: 'uspto',
          number: 'US110000${i.toString().padLeft(2, '0')}B2',
          country: 'US',
          title: 'Patent candidate $i',
          abstract: 'Abstract for candidate $i',
          language: 'en',
        ),
      );

      final scores = await provider.rerankPatents(
        'sulfide electrolyte',
        candidates,
        responseLang: 'ru',
      );

      expect(capturedPrompt, contains('"id":"p-14"'));
      expect(capturedPrompt, isNot(contains('"id":"p-15"')));
      expect(scores, isNotNull);
      expect(scores!['p-0']!.score, 96.4);
      expect(
        scores['p-0']!.explanation,
        'Прямое совпадение по сульфидному электролиту',
      );
      expect(scores['p-1']!.score, 100.0);
      expect(scores['p-2']!.score, 0.0);
    });

    test('returns null cleanly on HTTP 403, 429, network error, blocked response, and invalid JSON', () async {
      final errorClients = <http.Client>[
        MockClient((_) async => http.Response('Forbidden', 403)),
        MockClient((_) async => http.Response('Rate limited', 429)),
        MockClient((_) async => throw const SocketException('Network down')),
        MockClient((_) async => throw TimeoutException('Timed out')),
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'promptFeedback': <String, dynamic>{'blockReason': 'SAFETY'},
            }),
            200,
          ),
        ),
        MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'candidates': <Map<String, dynamic>>[
                <String, dynamic>{
                  'content': <String, dynamic>{
                    'parts': <Map<String, dynamic>>[
                      <String, dynamic>{'text': 'not-json-at-all'},
                    ],
                  },
                },
              ],
            }),
            200,
          ),
        ),
      ];

      const samplePatent = Patent(
        id: 'p-1',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        title: 'Solid electrolyte',
        language: 'en',
      );

      for (final client in errorClients) {
        final provider = GeminiAiProvider(
          apiKey: 'test-key',
          httpClient: ResilientHttpClient(client: client, maxRetries: 0),
        );

        final refined = await provider.refineAndTranslateQuery(
          'solid electrolyte',
          targetLanguages: GeminiAiProvider.defaultTargetLanguages,
        );
        expect(refined, isNull);

        final reranked = await provider.rerankPatents(
          'solid electrolyte',
          const <Patent>[samplePatent],
        );
        expect(reranked, isNull);
      }
    });

    test('returns null immediately when apiKey is empty', () async {
      var called = false;
      final provider = GeminiAiProvider(
        apiKey: '   ',
        httpClient: ResilientHttpClient(
          client: MockClient((_) async {
            called = true;
            return http.Response('{}', 200);
          }),
          maxRetries: 0,
        ),
      );

      expect(await provider.isAvailable(), isFalse);
      expect(
        await provider.refineAndTranslateQuery(
          'solid electrolyte',
          targetLanguages: const <String>['en', 'ru'],
        ),
        isNull,
      );
      expect(
        await provider.rerankPatents(
          'solid electrolyte',
          const <Patent>[
            Patent(
              id: 'p-1',
              source: 'uspto',
              number: 'US1B2',
              country: 'US',
              title: 'Title',
              language: 'en',
            ),
          ],
        ),
        isNull,
      );
      expect(called, isFalse);
    });
  });
}
