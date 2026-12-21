import 'dart:io';

import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

Directory _resolveDictionariesDir() {
  final candidates = <String>[
    '../../data/dictionaries',
    'data/dictionaries',
    '../data/dictionaries',
  ];
  for (final path in candidates) {
    final dir = Directory(path);
    if (dir.existsSync()) {
      return dir;
    }
  }
  throw StateError(
    'Could not locate data/dictionaries from ${Directory.current.path}',
  );
}

void main() {
  late PatentDictionary dictionary;

  setUpAll(() async {
    dictionary = await PatentDictionary.fromDirectory(_resolveDictionariesDir());
  });

  group('LanguageDetector', () {
    const detector = LanguageDetector();

    test('detects Russian, English, mixed, and unknown queries', () {
      expect(detector.detect('твердый электролит для аккумулятора'), 'ru');
      expect(detector.detect('solid state lithium battery electrode'), 'en');
      expect(detector.detect('нейронная сеть transformer model'), 'mixed');
      expect(detector.detect('123456-7890'), 'unknown');
      expect(detector.detectPrimary('123456', fallback: 'ru'), 'ru');
      expect(detector.detectPrimary('датчик давления'), 'ru');
      expect(detector.detectPrimary('pressure sensor'), 'en');
    });
  });

  group('TextNormalizer', () {
    const normalizer = TextNormalizer();

    test('folds yo->e, strips punctuation, removes stop words, extracts patent number & IPC', () {
      final norm = normalizer.normalize(
        'Способ получения полимера и плёнки по EP 3.910.531 A1 (H01M 10/052)',
      );
      expect(norm.extractedPatentNumber, 'EP3910531A1');
      expect(norm.extractedIpcCodes, contains('H01M10/052'));
      expect(norm.cleaned, contains('пленки'));
      expect(norm.tokens, isNot(contains('и')));
      expect(norm.tokens, isNot(contains('по')));
      expect(norm.tokens, containsAll(<String>['способ', 'получения', 'полимера', 'пленки']));
    });

    test('extracts US, RU, and WO publication numbers across formatting variants', () {
      expect(
        TextNormalizer.extractPatentNumber('US 11,625,641 B2'),
        'US11625641B2',
      );
      expect(
        TextNormalizer.extractPatentNumber('RU 2 789 456 C1'),
        'RU2789456C1',
      );
      expect(
        TextNormalizer.extractPatentNumber('WO/2023/101234A1'),
        'WO2023101234A1',
      );
      expect(
        normalizer.normalize('"solid state electrolyte"').isExactPhrase,
        isTrue,
      );
    });
  });

  group('RuEnLemmatizer', () {
    const lemmatizer = RuEnLemmatizer();

    test('conflates Russian and English inflections', () {
      expect(
        lemmatizer.lemmatizeToken('аккумуляторов', languageHint: 'ru'),
        lemmatizer.lemmatizeToken('аккумулятор', languageHint: 'ru'),
      );
      expect(
        lemmatizer.lemmatizeToken('нейронной', languageHint: 'ru'),
        lemmatizer.lemmatizeToken('нейронные', languageHint: 'ru'),
      );
      expect(
        lemmatizer.lemmatizeToken('электролитов', languageHint: 'ru'),
        lemmatizer.lemmatizeToken('электролиты', languageHint: 'ru'),
      );
      expect(
        lemmatizer.lemmatizeToken('катализаторов', languageHint: 'ru'),
        lemmatizer.lemmatizeToken('катализатор', languageHint: 'ru'),
      );
      expect(
        lemmatizer.lemmatizeToken('batteries', languageHint: 'en'),
        lemmatizer.lemmatizeToken('battery', languageHint: 'en'),
      );
      expect(
        lemmatizer.lemmatizeToken('electrodes', languageHint: 'en'),
        lemmatizer.lemmatizeToken('electrode', languageHint: 'en'),
      );
      expect(
        lemmatizer.lemmatizeToken('filtering', languageHint: 'en'),
        lemmatizer.lemmatizeToken('filtered', languageHint: 'en'),
      );
    });
  });

  group('PatentDictionary', () {
    test('loads real JSON dictionaries from data/dictionaries/', () {
      expect(dictionary.glossaryEntries.length, greaterThanOrEqualTo(150));
      expect(dictionary.synonymGroupsEn.length, greaterThanOrEqualTo(40));
      expect(dictionary.synonymGroupsRu.length, greaterThanOrEqualTo(40));
      expect(dictionary.ipcCpcEntries.length, greaterThanOrEqualTo(100));

      final batteryEn = dictionary.lookupEn('battery');
      expect(batteryEn, isNotEmpty);
      expect(batteryEn.first.ru, 'аккумуляторная батарея');

      final neuralRu = dictionary.lookupRu('нейронные сети');
      expect(neuralRu, isNotEmpty);
      expect(neuralRu.first.en, 'neural network');

      final syns = dictionary.getSynonyms('apparatus', language: 'en');
      expect(syns, containsAll(<String>['device', 'unit']));

      final ipc = dictionary.findIpcByCode('H01M');
      expect(ipc, isNotNull);
      expect(ipc!.section, 'H');
    });

    test('supports fromJsonStrings loader', () {
      final mini = PatentDictionary.fromJsonStrings(
        glossaryJson:
            '{"entries":[{"id":"g1","en":"catalyst","ru":"катализатор","domain":"chemistry","pos":"noun","enVariants":[],"ruVariants":[],"ipcHints":["B01J"]}]}',
      );
      expect(mini.lookupEn('catalyst').single.ru, 'катализатор');
      expect(mini.lookupRu('катализатор').single.en, 'catalyst');
    });
  });

  group('GlossaryTranslator', () {
    late GlossaryTranslator translator;

    setUp(() {
      translator = GlossaryTranslator(dictionary: dictionary);
    });

    test('translates RU<->EN terms and phrases while preserving patent refs', () async {
      final packs = await translator.getInstalledPacks();
      expect(packs.length, 2);

      final ruToEn = await translator.translate(
        const TranslationRequest(
          text: 'нейронная сеть для датчик давления EP3910531A1',
          sourceLang: 'ru',
          targetLang: 'en',
        ),
      );
      expect(ruToEn.translatedText.toLowerCase(), contains('neural network'));
      expect(ruToEn.translatedText.toLowerCase(), contains('sensor'));
      expect(ruToEn.translatedText, contains('EP3910531A1'));
      expect(ruToEn.preservedRefsCount, 1);
      expect(ruToEn.glossaryTermsApplied, isNotEmpty);

      final enToRu = await translator.translate(
        const TranslationRequest(
          text: 'solid electrolyte and electrode in H01M',
          sourceLang: 'en',
          targetLang: 'ru',
        ),
      );
      expect(enToRu.translatedText.toLowerCase(), contains('электролит'));
      expect(enToRu.translatedText.toLowerCase(), contains('электрод'));
      expect(enToRu.translatedText, contains('H01M'));
      expect(enToRu.preservedRefsCount, 1);
    });

    test('translates patent fields into target language', () async {
      const patent = Patent(
        id: 'p1',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        title: 'Neural network sensor with electrode',
        abstract: 'A catalyst membrane for filtration.',
        language: 'en',
      );

      final translated = await translator.translatePatentFields(
        patent,
        targetLang: 'ru',
      );
      expect(translated.language, 'ru');
      expect(translated.title.toLowerCase(), contains('нейронная сеть'));
      expect(translated.title.toLowerCase(), contains('датчик'));
      expect(translated.abstract!.toLowerCase(), contains('катализатор'));
      expect(translated.abstract!.toLowerCase(), contains('мембрана'));
    });
  });

  group('IpcCpcClassifier', () {
    late IpcCpcClassifier classifier;

    setUp(() {
      classifier = IpcCpcClassifier(dictionary: dictionary);
    });

    test('predicts relevant IPC subclasses for EN and RU queries', () {
      final batteryPreds = classifier.classify(
        'lithium battery cathode solid electrolyte',
        topK: 5,
      );
      expect(batteryPreds, isNotEmpty);
      expect(batteryPreds.map((p) => p.code), contains('H01M'));
      expect(batteryPreds.first.score, inInclusiveRange(0.0, 1.0));

      final aiPreds = classifier.classify(
        'нейронная сеть машинное обучение',
        translatedQuery: 'neural network machine learning',
        topK: 5,
      );
      expect(aiPreds, isNotEmpty);
      expect(aiPreds.map((p) => p.code), contains('G06N'));

      final explicitPreds = classifier.classify('H01M10/052 separator');
      expect(explicitPreds.first.code, startsWith('H01M'));
    });
  });

  group('ProviderQueryBuilder', () {
    test('builds exact and expanded plans tailored per provider', () {
      const builder = ProviderQueryBuilder();
      const prepared = PreparedQuery(
        originalQuery: 'литий ионный аккумулятор',
        detectedLanguage: 'ru',
        normalized: NormalizedText(
          original: 'литий ионный аккумулятор',
          cleaned: 'литий ионный аккумулятор',
          tokens: <String>['литий', 'ионный', 'аккумулятор'],
        ),
        lemmatizedTokens: <String>['лит', 'ион', 'аккумулятор'],
        englishQuery: 'lithium ion battery',
        russianQuery: 'литий ионный аккумулятор',
        expandedSynonyms: <String>['secondary cell', 'energy storage cell'],
        predictedIpcs: <IpcPrediction>[
          IpcPrediction(
            code: 'H01M',
            titleEn: 'Batteries',
            titleRu: 'Батареи',
            score: 1.0,
          ),
        ],
      );

      final exactPlans = builder.buildPlans(
        prepared: prepared,
        providerIds: const <String>[
          'epo_ops',
          'uspto',
          'rospatent_opendata',
          'openalex',
          'rospatent_api',
        ],
        tier: SearchTier.exact,
      );
      expect(exactPlans.length, 5);
      expect(exactPlans[0].searchQuery.query, contains('ta="lithium"'));
      expect(exactPlans[1].searchQuery.query, 'lithium ion battery');
      expect(exactPlans[2].searchQuery.query, 'литий ионный аккумулятор');
      expect(exactPlans[3].searchQuery.query, contains('литий'));
      expect(exactPlans[3].searchQuery.query, contains('lithium'));
      expect(exactPlans[3].searchQuery.query, isNot(contains('ta=')));
      expect(exactPlans[4].searchQuery.query, contains('литий'));
      expect(exactPlans[4].searchQuery.query, contains('lithium'));
      expect(exactPlans[4].searchQuery.query, isNot(contains('ta=')));
      expect(exactPlans[4].searchQuery.query, isNot(contains('AND')));
      expect(exactPlans[4].searchQuery.query, isNot(contains('"')));

      final expandedPlans = builder.buildPlans(
        prepared: prepared,
        providerIds: const <String>[
          'epo_ops',
          'uspto',
          'rospatent_opendata',
          'openalex',
          'rospatent_api',
        ],
        tier: SearchTier.expanded,
      );
      expect(expandedPlans[0].searchQuery.query, contains('secondary cell'));
      expect(expandedPlans[1].searchQuery.query, contains('secondary cell'));
      expect(expandedPlans[2].searchQuery.query, contains('lithium'));
      expect(expandedPlans[3].searchQuery.query, contains('secondary cell'));
      expect(expandedPlans[3].searchQuery.query, isNot(contains('ta=')));
      expect(expandedPlans[4].searchQuery.query, contains('secondary cell'));
      expect(expandedPlans[4].searchQuery.query, isNot(contains('ta=')));
    });

    test('preserves exact quoted phrase/title per provider in SearchTier.exact', () {
      const builder = ProviderQueryBuilder();
      const exactTitle = 'Solid state sulfide electrolyte for lithium battery';
      const prepared = PreparedQuery(
        originalQuery: '"$exactTitle"',
        detectedLanguage: 'en',
        normalized: NormalizedText(
          original: '"$exactTitle"',
          cleaned: 'solid state sulfide electrolyte for lithium battery',
          tokens: <String>[
            'solid',
            'state',
            'sulfide',
            'electrolyte',
            'lithium',
            'battery',
          ],
          isExactPhrase: true,
        ),
        lemmatizedTokens: <String>[
          'solid',
          'state',
          'sulfid',
          'electrolyt',
          'lithium',
          'batteri',
        ],
        englishQuery: exactTitle,
        russianQuery: 'твердый сульфидный электролит для литиевой батареи',
        exactPhrase: exactTitle,
      );

      final plans = builder.buildPlans(
        prepared: prepared,
        providerIds: const <String>[
          'epo_ops',
          'rospatent_api',
          'uspto',
          'openalex',
        ],
        tier: SearchTier.exact,
      );

      expect(
        plans[0].searchQuery.query,
        'ti="$exactTitle" OR ta="$exactTitle"',
      );
      expect(plans[1].searchQuery.query, '"$exactTitle"');
      expect(plans[2].searchQuery.query, '"$exactTitle"');
      expect(
        UsptoPatentProvider.buildPatentsViewPayload(plans[2].searchQuery)['q']
            .toString(),
        contains('_text_phrase'),
      );
      expect(plans[3].searchQuery.query, '"$exactTitle"');
    });
  });

  group('FamilyDeduplicator', () {
    test('merges duplicates by familyId and normalized number keeping richest fields', () {
      const deduplicator = FamilyDeduplicator();
      const sparse = Patent(
        id: 'uspto-1',
        source: 'uspto',
        number: 'EP 3910531 A1',
        country: 'EP',
        title: 'Solid electrolyte battery',
        language: 'en',
        familyId: 'FAM-100',
        ipc: <String>['H01M 10/052'],
      );
      const rich = Patent(
        id: 'epo-1',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        title: 'Solid electrolyte battery',
        abstract: 'A high-conductivity solid sulfide electrolyte for lithium batteries.',
        claims: '1. A battery comprising a sulfide solid electrolyte and lithium anode.',
        language: 'en',
        status: PatentStatus.active,
        familyId: 'FAM-100',
        cpc: <String>['H01M10/0562'],
        pdfUrl: 'https://example.com/ep3910531.pdf',
      );
      const familySibling = Patent(
        id: 'ru-1',
        source: 'rospatent_opendata',
        number: 'RU2789111C1',
        country: 'RU',
        title: 'Твердотельный аккумулятор',
        language: 'ru',
        familyId: 'FAM-100',
        applicants: <String>['Energy Lab LLC'],
      );
      const distinct = Patent(
        id: 'us-2',
        source: 'uspto',
        number: 'US11625641B2',
        country: 'US',
        title: 'Optical lidar collimator',
        language: 'en',
        familyId: 'FAM-200',
      );

      final merged = deduplicator.deduplicate(
        const <Patent>[sparse, rich, familySibling, distinct],
      );
      expect(merged.length, 2);

      final fam100 = merged.first;
      expect(fam100.abstract, contains('sulfide electrolyte'));
      expect(fam100.claims, contains('lithium anode'));
      expect(fam100.status, PatentStatus.active);
      expect(fam100.pdfUrl, 'https://example.com/ep3910531.pdf');
      expect(fam100.ipc, contains('H01M 10/052'));
      expect(fam100.cpc, contains('H01M10/0562'));
      expect(fam100.applicants, contains('Energy Lab LLC'));
    });
  });

  group('PatentRanker', () {
    test('ranks title+IPC matches above partial abstract matches with calibrated 0..100 score', () {
      const ranker = PatentRanker();
      const prepared = PreparedQuery(
        originalQuery: 'solid electrolyte battery',
        detectedLanguage: 'en',
        normalized: NormalizedText(
          original: 'solid electrolyte battery',
          cleaned: 'solid electrolyte battery',
          tokens: <String>['solid', 'electrolyte', 'battery'],
        ),
        lemmatizedTokens: <String>['solid', 'electrolyt', 'batteri'],
        englishQuery: 'solid electrolyte battery',
        russianQuery: 'твердый электролит аккумулятор',
        concepts: <QueryConcept>[
          QueryConcept(
            sourceTerm: 'solid',
            directStems: <String>['solid', 'тверд'],
          ),
          QueryConcept(
            sourceTerm: 'electrolyte',
            directStems: <String>['electrolyt', 'электролит'],
          ),
          QueryConcept(
            sourceTerm: 'battery',
            directStems: <String>['batteri', 'аккумулятор'],
            synonymStems: <String>['cell'],
          ),
        ],
        predictedIpcs: <IpcPrediction>[
          IpcPrediction(
            code: 'H01M',
            titleEn: 'Batteries',
            titleRu: 'Батареи',
            score: 1.0,
          ),
        ],
      );

      const topHit = Patent(
        id: 'p-top',
        source: 'epo_ops',
        number: 'EP3910531A1',
        country: 'EP',
        title: 'Solid electrolyte for lithium battery',
        abstract: 'High ionic conductivity solid electrolyte layer in a rechargeable battery.',
        claims: '1. A battery with a solid electrolyte.',
        language: 'en',
        ipc: <String>['H01M 10/0562'],
      );
      const midHit = Patent(
        id: 'p-mid',
        source: 'uspto',
        number: 'US11000001B2',
        country: 'US',
        title: 'Electrode coating method',
        abstract: 'Method for manufacturing a battery cell.',
        language: 'en',
        ipc: <String>['H01M 4/04'],
      );
      const miss = Patent(
        id: 'p-miss',
        source: 'uspto',
        number: 'US11000002B2',
        country: 'US',
        title: 'Optical laser interferometer',
        abstract: 'Precision optical phase measurement.',
        language: 'en',
        ipc: <String>['G01B 9/02'],
      );

      final ranked = ranker.rank(const <Patent>[miss, midHit, topHit], prepared);
      expect(ranked.map((p) => p.id).toList(), <String>['p-top', 'p-mid', 'p-miss']);
      for (final p in ranked) {
        expect(p.score, inInclusiveRange(0.0, 100.0));
        expect(p.scoreExplanation, isNotNull);
        expect(p.scoreExplanation!.totalScore, p.score);
      }
      expect(ranked.first.score!, greaterThan(ranked[1].score!));
      expect(ranked[1].score!, greaterThan(ranked.last.score!));
      expect(ranked.last.score, 0.0);
    });

    test('boosts exact full-title match to 98-100%, title substring +35, and abstract phrase +18', () {
      const ranker = PatentRanker();
      const queryTitle = 'Solid state sulfide electrolyte';
      const prepared = PreparedQuery(
        originalQuery: queryTitle,
        detectedLanguage: 'en',
        normalized: NormalizedText(
          original: queryTitle,
          cleaned: 'solid state sulfide electrolyte',
          tokens: <String>['solid', 'state', 'sulfide', 'electrolyte'],
        ),
        lemmatizedTokens: <String>['solid', 'state', 'sulfid', 'electrolyt'],
        englishQuery: queryTitle,
        russianQuery: 'твердый сульфидный электролит',
        exactPhrase: queryTitle,
      );

      const exactFullTitle = Patent(
        id: 'p-full',
        source: 'uspto',
        number: 'US11000010B2',
        country: 'US',
        title: 'Solid state sulfide electrolyte',
        abstract: 'Glass-ceramic ionic conductor.',
        language: 'en',
      );
      const titleSubstring = Patent(
        id: 'p-title-sub',
        source: 'uspto',
        number: 'US11000011B2',
        country: 'US',
        title: 'Method of preparing a solid state sulfide electrolyte separator',
        abstract: 'Preparation method.',
        language: 'en',
      );
      const abstractPhrase = Patent(
        id: 'p-abs-phrase',
        source: 'uspto',
        number: 'US11000012B2',
        country: 'US',
        title: 'Lithium anode separator',
        abstract: 'Incorporates a solid state sulfide electrolyte layer.',
        language: 'en',
      );

      final ranked = ranker.rank(
        const <Patent>[abstractPhrase, titleSubstring, exactFullTitle],
        prepared,
      );

      expect(ranked.map((p) => p.id).toList(), <String>[
        'p-full',
        'p-title-sub',
        'p-abs-phrase',
      ]);
      expect(ranked[0].score, inInclusiveRange(98.0, 100.0));
      expect(ranked[0].scoreExplanation!.fieldMatches['exactTitle'], greaterThanOrEqualTo(98.0));
      expect(ranked[1].scoreExplanation!.fieldMatches['exactTitleSubstring'], 35.0);
      expect(ranked[2].scoreExplanation!.fieldMatches['exactAbstractPhrase'], 18.0);
      expect(ranked[1].score!, greaterThan(ranked[2].score!));
    });

    test('buildNativeLanguagePlans routes google_patents as single plan and rospatent/crossref/arxiv/zenodo natively', () {
      const builder = ProviderQueryBuilder();
      const prepared = PreparedQuery(
        originalQuery: 'батарея',
        detectedLanguage: 'ru',
        normalized: NormalizedText(
          original: 'батарея',
          cleaned: 'батарея',
          tokens: <String>['батарея'],
        ),
        lemmatizedTokens: <String>['батарея'],
        englishQuery: 'battery',
        russianQuery: 'батарея',
        translatedQueriesByLang: <String, String>{
          'ru': 'батарея',
          'en': 'battery',
          'de': 'Batterie',
          'zh': '电池',
        },
      );

      final plans = builder.buildNativeLanguagePlans(
        prepared: prepared,
        providerIds: const <String>[
          'google_patents',
          'rospatent_api',
          'crossref',
          'arxiv',
          'zenodo',
        ],
        tier: SearchTier.exact,
      );

      final gpPlans =
          plans.where((p) => p.providerId == 'google_patents').toList();
      expect(
        gpPlans.map((p) => p.language),
        containsAll(<String>['en', 'de', 'zh', 'ru']),
      );
      expect(gpPlans.map((p) => p.searchQuery.query), contains('battery'));

      final rosPlans =
          plans.where((p) => p.providerId == 'rospatent_api').toList();
      expect(rosPlans.map((p) => p.language), containsAll(<String>['ru', 'en', 'de', 'zh']));

      for (final id in const <String>['crossref', 'zenodo']) {
        final providerPlans = plans.where((p) => p.providerId == id).toList();
        expect(
          providerPlans.map((p) => p.language),
          containsAll(<String>['en', 'de', 'zh', 'original']),
        );
      }

      final arxivPlans = plans.where((p) => p.providerId == 'arxiv').toList();
      expect(arxivPlans, hasLength(2));
      expect(arxivPlans.map((p) => p.language), containsAll(<String>['en', 'original']));

      final internationalPlans = builder.buildNativeLanguagePlans(
        prepared: const PreparedQuery(
          originalQuery: 'батарея',
          detectedLanguage: 'ru',
          normalized: NormalizedText(
            original: 'батарея',
            cleaned: 'батарея',
            tokens: <String>['батарея'],
          ),
          lemmatizedTokens: <String>['батарея'],
          englishQuery: 'battery',
          russianQuery: 'батарея',
          translatedQueriesByLang: <String, String>{
            'en': 'battery',
            'fr': 'batterie',
            'de': 'Batterie',
            'ja': '電池',
          },
        ),
        providerIds: kInternationalRegistryIds,
        tier: SearchTier.exact,
      );

      final halPlans =
          internationalPlans.where((p) => p.providerId == 'hal_fr').toList();
      expect(halPlans.map((p) => p.language), equals(<String>['fr', 'en']));

      final dePlans = internationalPlans
          .where((p) => p.providerId == 'econbiz_de')
          .toList();
      expect(dePlans.map((p) => p.language), equals(<String>['de', 'en']));

      final jpPlans =
          internationalPlans.where((p) => p.providerId == 'cinii_jp').toList();
      expect(jpPlans.map((p) => p.language), equals(<String>['ja', 'en']));

      final usPlans =
          internationalPlans.where((p) => p.providerId == 'osti_us').toList();
      expect(usPlans, hasLength(1));
      expect(usPlans.single.language, equals('en'));
    });
  });
}
