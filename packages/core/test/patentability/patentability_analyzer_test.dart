import 'dart:convert';

import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  group('PatentabilityAnalyzer', () {
    const analyzer = PatentabilityAnalyzer();

    const ideaDescription =
        'Wearable biometric ring for cuffless blood pressure monitoring. '
        'Includes optical photoplethysmography sensor array; '
        'on-device quantized neural network for arterial pulse wave inference; '
        'ultra-low-power Bluetooth telemetry module; '
        'and piezoelectric kinetic energy harvester embedded in the outer titanium shell.';

    test('computes LOW risk when prior art has minimal feature overlap', () {
      const unrelatedPatents = <Patent>[
        Patent(
          id: 'ep:EP1000001A1',
          source: 'epo_ops',
          number: 'EP1000001A1',
          country: 'EP',
          title: 'Automated Industrial Concrete Mixer Controller',
          abstract:
              'A hydraulic drum rotation controller for cement mixing trucks with torque sensors.',
          claims:
              '1. A concrete mixer control unit comprising a hydraulic valve and drum speed sensor.',
          language: 'en',
          score: 12.0,
        ),
      ];

      final report = analyzer.analyze(
        ideaTitle: 'Smart Biometric Ring',
        ideaDescription: ideaDescription,
        priorArt: unrelatedPatents,
      );

      expect(report.riskLevel, equals(PatentabilityRisk.low));
      expect(report.overlapScore, lessThan(30.0));
      expect(report.extractedFeatures.length, greaterThanOrEqualTo(4));
      expect(
        report.featureComparison.length,
        equals(report.extractedFeatures.length),
      );
      expect(report.coveredFeatureCount, equals(0));
      expect(
        report.novelFeatureCount,
        equals(report.featureComparison.length),
      );
      expect(report.recommendations, isNotEmpty);
      expect(
        report.disclaimer.toLowerCase(),
        contains('not constitute legal advice'),
      );
    });

    test('computes MEDIUM risk when roughly half of features overlap prior art', () {
      const partialOverlapPatents = <Patent>[
        Patent(
          id: 'us:US11000001B2',
          source: 'uspto_odp',
          number: 'US11000001B2',
          country: 'US',
          title: 'Wearable Biometric Ring with Optical Photoplethysmography Sensor',
          abstract:
              'A wearable biometric ring configured for cuffless blood pressure monitoring using an optical photoplethysmography sensor array.',
          claims:
              '1. A wearable biometric ring comprising an optical photoplethysmography sensor array for blood pressure estimation.',
          language: 'en',
          score: 68.5,
        ),
      ];

      final report = analyzer.analyze(
        ideaDescription: ideaDescription,
        priorArt: partialOverlapPatents,
      );

      expect(report.riskLevel, equals(PatentabilityRisk.medium));
      expect(report.overlapScore, greaterThanOrEqualTo(30.0));
      expect(report.overlapScore, lessThan(65.0));
      expect(report.coveredFeatureCount, greaterThanOrEqualTo(2));
      expect(report.novelFeatureCount, greaterThanOrEqualTo(1));

      final coveredRow = report.featureComparison.firstWhere(
        (r) => r.feature.toLowerCase().contains('photoplethysmography'),
      );
      expect(coveredRow.isCoveredByPriorArt, isTrue);
      expect(coveredRow.matchingPatentNumbers, contains('US11000001B2'));
      expect(coveredRow.matchConfidence, greaterThanOrEqualTo(0.6));
      expect(coveredRow.matchedFields, isNotNull);

      final novelRow = report.featureComparison.firstWhere(
        (r) => r.feature.toLowerCase().contains('piezoelectric'),
      );
      expect(novelRow.isCoveredByPriorArt, isFalse);
      expect(novelRow.matchingPatentNumbers, isEmpty);
    });

    test('computes HIGH risk when majority of features are disclosed in prior art', () {
      const overlappingPatents = <Patent>[
        Patent(
          id: 'us:US11999999B2',
          source: 'uspto_odp',
          number: 'US11999999B2',
          country: 'US',
          title: 'Wearable Biometric Ring for Cuffless Blood Pressure Monitoring',
          abstract:
              'A wearable biometric ring includes an optical photoplethysmography sensor array, an on-device quantized neural network for arterial pulse wave inference, and an ultra-low-power Bluetooth telemetry module.',
          claims:
              '1. A wearable biometric ring for cuffless blood pressure monitoring comprising a photoplethysmography sensor array, quantized neural network pulse wave inference, and Bluetooth telemetry module.',
          description:
              'In some embodiments, a piezoelectric kinetic energy harvester is embedded in an outer titanium shell.',
          language: 'en',
          score: 94.0,
        ),
      ];

      final report = analyzer.analyze(
        ideaDescription: ideaDescription,
        priorArt: overlappingPatents,
      );

      expect(report.riskLevel, equals(PatentabilityRisk.high));
      expect(report.overlapScore, greaterThanOrEqualTo(65.0));
      expect(report.coveredFeatureCount, greaterThanOrEqualTo(4));
      expect(report.recommendations.first, contains('US11999999B2'));
      expect(report.disclaimer, isNotEmpty);
    });

    test('supports Russian idea descriptions and always enforces non-empty disclaimer', () {
      const strictAnalyzer = PatentabilityAnalyzer(disclaimer: '   ');
      const ruPatents = <Patent>[
        Patent(
          id: 'rospatent:RU2798412C1',
          source: 'rospatent_opendata',
          number: 'RU2798412C1',
          country: 'RU',
          title: 'Способ обучения сверточной нейронной сети с квантизацией весов',
          abstract:
              'Изобретение относится к квантизации весов сверточных нейронных сетей для мобильных процессоров.',
          language: 'ru',
          score: 82.0,
        ),
      ];

      final report = strictAnalyzer.analyze(
        ideaDescription:
            'Способ квантизации весов сверточной нейронной сети для мобильных процессоров; '
            'динамическая калибровка порогов активации в реальном времени.',
        priorArt: ruPatents,
      );

      expect(report.extractedFeatures, hasLength(2));
      expect(report.coveredFeatureCount, greaterThanOrEqualTo(1));
      expect(
        report.disclaimer,
        equals(PatentabilityAnalyzer.defaultDisclaimer),
      );
    });
  });

  group('PatentabilityPdfExporter', () {
    test('builds valid PDF bytes starting with %PDF- even with Cyrillic content', () async {
      const analyzer = PatentabilityAnalyzer();
      const patents = <Patent>[
        Patent(
          id: 'rospatent:RU2798412C1',
          source: 'rospatent_opendata',
          number: 'RU2798412C1',
          country: 'RU',
          title: 'Способ обучения сверточной нейронной сети',
          abstract:
              'Квантизация весов сверточных нейронных сетей — компактное решение.',
          ipc: <String>['G06N 3/08'],
          language: 'ru',
          score: 85.0,
        ),
      ];

      final report = analyzer.analyze(
        ideaTitle: 'Нейросетевой классификатор «Патент-AI»',
        ideaDescription:
            'Квантизация весов сверточных нейронных сетей; локальный индекс BM25 с поддержкой лемматизации.',
        priorArt: patents,
        now: DateTime.utc(2026, 5, 1),
      );

      final bytes = await PatentabilityPdfExporter.buildPdf(report);
      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(500));

      final header = ascii.decode(bytes.sublist(0, 5));
      expect(header, equals('%PDF-'));
    });

    test('builds valid PDF bytes when prior art list is empty', () async {
      const analyzer = PatentabilityAnalyzer();
      final report = analyzer.analyze(
        ideaDescription:
            'Autonomous solar micro-drone with acoustic obstacle avoidance.',
        priorArt: const <Patent>[],
      );

      final bytes = await PatentabilityPdfExporter.buildPdf(report);
      expect(ascii.decode(bytes.sublist(0, 5)), equals('%PDF-'));
    });
  });
}
