import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('CustomAiProvider', () {
    test('validates HTTP/HTTPS provider URLs', () {
      expect(CustomAiProvider.isValidProviderUrl('https://api.openai.com/v1'), isTrue);
      expect(CustomAiProvider.isValidProviderUrl('http://localhost:11434/v1'), isTrue);
      expect(CustomAiProvider.isValidProviderUrl('https://api.deepseek.com'), isTrue);
      expect(CustomAiProvider.isValidProviderUrl(''), isFalse);
      expect(CustomAiProvider.isValidProviderUrl('   '), isFalse);
      expect(CustomAiProvider.isValidProviderUrl('ftp://example.com/v1'), isFalse);
      expect(CustomAiProvider.isValidProviderUrl('not-a-url'), isFalse);
      expect(CustomAiProvider.isValidProviderUrl('https://'), isFalse);
    });

    test('uses OpenAI-compatible /v1/chat/completions with Bearer auth and parses refinement/rerank/execute', () async {
      final recorded = <http.Request>[];
      final mockHttp = MockClient((request) async {
        recorded.add(request);
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final messages = body['messages'] as List<dynamic>;
        final prompt = (messages.first as Map)['content'] as String;

        if (prompt.contains('"translations"')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'choices': <Map<String, Object?>>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': '```json\n${jsonEncode(<String, Object?>{
                      'exactPhrase': 'solid state lithium battery',
                      'translations': <String, String>{
                        'en': 'solid state lithium battery',
                        'ru': 'твердотельный литиевый аккумулятор',
                        'de': 'Festkörper-Lithiumbatterie',
                      },
                      'ipcCodes': <String>['h01m 10/052'],
                      'synonyms': <String>['all-solid-state battery'],
                    })}\n```',
                  },
                },
              ],
              'usage': <String, int>{'total_tokens': 142},
            }),
            200,
            headers: const <String, String>{
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }

        if (prompt.contains('"results"')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'choices': <Map<String, Object?>>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': jsonEncode(<String, Object?>{
                      'results': <Map<String, Object?>>[
                        <String, Object?>{
                          'id': 'p1',
                          'score': 91.5,
                          'explanation': 'Точное совпадение технологии.',
                        },
                      ],
                    }),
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
          jsonEncode(<String, Object?>{
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'message': <String, Object?>{
                  'content': 'Concise summary output',
                },
              },
            ],
            'usage': <String, int>{'total_tokens': 33},
          }),
          200,
        );
      });

      final provider = CustomAiProvider(
        baseUrl: 'https://openrouter.ai/api/v1',
        apiKey: 'sk-or-test-key',
        model: 'custom/model-v1',
        httpClient: ResilientHttpClient(client: mockHttp, maxRetries: 0),
      );

      expect(provider.mode, AiMode.byok);
      expect(await provider.isAvailable(), isTrue);

      final refinement = await provider.refineAndTranslateQuery(
        'solid state lithium battery',
        targetLanguages: const <String>['en', 'ru', 'de'],
      );
      expect(refinement, isNotNull);
      expect(refinement!.exactPhrase, 'solid state lithium battery');
      expect(refinement.translations['ru'], 'твердотельный литиевый аккумулятор');
      expect(refinement.ipcCodes, <String>['H01M10/052']);
      expect(refinement.synonyms, <String>['all-solid-state battery']);

      final firstReq = recorded.first;
      expect(
        firstReq.url.toString(),
        'https://openrouter.ai/api/v1/chat/completions',
      );
      expect(firstReq.headers['Authorization'], 'Bearer sk-or-test-key');
      final firstBody = jsonDecode(firstReq.body) as Map<String, dynamic>;
      expect(firstBody['model'], 'custom/model-v1');

      final scores = await provider.rerankPatents(
        'solid state battery',
        const <Patent>[
          Patent(
            id: 'p1',
            source: 'google_patents',
            number: 'US123456B2',
            country: 'US',
            title: 'Solid-state lithium battery',
            language: 'en',
          ),
        ],
      );
      expect(scores, isNotNull);
      expect(scores!['p1']!.score, 91.5);
      expect(scores['p1']!.explanation, 'Точное совпадение технологии.');

      final aiResult = await provider.execute(
        const AiTask(type: AiTaskType.custom, input: 'Summarize'),
      );
      expect(aiResult.output, 'Concise summary output');
      expect(aiResult.tokensUsed, 33);
    });

    test('resolves bare host URLs, full chat/completions URLs, responses, anthropic, and generateContent endpoints', () async {
      final requests = <http.Request>[];
      final mockHttp = MockClient((request) async {
        requests.add(request);
        final path = request.url.path;
        if (path.endsWith('/messages')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'content': <Map<String, String>>[
                <String, String>{'type': 'text', 'text': 'anthropic ok'},
              ],
              'usage': <String, int>{'input_tokens': 10, 'output_tokens': 15},
            }),
            200,
          );
        }
        if (path.endsWith('/responses')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'output_text': 'responses ok',
              'usage': <String, int>{'total_tokens': 21},
            }),
            200,
          );
        }
        if (path.contains(':generateContent')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'candidates': <Map<String, Object?>>[
                <String, Object?>{
                  'content': <String, Object?>{
                    'parts': <Map<String, String>>[
                      <String, String>{'text': 'gen ok'},
                    ],
                  },
                },
              ],
              'usageMetadata': <String, int>{'totalTokenCount': 12},
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'message': <String, String>{'content': 'openai ok'},
              },
            ],
          }),
          200,
        );
      });

      final client = ResilientHttpClient(client: mockHttp, maxRetries: 0);

      // Bare DeepSeek host -> /v1/chat/completions + default model deepseek-chat
      final deepseek = CustomAiProvider(
        baseUrl: 'https://api.deepseek.com',
        apiKey: 'ds-key',
        httpClient: client,
      );
      expect(
        (await deepseek.execute(const AiTask(type: AiTaskType.custom, input: 'hi'))).output,
        'openai ok',
      );
      expect(requests.last.url.toString(), 'https://api.deepseek.com/v1/chat/completions');
      expect((jsonDecode(requests.last.body) as Map)['model'], 'deepseek-chat');

      // Full /chat/completions endpoint used verbatim
      final verbatim = CustomAiProvider(
        baseUrl: 'https://my-proxy.example.com/custom/chat/completions',
        apiKey: 'px-key',
        model: 'local-llama',
        httpClient: client,
      );
      await verbatim.execute(const AiTask(type: AiTaskType.custom, input: 'hi'));
      expect(
        requests.last.url.toString(),
        'https://my-proxy.example.com/custom/chat/completions',
      );

      // Anthropic endpoint -> /v1/messages + x-api-key + anthropic-version
      final anthropic = CustomAiProvider(
        baseUrl: 'https://api.anthropic.com',
        apiKey: 'ant-key',
        httpClient: client,
      );
      final antResult = await anthropic.execute(
        const AiTask(type: AiTaskType.custom, input: 'hi'),
      );
      expect(antResult.output, 'anthropic ok');
      expect(antResult.tokensUsed, 25);
      expect(requests.last.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(requests.last.headers['x-api-key'], 'ant-key');
      expect(requests.last.headers['anthropic-version'], '2023-06-01');

      // OpenAI /responses endpoint
      final responses = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1/responses',
        apiKey: 'oa-key',
        httpClient: client,
      );
      final respResult = await responses.execute(
        const AiTask(type: AiTaskType.custom, input: 'hi'),
      );
      expect(respResult.output, 'responses ok');
      expect(respResult.tokensUsed, 21);
      expect(requests.last.url.toString(), 'https://api.openai.com/v1/responses');

      // :generateContent endpoint compatibility
      final gen = CustomAiProvider(
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'g-key',
        httpClient: client,
      );
      final genResult = await gen.execute(
        const AiTask(type: AiTaskType.custom, input: 'hi'),
      );
      expect(genResult.output, 'gen ok');
      expect(genResult.tokensUsed, 12);
      expect(
        requests.last.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=g-key',
      );
    });

    test('falls back to null cleanly on HTTP errors or invalid JSON', () async {
      final errorHttp = MockClient((_) async => http.Response('rate limited', 429));
      final provider = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'test-key',
        httpClient: ResilientHttpClient(client: errorHttp, maxRetries: 0),
      );
      expect(
        await provider.refineAndTranslateQuery(
          'battery',
          targetLanguages: const <String>['en', 'ru'],
        ),
        isNull,
      );
      expect(
        await provider.rerankPatents(
          'battery',
          const <Patent>[
            Patent(
              id: 'p1',
              source: 's',
              number: 'US1',
              country: 'US',
              title: 'Battery',
              language: 'en',
            ),
          ],
        ),
        isNull,
      );

      final badJsonHttp = MockClient(
        (_) async => http.Response(
          jsonEncode(<String, Object?>{
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'message': <String, String>{'content': 'not valid json'},
              },
            ],
          }),
          200,
        ),
      );
      final badJsonProvider = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'test-key',
        httpClient: ResilientHttpClient(client: badJsonHttp, maxRetries: 0),
      );
      expect(
        await badJsonProvider.refineAndTranslateQuery(
          'battery',
          targetLanguages: const <String>['en'],
        ),
        isNull,
      );
    });

    test('resolveModelsUri resolves endpoints across all supported protocols', () {
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://api.openai.com/v1'),
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'k',
        ).toString(),
        'https://api.openai.com/v1/models',
      );
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://api.openai.com/v1/chat/completions'),
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'k',
        ).toString(),
        'https://api.openai.com/v1/models',
      );
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://api.deepseek.com'),
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'k',
        ).toString(),
        'https://api.deepseek.com/v1/models',
      );
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://openrouter.ai/api/v1'),
          protocol: AiApiProtocol.openAiCompatible,
          apiKey: 'k',
        ).toString(),
        'https://openrouter.ai/api/v1/models',
      );
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://api.anthropic.com/v1/messages'),
          protocol: AiApiProtocol.anthropic,
          apiKey: 'k',
        ).toString(),
        'https://api.anthropic.com/v1/models',
      );
      expect(
        CustomAiProvider.resolveModelsUri(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent'),
          protocol: AiApiProtocol.googleGenerateContent,
          apiKey: 'g-key',
        ).toString(),
        'https://generativelanguage.googleapis.com/v1beta/models?key=g-key',
      );
    });

    test('listModels parses OpenAI, Anthropic, and generateContent responses and filters non-chat models', () async {
      final requests = <http.Request>[];
      final mockHttp = MockClient((request) async {
        requests.add(request);
        if (request.url.host.contains('anthropic.com')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'data': <Map<String, String>>[
                <String, String>{
                  'id': 'claude-3-5-haiku-latest',
                  'display_name': 'Claude 3.5 Haiku',
                },
              ],
            }),
            200,
          );
        }
        if (request.url.host.contains('generativelanguage.googleapis.com')) {
          return http.Response(
            jsonEncode(<String, Object?>{
              'models': <Map<String, Object?>>[
                <String, Object?>{
                  'name': 'models/gemini-2.5-flash',
                  'displayName': 'Gemini 2.5 Flash',
                  'supportedGenerationMethods': <String>['generateContent'],
                },
                <String, Object?>{
                  'name': 'models/text-embedding-004',
                  'displayName': 'Embedding 004',
                  'supportedGenerationMethods': <String>['embedContent'],
                },
              ],
            }),
            200,
          );
        }
        if (request.headers['Authorization'] == 'Bearer bad-key') {
          return http.Response('unauthorized', 401);
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'data': <Map<String, String>>[
              <String, String>{'id': 'whisper-1', 'owned_by': 'openai'},
              <String, String>{'id': 'text-embedding-3-small', 'owned_by': 'openai'},
              <String, String>{'id': 'dall-e-3', 'owned_by': 'openai'},
              <String, String>{'id': 'gpt-4o-mini', 'owned_by': 'openai'},
              <String, String>{'id': 'gpt-4.1', 'owned_by': 'openai'},
              <String, String>{'id': 'GPT-4O-MINI', 'owned_by': 'openai'},
            ],
          }),
          200,
        );
      });

      final client = ResilientHttpClient(client: mockHttp, maxRetries: 0);

      final openAi = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'ok-key',
        httpClient: client,
      );
      final openAiModels = await openAi.listModels();
      expect(openAiModels.map((m) => m.id).toList(), <String>['gpt-4.1', 'gpt-4o-mini']);
      expect(requests.last.headers['Authorization'], 'Bearer ok-key');

      final anthropic = CustomAiProvider(
        baseUrl: 'https://api.anthropic.com',
        apiKey: 'ant-key',
        httpClient: client,
      );
      final antModels = await anthropic.listModels();
      expect(antModels.single.id, 'claude-3-5-haiku-latest');
      expect(antModels.single.label, 'Claude 3.5 Haiku (claude-3-5-haiku-latest)');
      expect(requests.last.headers['x-api-key'], 'ant-key');
      expect(requests.last.headers['anthropic-version'], '2023-06-01');

      final gen = CustomAiProvider(
        baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
        apiKey: 'g-key',
        httpClient: client,
      );
      final genModels = await gen.listModels();
      expect(genModels.map((m) => m.id).toList(), <String>['gemini-2.5-flash']);

      final failing = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'bad-key',
        httpClient: client,
      );
      expect(
        () => failing.listModels(),
        throwsA(isA<ProviderException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
    });

    test('translatePatentText chunks long sections and strips markdown fences', () async {
      final calls = <http.Request>[];
      final mockHttp = MockClient((request) async {
        calls.add(request);
        return http.Response(
          jsonEncode(<String, Object?>{
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'message': <String, String>{
                  'content': '```\nПереведённый фрагмент ${calls.length}\n```',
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

      final provider = CustomAiProvider(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: 'sk-test-tr',
        httpClient: ResilientHttpClient(client: mockHttp, maxRetries: 0),
      );
      final source = '${'Paragraph one. ' * 20}\n\n${'Paragraph two. ' * 20}';
      final translated = await provider.translatePatentText(
        text: source,
        sourceLang: 'en',
        targetLang: 'ru',
        sectionName: 'abstract',
        maxChunkChars: 320,
      );
      expect(calls.length, 2);
      expect(translated, 'Переведённый фрагмент 1\n\nПереведённый фрагмент 2');
      final body = jsonDecode(calls.first.body) as Map<String, dynamic>;
      final prompt =
          ((body['messages'] as List).first as Map)['content'] as String;
      expect(prompt, contains('abstract'));
      expect(prompt, contains('from "en" to "ru"'));
    });
  });
}
