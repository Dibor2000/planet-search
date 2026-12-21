import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('CopyrightStatusAnalyzer', () {
    final referenceNow = DateTime.utc(2026, 12, 17);

    CopyrightWork makeWork({
      required String id,
      String? license,
      DateTime? publishedDate,
    }) {
      return CopyrightWork(
        id: id,
        source: 'crossref',
        title: 'Work $id',
        license: license,
        publishedDate: publishedDate,
      );
    }

    test('returns noCopyrightFound when works list is empty', () {
      final summary = CopyrightStatusAnalyzer.analyze(
        const <CopyrightWork>[],
        now: referenceNow,
      );

      expect(
        summary.overallStatus,
        equals(CopyrightProtectionStatus.noCopyrightFound),
      );
      expect(summary.totalWorks, equals(0));
      expect(summary.protectedCount, equals(0));
      expect(summary.publicDomainCount, equals(0));
      expect(summary.openLicenseCount, equals(0));
      expect(summary.perWorkStatus, isEmpty);
    });

    test('classifies CC0, Public Domain, PDM, and age > 70 years as publicDomain',
        () {
      final works = <CopyrightWork>[
        makeWork(id: 'w1', license: 'CC0-1.0'),
        makeWork(id: 'w2', license: 'Public Domain'),
        makeWork(id: 'w3', license: 'PDM 1.0'),
        makeWork(
          id: 'w4',
          license: 'https://creativecommons.org/publicdomain/zero/1.0/',
        ),
        makeWork(
          id: 'w5',
          publishedDate: DateTime.utc(1956, 12, 16), // 70 years + 1 day
        ),
      ];

      final summary = CopyrightStatusAnalyzer.analyze(works, now: referenceNow);

      expect(
        summary.overallStatus,
        equals(CopyrightProtectionStatus.publicDomain),
      );
      expect(summary.totalWorks, equals(5));
      expect(summary.publicDomainCount, equals(5));
      expect(summary.openLicenseCount, equals(0));
      expect(summary.protectedCount, equals(0));
      for (final work in works) {
        expect(
          summary.perWorkStatus[work.id],
          equals(CopyrightProtectionStatus.publicDomain),
        );
      }
    });

    test(
        'classifies CC-BY, MIT, Apache, GPL, BSD, and Creative Commons as openLicense',
        () {
      final works = <CopyrightWork>[
        makeWork(id: 'o1', license: 'CC-BY-4.0'),
        makeWork(id: 'o2', license: 'MIT'),
        makeWork(id: 'o3', license: 'Apache-2.0'),
        makeWork(id: 'o4', license: 'GPL-3.0-only'),
        makeWork(id: 'o5', license: 'BSD-3-Clause'),
        makeWork(id: 'o6', license: 'Creative Commons Attribution 4.0'),
      ];

      final summary = CopyrightStatusAnalyzer.analyze(works, now: referenceNow);

      expect(
        summary.overallStatus,
        equals(CopyrightProtectionStatus.openLicense),
      );
      expect(summary.totalWorks, equals(6));
      expect(summary.openLicenseCount, equals(6));
      expect(summary.publicDomainCount, equals(0));
      expect(summary.protectedCount, equals(0));
      for (final work in works) {
        expect(
          summary.perWorkStatus[work.id],
          equals(CopyrightProtectionStatus.openLicense),
        );
      }
    });

    test('classifies works without open/PD indicators or <= 70 years as protected',
        () {
      final works = <CopyrightWork>[
        makeWork(
          id: 'p1',
          publishedDate: DateTime.utc(2020, 5, 1),
        ),
        makeWork(
          id: 'p2',
          license: 'All Rights Reserved',
          publishedDate: DateTime.utc(1956, 12, 17), // exactly 70 years
        ),
        makeWork(
          id: 'p3',
          license: 'Proprietary Commercial License',
        ),
      ];

      final summary = CopyrightStatusAnalyzer.analyze(works, now: referenceNow);

      expect(
        summary.overallStatus,
        equals(CopyrightProtectionStatus.protected),
      );
      expect(summary.totalWorks, equals(3));
      expect(summary.protectedCount, equals(3));
      expect(summary.publicDomainCount, equals(0));
      expect(summary.openLicenseCount, equals(0));
      for (final work in works) {
        expect(
          summary.perWorkStatus[work.id],
          equals(CopyrightProtectionStatus.protected),
        );
      }
    });

    test('returns mixed when works span multiple protection categories', () {
      final works = <CopyrightWork>[
        makeWork(id: 'm1', license: 'All Rights Reserved'),
        makeWork(id: 'm2', license: 'MIT'),
        makeWork(id: 'm3', license: 'CC0'),
        makeWork(
          id: 'm4',
          publishedDate: DateTime.utc(1940, 1, 1),
        ),
      ];

      final summary = CopyrightStatusAnalyzer.analyze(works, now: referenceNow);

      expect(summary.overallStatus, equals(CopyrightProtectionStatus.mixed));
      expect(summary.totalWorks, equals(4));
      expect(summary.protectedCount, equals(1));
      expect(summary.openLicenseCount, equals(1));
      expect(summary.publicDomainCount, equals(2));
      expect(
        summary.perWorkStatus,
        equals(const <String, CopyrightProtectionStatus>{
          'm1': CopyrightProtectionStatus.protected,
          'm2': CopyrightProtectionStatus.openLicense,
          'm3': CopyrightProtectionStatus.publicDomain,
          'm4': CopyrightProtectionStatus.publicDomain,
        }),
      );
    });
  });
}
