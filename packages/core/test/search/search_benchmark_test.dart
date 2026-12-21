import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

File _resolveCorpusFile() {
  for (final path in const <String>[
    'test/fixtures/benchmark_corpus.json',
    'packages/core/test/fixtures/benchmark_corpus.json',
  ]) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  throw StateError('benchmark_corpus.json not found');
}

class _CorpusProvider implements PatentProvider {
  _CorpusProvider(this._patents);

  final List<Patent> _patents;

  @override
  String get id => 'benchmark_corpus';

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
    return SearchResult(
      items: _patents,
      totalCount: _patents.length,
      page: 1,
      pageSize: _patents.length,
    );
  }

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

class _QueryMetrics {
  const _QueryMetrics({
    required this.id,
    required this.language,
    required this.query,
    required this.precisionAt3,
    required this.precisionAt5,
    required this.recallAt3,
    required this.recallAt5,
    required this.reciprocalRank,
    required this.topIds,
  });

  final String id;
  final String language;
  final String query;
  final double precisionAt3;
  final double precisionAt5;
  final double recallAt3;
  final double recallAt5;
  final double reciprocalRank;
  final List<String> topIds;
}

void main() {
  late PatentDictionary dictionary;
  late QueryPreparationService service;
  late List<Patent> corpus;
  late List<Map<String, dynamic>> queries;

  setUpAll(() async {
    dictionary = await PatentDictionary.fromDirectory(_resolveDictionariesDir());
    service = QueryPreparationService(dictionary: dictionary);

    final raw = jsonDecode(await _resolveCorpusFile().readAsString())
        as Map<String, dynamic>;
    corpus = (raw['patents'] as List<dynamic>)
        .map((e) => Patent.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    queries = (raw['queries'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
  });

  test('offline IR benchmark meets Precision@3 >= 0.50 and Recall@5 >= 0.70', () async {
    expect(corpus.length, greaterThanOrEqualTo(30));
    expect(queries.length, greaterThanOrEqualTo(10));

    final provider = _CorpusProvider(corpus);
    final metricsList = <_QueryMetrics>[];

    for (final q in queries) {
      final qId = q['id'] as String;
      final lang = q['language'] as String;
      final qText = q['query'] as String;
      final relevant = (q['relevantIds'] as List<dynamic>)
          .cast<String>()
          .toSet();

      final events = await service
          .executeSearch(
            query: qText,
            providers: <PatentProvider>[provider],
            enableExpandedFallback: false,
          )
          .toList();

      final result = events.last.result!;
      final rankedIds = result.items.map((p) => p.id).toList(growable: false);

      final top3 = rankedIds.take(3).toList(growable: false);
      final top5 = rankedIds.take(5).toList(growable: false);

      final hitsAt3 = top3.where(relevant.contains).length;
      final hitsAt5 = top5.where(relevant.contains).length;

      final p3 = hitsAt3 / math.min(3, rankedIds.length);
      final p5 = hitsAt5 / math.min(5, rankedIds.length);
      final r3 = hitsAt3 / relevant.length;
      final r5 = hitsAt5 / relevant.length;

      var rr = 0.0;
      for (var i = 0; i < rankedIds.length; i++) {
        if (relevant.contains(rankedIds[i])) {
          rr = 1.0 / (i + 1);
          break;
        }
      }

      metricsList.add(
        _QueryMetrics(
          id: qId,
          language: lang,
          query: qText,
          precisionAt3: p3,
          precisionAt5: p5,
          recallAt3: r3,
          recallAt5: r5,
          reciprocalRank: rr,
          topIds: top5,
        ),
      );
    }

    final meanP3 =
        metricsList.map((m) => m.precisionAt3).reduce((a, b) => a + b) /
            metricsList.length;
    final meanP5 =
        metricsList.map((m) => m.precisionAt5).reduce((a, b) => a + b) /
            metricsList.length;
    final meanR3 =
        metricsList.map((m) => m.recallAt3).reduce((a, b) => a + b) /
            metricsList.length;
    final meanR5 =
        metricsList.map((m) => m.recallAt5).reduce((a, b) => a + b) /
            metricsList.length;
    final mrr =
        metricsList.map((m) => m.reciprocalRank).reduce((a, b) => a + b) /
            metricsList.length;

    final report = StringBuffer()
      ..writeln('')
      ..writeln('=== Search Benchmark Report (${corpus.length} patents, ${queries.length} RU/EN queries) ===')
      ..writeln('ID   | Lang | P@3   | P@5   | R@3   | R@5   | MRR   | Query')
      ..writeln('-----+------+-------+-------+-------+-------+-------+----------------------------------------------');

    for (final m in metricsList) {
      report.writeln(
        '${m.id.padRight(4)} | ${m.language.padRight(4)} | '
        '${m.precisionAt3.toStringAsFixed(3)} | '
        '${m.precisionAt5.toStringAsFixed(3)} | '
        '${m.recallAt3.toStringAsFixed(3)} | '
        '${m.recallAt5.toStringAsFixed(3)} | '
        '${m.reciprocalRank.toStringAsFixed(3)} | ${m.query}',
      );
    }

    report
      ..writeln('-----+------+-------+-------+-------+-------+-------+----------------------------------------------')
      ..writeln(
        'MEAN | ALL  | '
        '${meanP3.toStringAsFixed(3)} | '
        '${meanP5.toStringAsFixed(3)} | '
        '${meanR3.toStringAsFixed(3)} | '
        '${meanR5.toStringAsFixed(3)} | '
        '${mrr.toStringAsFixed(3)} | Macro-averaged across ${metricsList.length} queries',
      )
      ..writeln('===================================================================================');

    stdout.writeln(report.toString());

    expect(
      meanR5,
      greaterThanOrEqualTo(0.70),
      reason: 'Recall@5 ($meanR5) must be >= 0.70',
    );
    expect(
      meanP3,
      greaterThanOrEqualTo(0.50),
      reason: 'Precision@3 ($meanP3) must be >= 0.50',
    );
    expect(mrr, greaterThanOrEqualTo(0.65));
  });
}
