import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('Patent model', () {
    test('round-trips through JSON with all fields intact', () {
      final filingDate = DateTime.utc(2021, 5, 14);
      final pubDate = DateTime.utc(2022, 11, 20);
      final priorityDate = DateTime.utc(2020, 6, 1);
      final updatedAt = DateTime.utc(2026, 12, 16, 12, 0, 0);

      final patent = Patent(
        id: '11111111-1111-4111-8111-111111111111',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        kind: 'A1',
        title: 'Neural Patent Retrieval System',
        abstract: 'A local-first retrieval engine for patent corpora.',
        claims: '1. A method comprising indexing patent claims...',
        description: 'Detailed description of the neural pipeline.',
        language: 'en',
        status: PatentStatus.active,
        statusRaw: 'IN FORCE',
        filingDate: filingDate,
        pubDate: pubDate,
        priorityDate: priorityDate,
        applicants: const <String>['Patent Search Labs'],
        inventors: const <String>['Alice Researcher', 'Bob Engineer'],
        ipc: const <String>['G06N 3/08', 'G06F 16/33'],
        cpc: const <String>['G06N 20/00'],
        images: const <PatentImage>[
          PatentImage(
            url: 'https://example.org/fig1.png',
            localPath: '/cache/fig1.png',
            pageNumber: 1,
            description: 'System block diagram',
            mimeType: 'image/png',
          ),
        ],
        pdfUrl: 'https://example.org/EP3910531A1.pdf',
        sourceUrl: 'https://worldwide.espacenet.com/patent/EP3910531A1',
        familyId: 'DOCDB-78901234',
        citations: const <PatentCitation>[
          PatentCitation(
            number: 'US11625641B2',
            title: 'Prior retrieval system',
            category: 'X',
          ),
          PatentCitation(
            title: 'BM25 Overview',
            category: 'A',
            isNpl: true,
            rawText: 'Robertson et al., 2009',
          ),
        ],
        score: 0.92,
        scoreExplanation: const ScoreExplanation(
          totalScore: 0.92,
          fieldMatches: <String, double>{'title': 0.5, 'claims': 0.3},
          classificationBonus: 0.12,
          synonymMatches: <String>['neural', 'retrieval'],
          semanticContribution: 0.25,
          summary: 'Strong title and IPC match',
        ),
        syncMetadata: SyncMetadata(
          id: '22222222-2222-4222-8222-222222222222',
          updatedAt: updatedAt,
          deviceId: 'workstation-1',
        ),
      );

      final json = patent.toJson();
      final decoded = Patent.fromJson(json);

      expect(decoded, equals(patent));
      expect(decoded.hashCode, equals(patent.hashCode));
      expect(decoded.status, equals(PatentStatus.active));
      expect(decoded.citations.length, equals(2));
      expect(decoded.scoreExplanation?.fieldMatches['title'], equals(0.5));
      expect(decoded.syncMetadata?.deviceId, equals('workstation-1'));
    });

    test('copyWith creates modified copy without mutating original', () {
      const original = Patent(
        id: 'id-1',
        source: 'uspto_odp',
        number: 'US11625641B2',
        country: 'US',
        title: 'Original Title',
        language: 'en',
        status: PatentStatus.pending,
      );

      final updated = original.copyWith(
        status: PatentStatus.active,
        score: 0.85,
      );

      expect(original.status, equals(PatentStatus.pending));
      expect(original.score, isNull);
      expect(updated.status, equals(PatentStatus.active));
      expect(updated.score, equals(0.85));
      expect(updated.number, equals('US11625641B2'));
    });

    test('PatentStatus.fromString handles known and unknown values', () {
      expect(PatentStatus.fromString('ACTIVE'), equals(PatentStatus.active));
      expect(PatentStatus.fromString('expired'), equals(PatentStatus.expired));
      expect(PatentStatus.fromString('pending'), equals(PatentStatus.pending));
      expect(PatentStatus.fromString('revoked'), equals(PatentStatus.revoked));
      expect(PatentStatus.fromString('lapsed'), equals(PatentStatus.unknown));
      expect(PatentStatus.fromString(null), equals(PatentStatus.unknown));
    });
  });

  group('AppLogger', () {
    test('formats log records with UTC timestamp and level', () {
      final captured = <String>[];
      AppLogger.init(level: Level.ALL, sink: captured.add);
      final logger = AppLogger('TestLogger');

      logger.info('Database opened');

      expect(captured, hasLength(1));
      expect(captured.single, contains('[INFO] [TestLogger] Database opened'));
    });
  });
}
