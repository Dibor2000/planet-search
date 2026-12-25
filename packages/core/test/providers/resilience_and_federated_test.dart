import 'dart:async';

import 'package:drift/native.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

class _StubProvider implements PatentProvider {
  _StubProvider({
    required this.id,
    this.onSearch,
    this.onGetDetails,
  });

  @override
  final String id;

  final Future<SearchResult> Function(
    SearchQuery query,
    CancellationToken? cancelToken,
  )? onSearch;

  final Future<Patent?> Function(
    String publicationNumber,
    CancellationToken? cancelToken,
  )? onGetDetails;

  int detailsCallCount = 0;
  int searchCallCount = 0;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        supportsSearch: true,
        supportsDetails: true,
      );

  @override
  Future<SearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
  }) async {
    searchCallCount++;
    if (onSearch != null) {
      return onSearch!(query, cancelToken);
    }
    return const SearchResult(items: <Patent>[], totalCount: 0);
  }

  @override
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
  }) async {
    detailsCallCount++;
    if (onGetDetails != null) {
      return onGetDetails!(publicationNumber, cancelToken);
    }
    return null;
  }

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
  group('PatentStatusNormalizer', () {
    test('maps EPO legal codes, USPTO statuses, and FIPS statuses', () {
      expect(PatentStatusNormalizer.normalize('PG25'), equals(PatentStatus.active));
      expect(PatentStatusNormalizer.normalize('FG4A'), equals(PatentStatus.active));
      expect(PatentStatusNormalizer.normalize('PLFP'), equals(PatentStatus.expired));
      expect(PatentStatusNormalizer.normalize('26'), equals(PatentStatus.revoked));
      expect(PatentStatusNormalizer.normalize('REVA'), equals(PatentStatus.revoked));
      expect(PatentStatusNormalizer.normalize('17P'), equals(PatentStatus.pending));

      expect(
        PatentStatusNormalizer.normalize('Patented Case'),
        equals(PatentStatus.active),
      );
      expect(
        PatentStatusNormalizer.normalize('Abandoned -- Failure to Respond'),
        equals(PatentStatus.revoked),
      );
      expect(
        PatentStatusNormalizer.normalize('Expired Due to Nonpayment'),
        equals(PatentStatus.expired),
      );
      expect(
        PatentStatusNormalizer.normalize('Docketed New Case - Ready for Examination'),
        equals(PatentStatus.pending),
      );

      expect(
        PatentStatusNormalizer.normalize('Действует'),
        equals(PatentStatus.active),
      );
      expect(
        PatentStatusNormalizer.normalize('Прекратил действие'),
        equals(PatentStatus.expired),
      );
      expect(
        PatentStatusNormalizer.normalize('Не действует'),
        equals(PatentStatus.expired),
      );
      expect(
        PatentStatusNormalizer.normalize('Признан недействительным'),
        equals(PatentStatus.revoked),
      );
      expect(
        PatentStatusNormalizer.normalize('На рассмотрении'),
        equals(PatentStatus.pending),
      );
      expect(PatentStatusNormalizer.normalize(null), equals(PatentStatus.unknown));
      expect(PatentStatusNormalizer.normalize(''), equals(PatentStatus.unknown));
    });
  });

  group('RateLimiter', () {
    test('enforces maxConcurrent and sliding-window maxRequests', () async {
      var now = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final limiter = RateLimiter(
        maxRequests: 2,
        perDuration: const Duration(milliseconds: 60),
        maxConcurrent: 1,
        now: () => now,
      );

      var active = 0;
      var maxActive = 0;

      final futures = List<Future<int>>.generate(3, (index) {
        return limiter.run(() async {
          active++;
          if (active > maxActive) maxActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          active--;
          return index;
        });
      });

      await Future<void>.delayed(const Duration(milliseconds: 35));
      now = now.add(const Duration(milliseconds: 70));
      final results = await Future.wait(futures);

      expect(results, equals(const <int>[0, 1, 2]));
      expect(maxActive, equals(1));
      limiter.dispose();
    });

    test('throws ProviderCancelledException when token is cancelled', () async {
      final limiter = RateLimiter(
        maxRequests: 1,
        perDuration: const Duration(seconds: 1),
      );
      final token = CancellationToken()..cancel();

      await expectLater(
        () => limiter.run(() async => 1, cancelToken: token),
        throwsA(isA<ProviderCancelledException>()),
      );
      limiter.dispose();
    });

    test('immediately cancels queued waiter when token is cancelled', () async {
      final limiter = RateLimiter(
        maxRequests: 1,
        perDuration: const Duration(seconds: 10),
        maxConcurrent: 1,
      );
      final releaseFirst = Completer<void>();
      final firstStarted = Completer<void>();

      final firstFuture = limiter.run(() async {
        firstStarted.complete();
        await releaseFirst.future;
        return 1;
      });
      await firstStarted.future;

      final queuedToken = CancellationToken();
      final queuedFuture = limiter.run(
        () async => 2,
        cancelToken: queuedToken,
      );

      queuedToken.cancel();
      await expectLater(
        queuedFuture.timeout(const Duration(milliseconds: 500)),
        throwsA(isA<ProviderCancelledException>()),
      );

      releaseFirst.complete();
      expect(await firstFuture, equals(1));
      limiter.dispose();
    });
  });

  group('ResilientHttpClient', () {
    test('retries 429 honoring Retry-After and eventually succeeds', () async {
      var attempts = 0;
      final recordedDelays = <Duration>[];

      final client = ResilientHttpClient(
        client: MockClient((_) async {
          attempts++;
          if (attempts < 3) {
            return http.Response(
              'Too Many Requests',
              429,
              headers: const <String, String>{'Retry-After': '2'},
            );
          }
          return http.Response('ok', 200);
        }),
        maxRetries: 3,
        initialBackoff: const Duration(milliseconds: 100),
        jitterRandom: () => 0.5,
        sleep: (delay) async => recordedDelays.add(delay),
      );

      final response = await client.get(Uri.parse('https://example.test/api'));
      expect(response.statusCode, equals(200));
      expect(attempts, equals(3));
      expect(recordedDelays, hasLength(2));
      expect(recordedDelays.first, equals(const Duration(seconds: 2)));
    });

    test('throws ProviderRateLimitException when 429 retries are exhausted',
        () async {
      final client = ResilientHttpClient(
        client: MockClient((_) async {
          return http.Response(
            'Rate limited',
            429,
            headers: const <String, String>{'Retry-After': '7'},
          );
        }),
        maxRetries: 1,
        sleep: (_) async {},
        providerId: 'test_provider',
      );

      await expectLater(
        () => client.get(Uri.parse('https://example.test/api')),
        throwsA(
          isA<ProviderRateLimitException>()
              .having((e) => e.retryAfter, 'retryAfter', const Duration(seconds: 7))
              .having((e) => e.providerId, 'providerId', 'test_provider'),
        ),
      );
    });

    test('retries 503 with exponential backoff and throws ProviderTimeoutException',
        () async {
      var calls = 0;
      final delays = <Duration>[];
      final retryingClient = ResilientHttpClient(
        client: MockClient((_) async {
          calls++;
          if (calls <= 2) {
            return http.Response('Unavailable', 503);
          }
          return http.Response('ok', 200);
        }),
        maxRetries: 2,
        initialBackoff: const Duration(milliseconds: 100),
        jitterRandom: () => 0.5, // factor 1.0
        sleep: (d) async => delays.add(d),
      );

      final ok = await retryingClient.get(Uri.parse('https://example.test'));
      expect(ok.body, equals('ok'));
      expect(
        delays,
        equals(const <Duration>[
          Duration(milliseconds: 100),
          Duration(milliseconds: 200),
        ]),
      );

      final timeoutClient = ResilientHttpClient(
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response('late', 200);
        }),
        timeout: const Duration(milliseconds: 10),
        maxRetries: 1,
        sleep: (_) async {},
      );

      await expectLater(
        () => timeoutClient.get(Uri.parse('https://example.test')),
        throwsA(isA<ProviderTimeoutException>()),
      );
    });

    test('throws ProviderAuthException on 401 without retrying', () async {
      var calls = 0;
      final client = ResilientHttpClient(
        client: MockClient((_) async {
          calls++;
          return http.Response('Unauthorized', 401);
        }),
        maxRetries: 3,
      );

      await expectLater(
        () => client.get(Uri.parse('https://example.test')),
        throwsA(isA<ProviderAuthException>()),
      );
      expect(calls, equals(1));
    });
  });

  group('CachedPatentProvider', () {
    late AppDatabase db;
    late DriftPatentCacheRepository cacheRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cacheRepo = DriftPatentCacheRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('caches getDetails responses and refreshes after TTL expiry', () async {
      var clock = DateTime.now().toUtc();
      var counter = 0;
      final stub = _StubProvider(
        id: 'epo_ops',
        onGetDetails: (number, _) async {
          counter++;
          return Patent(
            id: 'epo_ops:$number',
            source: 'epo_ops',
            number: number,
            country: 'EP',
            title: 'Cached Patent v$counter',
            language: 'en',
          );
        },
      );

      final cached = CachedPatentProvider(
        stub,
        cacheRepo,
        ttl: const Duration(hours: 2),
        now: () => clock,
      );

      final first = await cached.getDetails('EP3910531A1');
      final second = await cached.getDetails('EP 3910531 A1');
      expect(first, isNotNull);
      expect(second, equals(first));
      expect(stub.detailsCallCount, equals(1));

      // Advance clock past TTL (note Drift checks DateTime.now() internally only on DB;
      // CachedPatentProvider also evaluates isExpiredAt(now())).
      clock = clock.add(const Duration(hours: 3));
      final third = await cached.getDetails('EP3910531A1');
      expect(third, isNotNull);
      expect(stub.detailsCallCount, equals(2));
    });

    test('caches search responses when cacheSearchResults is enabled', () async {
      final stub = _StubProvider(
        id: 'uspto',
        onSearch: (query, _) async => SearchResult(
          items: const <Patent>[
            Patent(
              id: 'uspto:US11625641',
              source: 'uspto',
              number: 'US11625641',
              country: 'US',
              title: 'ML Classifier',
              language: 'en',
            ),
          ],
          totalCount: 1,
          page: query.page,
          pageSize: query.pageSize,
        ),
      );

      final cached = CachedPatentProvider(
        stub,
        cacheRepo,
        cacheSearchResults: true,
      );

      final r1 = await cached.search(const SearchQuery(query: 'classifier'));
      final r2 = await cached.search(const SearchQuery(query: 'classifier'));
      expect(r1.items, hasLength(1));
      expect(r2.items, hasLength(1));
      expect(stub.searchCallCount, equals(1));
    });
  });

  group('FederatedSearchService', () {
    test('merges concurrent results and returns partial results on provider failure',
        () async {
      final epo = _StubProvider(
        id: 'epo_ops',
        onSearch: (_, __) async => const SearchResult(
          items: <Patent>[
            Patent(
              id: 'epo_ops:EP3910531A1',
              source: 'epo_ops',
              number: 'EP3910531A1',
              country: 'EP',
              title: 'EP Neural Patent',
              language: 'en',
            ),
          ],
          totalCount: 10,
        ),
      );
      final uspto = _StubProvider(
        id: 'uspto',
        onSearch: (_, __) async => throw const ProviderRateLimitException(
          '45 req/min exceeded',
          providerId: 'uspto',
        ),
      );
      final rospatent = _StubProvider(
        id: 'rospatent_opendata',
        onSearch: (_, __) async => const SearchResult(
          items: <Patent>[
            Patent(
              id: 'rospatent_opendata:RU2798412C1',
              source: 'rospatent_opendata',
              number: 'RU2798412C1',
              country: 'RU',
              title: 'RU Neural Patent',
              language: 'ru',
            ),
          ],
          totalCount: 3,
        ),
      );

      final service = FederatedSearchService(
        <PatentProvider>[epo, uspto, rospatent],
      );

      final result = await service.search(const SearchQuery(query: 'neural'));
      expect(result.isPartial, isTrue);
      expect(result.hasErrors, isTrue);
      expect(
        result.succeededProviders,
        containsAll(const <String>['epo_ops', 'rospatent_opendata']),
      );
      expect(result.providerErrors, hasLength(1));
      expect(result.providerErrors.single.providerId, equals('uspto'));
      expect(
        result.providerErrors.single.error,
        isA<ProviderRateLimitException>(),
      );
      expect(result.items, hasLength(2));
      expect(result.totalCount, equals(13));
    });

    test('propagates CancellationToken across providers', () async {
      final token = CancellationToken()..cancel();
      final p1 = _StubProvider(
        id: 'epo_ops',
        onSearch: (_, cancelToken) async {
          if (cancelToken?.isCancelled == true) {
            throw const ProviderCancelledException();
          }
          return const SearchResult(items: <Patent>[], totalCount: 0);
        },
      );

      final service = FederatedSearchService(<PatentProvider>[p1]);
      await expectLater(
        () => service.search(
          const SearchQuery(query: 'neural'),
          cancelToken: token,
        ),
        throwsA(isA<ProviderCancelledException>()),
      );
    });
  });
}
