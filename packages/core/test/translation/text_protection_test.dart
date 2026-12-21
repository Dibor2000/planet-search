import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  const protector = PatentTextProtector();

  group('PatentTextProtector.segmentSentences', () {
    test('handles English patent abbreviations, decimals, and claim numbers', () {
      const text =
          '1. A hydraulic actuator shown in Fig. 2 comprises a piston (10), '
          'e.g. coated with SiO2 at 3.14 mm thickness. '
          'The housing (12) seals the chamber.';
      final sents = protector.segmentSentences(text, lang: 'en');
      expect(sents, hasLength(2));
      expect(sents[0], startsWith('1. A hydraulic actuator'));
      expect(sents[0], endsWith('thickness.'));
      expect(sents[1], equals('The housing (12) seals the chamber.'));
    });

    test('handles Russian patent abbreviations and claim numbers', () {
      const text =
          '1. Способ по п. 2, показанный на фиг. 1, т.е. без нагрева. '
          'Затем корпус (10) охлаждают.';
      final sents = protector.segmentSentences(text, lang: 'ru');
      expect(sents, hasLength(2));
      expect(sents[0], startsWith('1. Способ по п. 2'));
      expect(sents[1], equals('Затем корпус (10) охлаждают.'));
    });

    test('handles CJK punctuation without spaces', () {
      const text = '第一装置。第二装置！';
      final sents = protector.segmentSentences(text, lang: 'zh');
      expect(sents, equals(<String>['第一装置。', '第二装置！']));
    });
  });

  group('PatentTextProtector.protectText & restoreText', () {
    test('round-trips claims, figures, numerals, chemicals, and math/units', () {
      const source =
          '1. The cathode according to claims 1-3 comprises LiFePO4 and SiO2 '
          'inside housing (10) and sleeve 12a as shown in fig. 2, '
          'operated at 650-750 °C where R <= 0.35 and \$S(q, d) = \\cos(\\theta)\$.';

      final protected = protector.protectText(source);
      expect(protected.placeholders.length, greaterThanOrEqualTo(8));

      final categories = protected.placeholders.map((p) => p.category).toSet();
      expect(
        categories,
        containsAll(<String>[
          'claim_number',
          'figure_ref',
          'ref_numeral',
          'chemical_formula',
          'math_expr',
        ]),
      );

      expect(protected.text, isNot(contains('LiFePO4')));
      expect(protected.text, isNot(contains('fig. 2')));
      expect(protected.text, isNot(contains('(10)')));
      expect(protected.text, isNot(contains('650-750 °C')));

      final report = protector.verifyPlaceholders(protected.text, protected);
      expect(report.isValid, isTrue);
      expect(protector.restoreText(protected.text, protected), equals(source));
    });

    test('protects Russian fig refs, context numerals, and bare numerals', () {
      const ruText = 'Клапан 10, показанный на фиг. 1, пропускает H2O и Ca(OH)2.';
      final prot = protector.protectText(ruText);
      final originals = prot.placeholders.map((p) => p.original).toList();
      expect(originals, contains('10'));
      expect(originals, contains('фиг. 1'));
      expect(originals, contains('H2O'));
      expect(originals, contains('Ca(OH)2'));
      expect(protector.restoreText(prot.text, prot), equals(ruText));

      final bare = protector.protectText('10');
      expect(bare.placeholders, hasLength(1));
      expect(bare.placeholders.first.original, equals('10'));
      expect(protector.restoreText(bare.text, bare), equals('10'));
    });

    test('does not false-positive on CamelCase identifiers or years', () {
      const camel = 'The PowerPoint module connects to GitHub via HTTPS in 2024.';
      final prot = protector.protectText(camel);
      expect(prot.placeholders, isEmpty);
      expect(prot.text, equals(camel));
    });

    test('restores whitespace/casing-drifted placeholders and detects missing ones',
        () {
      const source = 'Housing (10) uses NaCl in fig. 2.';
      final prot = protector.protectText(source);
      final mutated = prot.text.replaceFirst('[[PT0001]]', '[ [ pt0001 ] ]');

      final reportOk = protector.verifyPlaceholders(mutated, prot);
      expect(reportOk.isValid, isTrue);

      final restored = protector.restoreText(mutated, prot);
      expect(restored, contains('NaCl'));
      expect(restored, contains('(10)'));
      expect(restored, contains('fig. 2'));

      final dropped = prot.text.replaceFirst('[[PT0001]]', '');
      final reportBad = protector.verifyPlaceholders(dropped, prot);
      expect(reportBad.isValid, isFalse);
      expect(reportBad.missing, equals(<String>['[[PT0001]]']));
    });
  });

  group('PatentTextProtector.enforceGlossary', () {
    test('enforces preferred RU patent terms while preserving case and placeholders',
        () {
      const rules = <GlossaryRule>[
        GlossaryRule(
          source: 'embodiment',
          target: 'вариант осуществления',
          aliases: <String>['воплощение', 'реализация'],
        ),
        GlossaryRule(
          source: 'claim',
          target: 'пункт формулы',
          aliases: <String>['претензия', 'требование'],
        ),
      ];

      const src = 'In one embodiment, the device of claim 1 includes housing 10.';
      const rawMt =
          'Воплощение [[PT0001]] и претензия [[PT0002]] описывают устройство.';
      final enforced = protector.enforceGlossary(src, rawMt, rules);

      expect(enforced.text, contains('Вариант осуществления'));
      expect(enforced.text, contains('пункт формулы'));
      expect(enforced.text, contains('[[PT0001]]'));
      expect(enforced.text, contains('[[PT0002]]'));
      expect(
        enforced.auditEvents.map((e) => e.status),
        everyElement(equals('enforced')),
      );
    });

    test('parses glossary JSON in both simple list and dict schemas', () {
      const listJson =
          '[{"source":"prior art","target":"уровень техники","aliases":["прошлый опыт"]}]';
      final listRules = protector.parseGlossaryJson(listJson);
      expect(listRules, hasLength(1));
      expect(listRules.first.target, equals('уровень техники'));
      expect(listRules.first.aliases, equals(<String>['прошлый опыт']));

      const dictJson = '''
      {
        "entries": [
          {
            "en": "comprising",
            "ru": "содержащий",
            "ru_synonyms": ["включающий в себя"],
            "domain": "legal"
          }
        ]
      }
      ''';
      final dictRules =
          protector.parseGlossaryJson(dictJson, sourceLang: 'en', targetLang: 'ru');
      expect(dictRules, hasLength(1));
      expect(dictRules.first.source, equals('comprising'));
      expect(dictRules.first.aliases, equals(<String>['включающий в себя']));
    });

    test('derives rules from PatentDictionary', () {
      final dict = PatentDictionary(
        glossaryEntries: const <GlossaryEntry>[
          GlossaryEntry(
            id: 'g1',
            en: 'apparatus',
            ru: 'устройство',
            domain: 'structural',
            pos: 'noun',
            enVariants: <String>['device'],
            ruVariants: <String>['аппарат'],
          ),
        ],
      );
      final rules = protector.rulesFromDictionary(
        dict,
        sourceLang: 'en',
        targetLang: 'ru',
      );
      expect(rules, hasLength(1));
      expect(rules.first.source, equals('apparatus'));
      expect(rules.first.target, equals('устройство'));
      expect(rules.first.aliases, equals(<String>['аппарат']));
    });
  });
}
