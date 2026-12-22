import 'package:drift/native.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

Patent _makePatent(String id, String number, String title) => Patent(
      id: id,
      source: 'google_patents',
      number: number,
      country: 'US',
      title: title,
      abstract: 'Abstract for $title',
      claims: '1. Claim for $number',
      language: 'en',
      status: PatentStatus.active,
    );

ExecutedSearchResult _makeResult(String query, List<Patent> items) {
  const normalizer = TextNormalizer();
  final normalized = normalizer.normalize(query);
  return ExecutedSearchResult(
    preparedQuery: PreparedQuery(
      originalQuery: query,
      detectedLanguage: 'en',
      normalized: normalized,
      lemmatizedTokens: normalized.tokens,
      englishQuery: query,
      russianQuery: '',
    ),
    items: items,
    totalRawHits: items.length,
    deduplicatedCount: items.length,
    tiersExecuted: const <SearchTier>[SearchTier.exact],
    queryPlans: const <ProviderQueryPlan>[],
    elapsed: const Duration(milliseconds: 250),
    succeededProviders: const <String>['google_patents'],
  );
}

void main() {
  group('LocalSearchSnapshotStore', () {
    late AppDatabase db;
    late DriftPatentCacheRepository cacheRepo;
    late DriftSettingsRepository settingsRepo;
    late LocalSearchSnapshotStore store;
    late DateTime currentTime;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cacheRepo = DriftPatentCacheRepository(db);
      settingsRepo = DriftSettingsRepository(db);
      currentTime = DateTime.utc(2026, 12, 22, 10, 0, 0);
      store = LocalSearchSnapshotStore(
        cacheRepository: cacheRepo,
        settingsRepository: settingsRepo,
        maxRecentSnapshots: 3,
        clock: () => currentTime,
      );
    });

    tearDown(() async {
      await db.close();
    });

    test('saves, loads (by id and number), and removes favorite patents', () async {
      final patent = _makePatent('gp:US111B2', 'US 111 B2', 'Solid-state battery');
      await store.saveFavoritePatent(patent);

      final byId = await store.loadFavoritePatent(patentId: 'gp:US111B2');
      expect(byId, isNotNull);
      expect(byId!.title, 'Solid-state battery');
      expect(byId.claims, '1. Claim for US 111 B2');

      final byNum = await store.loadFavoritePatent(
        patentId: 'different-id',
        patentNumber: 'US111B2',
      );
      expect(byNum, isNotNull);
      expect(byNum!.id, 'gp:US111B2');

      // Clearing search snapshots must preserve favorites!
      await store.saveSearchSnapshot(
        query: 'battery',
        mode: 'standard',
        result: _makeResult('battery', <Patent>[patent]),
      );
      await store.clearSearchSnapshots();
      expect(
        await store.loadFavoritePatent(patentId: 'gp:US111B2'),
        isNotNull,
      );
      expect(await store.listRecentSnapshots(), isEmpty);

      await store.removeFavoritePatent(
        patentId: 'gp:US111B2',
        patentNumber: 'US 111 B2',
      );
      expect(
        await store.loadFavoritePatent(
          patentId: 'gp:US111B2',
          patentNumber: 'US111B2',
        ),
        isNull,
      );
    });

    test('saves, deduplicates, restores, and evicts oldest snapshots beyond maxRecentSnapshots', () async {
      for (var i = 1; i <= 4; i++) {
        currentTime = currentTime.add(const Duration(minutes: 1));
        final q = 'query $i';
        await store.saveSearchSnapshot(
          query: q,
          mode: 'standard',
          result: _makeResult(
            q,
            <Patent>[_makePatent('p$i', 'US$i', 'Patent $i')],
          ),
        );
      }

      // maxRecentSnapshots = 3 -> query 1 must be evicted.
      final summaries = await store.listRecentSnapshots();
      expect(
        summaries.map((s) => s.query).toList(),
        <String>['query 4', 'query 3', 'query 2'],
      );
      expect(
        await store.loadSearchSnapshot(query: 'query 1', mode: 'standard'),
        isNull,
      );

      // Deduplicating query 2 moves it to front without increasing count.
      currentTime = currentTime.add(const Duration(minutes: 1));
      await store.saveSearchSnapshot(
        query: 'Query 2',
        mode: 'standard',
        result: _makeResult(
          'Query 2',
          <Patent>[_makePatent('p2b', 'US22', 'Updated Patent 2')],
        ),
      );
      final updated = await store.listRecentSnapshots();
      expect(updated, hasLength(3));
      expect(updated.first.query, 'Query 2');

      final restored = await store.loadSearchSnapshot(
        query: 'query 2',
        mode: 'standard',
      );
      expect(restored, isNotNull);
      final executed = restored!.toExecutedSearchResult();
      expect(executed.items.single.title, 'Updated Patent 2');
      expect(executed.preparedQuery.originalQuery, 'Query 2');
    });
  });
}
