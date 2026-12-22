import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _FakeBackend implements TranslationBackend {
  _FakeBackend({
    required this.backendId,
    required this.available,
    required this.handler,
  });

  @override
  final String backendId;
  final bool available;
  final Future<List<String>> Function(List<String> texts) handler;
  int calls = 0;

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async =>
      available;

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) {
    calls++;
    return handler(texts);
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  group('OnlineMachineTranslationBackend', () {
    test('parses Google GTX response and chunks long text', () async {
      final requestedQueries = <String>[];
      final mockHttp = MockClient((request) async {
        expect(request.url.host, 'translate.googleapis.com');
        final q = request.url.queryParameters['q'] ?? '';
        requestedQueries.add(q);
        return http.Response(
          jsonEncode(<dynamic>[
            <dynamic>[
              <dynamic>['Переведено: $q', q, null, null, 1],
            ],
            null,
            'en',
          ]),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });

      final backend = OnlineMachineTranslationBackend(
        httpClient: ResilientHttpClient(client: mockHttp, maxRetries: 0),
        maxChunkChars: 60,
      );

      expect(
        await backend.isAvailable(sourceLang: 'en-US', targetLang: 'ru'),
        isTrue,
      );
      expect(
        await backend.isAvailable(sourceLang: 'ru', targetLang: 'ru'),
        isFalse,
      );

      const longText =
          'A solid-state lithium battery electrolyte membrane. It improves ionic conductivity and thermal stability significantly.';
      final translated = await backend.translateBatch(
        const <String>[longText],
        sourceLang: 'en-US',
        targetLang: 'ru',
      );
      expect(requestedQueries.length, greaterThanOrEqualTo(2));
      expect(translated.single, contains('Переведено:'));
      expect(translated.single, contains('thermal stability'));
    });

    test('falls back from GTX 503 -> Clients5 -> MyMemory', () async {
      final hitHosts = <String>[];
      final mockHttp = MockClient((request) async {
        hitHosts.add(request.url.host);
        if (request.url.host == 'translate.googleapis.com') {
          return http.Response('unavailable', 503);
        }
        if (request.url.host == 'clients5.google.com') {
          return http.Response('blocked', 429);
        }
        return http.Response(
          jsonEncode(<String, Object?>{
            'responseStatus': 200,
            'responseData': <String, String>{
              'translatedText': 'Твердотельная батарея',
            },
          }),
          200,
          headers: const <String, String>{
            'content-type': 'application/json; charset=utf-8',
          },
        );
      });

      final backend = OnlineMachineTranslationBackend(
        httpClient: ResilientHttpClient(client: mockHttp, maxRetries: 0),
      );
      final translated = await backend.translateBatch(
        const <String>['Solid-state battery'],
        sourceLang: 'en',
        targetLang: 'ru',
      );
      expect(translated.single, 'Твердотельная батарея');
      expect(
        hitHosts,
        <String>[
          'translate.googleapis.com',
          'clients5.google.com',
          'api.mymemory.translated.net',
        ],
      );
    });

    test('throws ProviderException when all mirrors fail', () async {
      final mockHttp = MockClient((_) async => http.Response('offline', 503));
      final backend = OnlineMachineTranslationBackend(
        httpClient: ResilientHttpClient(client: mockHttp, maxRetries: 0),
      );
      expect(
        () => backend.translateBatch(
          const <String>['Hello world'],
          sourceLang: 'en',
          targetLang: 'ru',
        ),
        throwsA(isA<ProviderException>()),
      );
    });
  });

  group('CompositeTranslationBackend', () {
    test('prefers first available backend and falls back on error', () async {
      final offline = _FakeBackend(
        backendId: 'offline_nmt',
        available: true,
        handler: (texts) async => texts.map((t) => 'OFF:$t').toList(),
      );
      final online = _FakeBackend(
        backendId: 'online_mt',
        available: true,
        handler: (texts) async => texts.map((t) => 'ON:$t').toList(),
      );

      final composite = CompositeTranslationBackend(
        backends: <TranslationBackend>[offline, online],
      );
      expect(
        await composite.translateBatch(
          const <String>['abc'],
          sourceLang: 'en',
          targetLang: 'ru',
        ),
        <String>['OFF:abc'],
      );
      expect(offline.calls, 1);
      expect(online.calls, 0);

      final failingOffline = _FakeBackend(
        backendId: 'offline_nmt',
        available: true,
        handler: (_) async => throw StateError('dll missing'),
      );
      final fallbackComposite = CompositeTranslationBackend(
        backends: <TranslationBackend>[failingOffline, online],
      );
      expect(
        await fallbackComposite.translateBatch(
          const <String>['abc'],
          sourceLang: 'en',
          targetLang: 'ru',
        ),
        <String>['ON:abc'],
      );
      expect(online.calls, 1);
    });
  });
}
