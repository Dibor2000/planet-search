import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('FreeQueryTranslator', () {
    test('translates via Clients5 primary JSON formats and caches result',
        () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        expect(request.url.queryParameters['tl'], anyOf('en', 'de'));
        if (request.url.queryParameters['tl'] == 'de') {
          return http.Response.bytes(
            utf8.encode(jsonEncode(<String>['intelligentes Schloss'])),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<List<String>>[
              <String>['brewing', 'ru'],
            ]),
          ),
          200,
        );
      });

      final translator = FreeQueryTranslator(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(translator.close);

      final en = await translator.translate(
        'пивоварение',
        sourceLang: 'ru',
        targetLang: 'en',
      );
      expect(en, equals('brewing'));

      // Repeated lookup comes from in-memory cache.
      final cachedEn = await translator.translate(
        'пивоварение',
        sourceLang: 'ru',
        targetLang: 'en',
      );
      expect(cachedEn, equals('brewing'));
      expect(calls, equals(1));

      final de = await translator.translate(
        'умный замок',
        sourceLang: 'ru',
        targetLang: 'de',
      );
      expect(de, equals('intelligentes Schloss'));
    });

    test('falls back to MyMemory when Clients5 returns HTTP 429 and rejects Cyrillic echo',
        () async {
      final client = MockClient((request) async {
        if (request.url.host == 'clients5.google.com') {
          return http.Response('Too Many Requests', 429);
        }
        final langPair = request.url.queryParameters['langpair'];
        if (langPair == 'ru|en' &&
            request.url.queryParameters['q'] == 'пивоварение') {
          // Echoing Cyrillic back should be ignored.
          return http.Response.bytes(
            utf8.encode(
              jsonEncode(<String, dynamic>{
                'responseStatus': 200,
                'responseData': <String, dynamic>{
                  'translatedText': 'пивоварение',
                },
              }),
            ),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(<String, dynamic>{
              'responseStatus': 200,
              'quotaFinished': false,
              'responseData': <String, dynamic>{
                'translatedText': 'smart lock',
              },
            }),
          ),
          200,
        );
      });

      final translator = FreeQueryTranslator(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(translator.close);

      final rejectedEcho = await translator.translate(
        'пивоварение',
        sourceLang: 'ru',
        targetLang: 'en',
      );
      expect(rejectedEcho, isNull);

      final fallback = await translator.translate(
        'умный замок',
        sourceLang: 'ru',
        targetLang: 'en',
      );
      expect(fallback, equals('smart lock'));
    });

    test('returns null cleanly on total offline failure', () async {
      final client = MockClient(
        (_) async => throw http.ClientException('Offline'),
      );
      final translator = FreeQueryTranslator(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(translator.close);

      final res = await translator.translate(
        'пивоварение',
        sourceLang: 'ru',
        targetLang: 'en',
      );
      expect(res, isNull);
    });

    test('QueryPreparationService translates non-glossary Russian query via FreeQueryTranslator without AI key',
        () async {
      final client = MockClient((request) async {
        final tl = request.url.queryParameters['tl'];
        final translated = switch (tl) {
          'en' => 'brewing',
          'de' => 'Brauen',
          'fr' => 'brassage',
          'ja' => '醸造',
          'zh-CN' => '酿造',
          'ko' => '양조',
          'es' => 'elaboración de cerveza',
          _ => '',
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(<String>[translated])),
          200,
        );
      });

      final freeTranslator = FreeQueryTranslator(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(freeTranslator.close);

      final dictionary = PatentDictionary.fromJsonStrings(
        glossaryJson: '{"terms": []}',
        synonymsEnJson: '{"groups": []}',
        synonymsRuJson: '{"groups": []}',
        ipcCpcJson: '{"entries": []}',
      );

      final service = QueryPreparationService(
        dictionary: dictionary,
        freeTranslator: freeTranslator,
      );

      final prepared = await service.prepare('пивоварение');
      expect(prepared.englishQuery, equals('brewing'));
      expect(prepared.translatedQueriesByLang['en'], equals('brewing'));
      expect(prepared.translatedQueriesByLang['de'], equals('Brauen'));
      expect(prepared.translatedQueriesByLang['fr'], equals('brassage'));
      expect(prepared.translatedQueriesByLang['ja'], equals('醸造'));
      expect(prepared.translatedQueriesByLang['zh'], equals('酿造'));
      expect(prepared.translatedQueriesByLang['ko'], equals('양조'));
      expect(
        prepared.translatedQueriesByLang['es'],
        equals('elaboración de cerveza'),
      );
    });

    test(
        'aligns translated terms into QueryConcepts for symmetric cross-lingual BM25 ranking and builds multi-language plans',
        () async {
      final client = MockClient((request) async {
        final tl = request.url.queryParameters['tl'];
        final translated = switch (tl) {
          'en' => 'brewing',
          'de' => 'Brauen',
          'fr' => 'brassage',
          'ja' => '醸造',
          'zh-CN' => '酿造',
          'ko' => '양조',
          'es' => 'elaboración de cerveza',
          _ => '',
        };
        return http.Response.bytes(
          utf8.encode(jsonEncode(<String>[translated])),
          200,
        );
      });

      final freeTranslator = FreeQueryTranslator(
        httpClient: ResilientHttpClient(client: client, maxRetries: 0),
      );
      addTearDown(freeTranslator.close);

      final dictionary = PatentDictionary.fromJsonStrings(
        glossaryJson: '{"terms": []}',
        synonymsEnJson: '{"groups": []}',
        synonymsRuJson: '{"groups": []}',
        ipcCpcJson: '{"entries": []}',
      );

      final service = QueryPreparationService(
        dictionary: dictionary,
        freeTranslator: freeTranslator,
      );

      final prepared = await service.prepare('пивоварение');
      const ranker = PatentRanker();
      final patents = <Patent>[
        const Patent(
          id: 'ru-1',
          source: 'rospatent_api',
          number: 'RU2800001C1',
          country: 'RU',
          title: 'Способ пивоварение и сусловарочный котел',
          language: 'ru',
        ),
        const Patent(
          id: 'us-1',
          source: 'google_patents',
          number: 'US11000001B2',
          country: 'US',
          title: 'Brewing apparatus and mash control method',
          language: 'en',
        ),
        const Patent(
          id: 'de-1',
          source: 'econbiz_de',
          number: 'DE102020001A1',
          country: 'DE',
          title: 'Verfahren zum Brauen von Malzgetränken',
          language: 'de',
        ),
        const Patent(
          id: 'fr-1',
          source: 'hal_fr',
          number: 'FR3000001A1',
          country: 'FR',
          title: 'Procédé de brassage automatisé',
          language: 'fr',
        ),
        const Patent(
          id: 'jp-1',
          source: 'cinii_jp',
          number: 'JP2022000001A',
          country: 'JP',
          title: '醸造装置および制御方法',
          language: 'ja',
        ),
      ];

      final ranked = ranker.rank(patents, prepared);
      final byId = <String, Patent>{for (final p in ranked) p.id: p};
      expect(byId['ru-1']!.score, greaterThan(0));
      expect(byId['us-1']!.score, greaterThan(0));
      expect(byId['de-1']!.score, greaterThan(0));
      expect(byId['fr-1']!.score, greaterThan(0));
      expect(byId['jp-1']!.score, greaterThan(0));

      const builder = ProviderQueryBuilder();
      final plans = builder.buildNativeLanguagePlans(
        prepared: prepared,
        providerIds: const <String>[
          'google_patents',
          'openalex',
          'hal_fr',
          'econbiz_de',
          'cinii_jp',
        ],
        tier: SearchTier.exact,
      );

      final langsByProvider = <String, Set<String>>{};
      for (final plan in plans) {
        langsByProvider
            .putIfAbsent(plan.providerId, () => <String>{})
            .add(plan.language ?? 'default');
      }

      expect(
        langsByProvider['google_patents'],
        containsAll(<String>['en', 'de', 'fr', 'zh', 'ja', 'ko', 'es', 'ru']),
      );
      expect(
        langsByProvider['openalex'],
        containsAll(<String>['en', 'de', 'fr', 'es', 'zh', 'ja', 'ko']),
      );
      expect(langsByProvider['hal_fr'], containsAll(<String>['fr', 'en']));
      expect(langsByProvider['econbiz_de'], containsAll(<String>['de', 'en']));
      expect(langsByProvider['cinii_jp'], containsAll(<String>['ja', 'en']));
    });
  });
}
