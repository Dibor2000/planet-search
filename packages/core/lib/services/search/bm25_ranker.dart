import 'dart:math' as math;

import '../../domain/models/patent.dart';
import 'ipc_classifier.dart';
import 'search_progress.dart';
import 'stemmer.dart';
import 'text_normalizer.dart';

/// Fielded BM25 + IPC/CPC overlap + concept coverage patent ranker.
///
/// Produces calibrated scores in `0.0..100.0` along with transparent
/// [ScoreExplanation] metadata on every returned [Patent].
class PatentRanker {
  const PatentRanker({
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer lemmatizer = const RuEnLemmatizer(),
    this.k1 = 1.5,
    this.titleWeight = 3.2,
    this.abstractWeight = 1.6,
    this.claimsWeight = 1.1,
    this.synonymWeight = 0.45,
    this.calibrationScale = 6.5,
  })  : _normalizer = normalizer,
        _lemmatizer = lemmatizer;

  final TextNormalizer _normalizer;
  final RuEnLemmatizer _lemmatizer;
  final double k1;
  final double titleWeight;
  final double abstractWeight;
  final double claimsWeight;
  final double synonymWeight;
  final double calibrationScale;

  static final RegExp _cjkPattern =
      RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]');

  /// Ranks [patents] against [prepared] query concepts, translated terms,
  /// synonyms, exact-title/phrase matches, and predicted/explicit IPC codes.
  List<Patent> rank(List<Patent> patents, PreparedQuery prepared) {
    if (patents.isEmpty) {
      return const <Patent>[];
    }

    final concepts = _effectiveConcepts(prepared);
    final docs = patents.map(_tokenizePatent).toList(growable: false);
    final n = docs.length;

    // Average field lengths across corpus.
    var sumTitle = 0;
    var sumAbstract = 0;
    var sumClaims = 0;
    for (final doc in docs) {
      sumTitle += doc.titleStems.length;
      sumAbstract += doc.abstractStems.length;
      sumClaims += doc.claimsStems.length;
    }
    final avgTitle = math.max(1.0, sumTitle / n);
    final avgAbstract = math.max(1.0, sumAbstract / n);
    final avgClaims = math.max(1.0, sumClaims / n);

    // Concept document frequencies across all documents.
    final conceptIdfs = <double>[];
    for (final concept in concepts) {
      final allStems = <String>{
        ...concept.directStems,
        ...concept.synonymStems,
      };
      var df = 0;
      for (final doc in docs) {
        if (allStems.any(doc.allStemSet.contains)) {
          df++;
        }
      }
      final idf = n <= 1
          ? 1.0
          : math.log(1.0 + (n - df + 0.5) / (df + 0.5));
      conceptIdfs.add(math.max(0.25, idf));
    }

    // Collect ordered direct stem lists (original + translated) for bigram checks.
    final orderedStemGroups = _buildOrderedStemGroups(prepared);
    final exactCandidates = _buildExactCandidates(prepared);

    final scored = <({Patent patent, double score})>[];

    for (var idx = 0; idx < docs.length; idx++) {
      final doc = docs[idx];
      final patent = doc.patent;

      // Exact publication number match always receives 100.0.
      if (prepared.extractedPatentNumber != null) {
        final docNum = TextNormalizer.normalizePatentNumber(patent.number);
        if (docNum == prepared.extractedPatentNumber ||
            docNum.startsWith(prepared.extractedPatentNumber!) ||
            prepared.extractedPatentNumber!.startsWith(docNum)) {
          const explanation = ScoreExplanation(
            totalScore: 100.0,
            fieldMatches: <String, double>{'number': 100.0},
            summary: 'Exact publication number match',
          );
          scored.add((
            patent: patent.copyWith(
              score: 100.0,
              scoreExplanation: explanation,
            ),
            score: 100.0,
          ));
          continue;
        }
      }

      var titleBm25 = 0.0;
      var abstractBm25 = 0.0;
      var claimsBm25 = 0.0;
      var matchedConcepts = 0;
      final matchedSynTerms = <String>{};

      for (var cIdx = 0; cIdx < concepts.length; cIdx++) {
        final concept = concepts[cIdx];
        final idf = conceptIdfs[cIdx];

        final titleTf = _conceptTf(
          doc.titleCounts,
          concept,
          matchedSynTerms,
        );
        final abstractTf = _conceptTf(
          doc.abstractCounts,
          concept,
          matchedSynTerms,
        );
        final claimsTf = _conceptTf(
          doc.claimsCounts,
          concept,
          matchedSynTerms,
        );

        if (titleTf > 0 || abstractTf > 0 || claimsTf > 0) {
          matchedConcepts++;
        }

        if (titleTf > 0) {
          titleBm25 += idf *
              titleWeight *
              _bm25Saturation(titleTf, doc.titleStems.length, avgTitle, b: 0.65);
        }
        if (abstractTf > 0) {
          abstractBm25 += idf *
              abstractWeight *
              _bm25Saturation(
                abstractTf,
                doc.abstractStems.length,
                avgAbstract,
                b: 0.75,
              );
        }
        if (claimsTf > 0) {
          claimsBm25 += idf *
              claimsWeight *
              _bm25Saturation(
                claimsTf,
                doc.claimsStems.length,
                avgClaims,
                b: 0.75,
              );
        }
      }

      final coverageRatio =
          concepts.isEmpty ? 0.0 : matchedConcepts / concepts.length;
      final coverageBonus =
          concepts.isEmpty ? 0.0 : 3.0 * coverageRatio * coverageRatio;

      var phraseBonus = 0.0;
      for (final group in orderedStemGroups) {
        if (group.length >= 2) {
          if (_containsAdjacentPair(doc.titleStems, group)) {
            phraseBonus += 1.6;
          } else if (_containsAdjacentPair(doc.abstractStems, group)) {
            phraseBonus += 0.8;
          }
        }
      }

      final ipcOverlap = _computeIpcBonus(
        patent,
        explicitCodes: prepared.explicitIpcCodes,
        predicted: prepared.predictedIpcs,
      );

      final bm25Sum = titleBm25 + abstractBm25 + claimsBm25;
      final rawTotal = bm25Sum + coverageBonus + phraseBonus + ipcOverlap.bonus;

      final double baseCalibrated;
      if (matchedConcepts == 0 && ipcOverlap.bonus <= 0.0) {
        baseCalibrated = 0.0;
      } else {
        final normalized =
            100.0 * (rawTotal / (rawTotal + calibrationScale));
        baseCalibrated = double.parse(
          normalized.clamp(0.0, 100.0).toStringAsFixed(2),
        );
      }

      final exactMatch = _evaluateExactPhraseMatch(
        doc: doc,
        candidates: exactCandidates,
        isExplicitExact: prepared.normalized.isExactPhrase ||
            (prepared.exactPhrase?.trim().isNotEmpty == true),
      );

      final double calibrated;
      if (exactMatch.fullTitleScore != null) {
        calibrated = _round2(
          math.max(baseCalibrated, exactMatch.fullTitleScore!).clamp(98.0, 100.0),
        );
      } else if (exactMatch.titleSubstringBoost > 0 ||
          exactMatch.abstractPhraseBoost > 0) {
        final boosted = baseCalibrated +
            exactMatch.titleSubstringBoost +
            exactMatch.abstractPhraseBoost;
        calibrated = _round2(boosted.clamp(0.0, 97.9));
      } else {
        calibrated = baseCalibrated;
      }

      final fieldMatches = <String, double>{
        if (titleBm25 > 0) 'title': _round2(titleBm25),
        if (abstractBm25 > 0) 'abstract': _round2(abstractBm25),
        if (claimsBm25 > 0) 'claims': _round2(claimsBm25),
        if (phraseBonus > 0) 'phrase': _round2(phraseBonus),
        if (exactMatch.fullTitleScore != null)
          'exactTitle': _round2(exactMatch.fullTitleScore!),
        if (exactMatch.titleSubstringBoost > 0)
          'exactTitleSubstring': _round2(exactMatch.titleSubstringBoost),
        if (exactMatch.abstractPhraseBoost > 0)
          'exactAbstractPhrase': _round2(exactMatch.abstractPhraseBoost),
      };

      final summaryParts = <String>[
        if (exactMatch.fullTitleScore != null) 'Exact full-title match',
        if (exactMatch.titleSubstringBoost > 0) 'Exact title phrase (+35)',
        if (exactMatch.abstractPhraseBoost > 0) 'Exact abstract phrase (+18)',
      ];
      if (concepts.isNotEmpty) {
        summaryParts.add(
          'Matched $matchedConcepts/${concepts.length} query concepts',
        );
      }
      if (ipcOverlap.matchedCodes.isNotEmpty) {
        summaryParts.add('IPC ${ipcOverlap.matchedCodes.join(', ')}');
      }
      if (matchedSynTerms.isNotEmpty) {
        summaryParts.add('${matchedSynTerms.length} synonym hit(s)');
      }

      final explanation = ScoreExplanation(
        totalScore: calibrated,
        fieldMatches: Map<String, double>.unmodifiable(fieldMatches),
        classificationBonus: _round2(ipcOverlap.bonus),
        synonymMatches: List<String>.unmodifiable(matchedSynTerms),
        semanticContribution: 0.0,
        summary: summaryParts.isEmpty ? null : summaryParts.join('; '),
      );

      scored.add((
        patent: patent.copyWith(
          score: calibrated,
          scoreExplanation: explanation,
        ),
        score: calibrated,
      ));
    }

    scored.sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      if (cmp != 0) return cmp;
      return a.patent.id.compareTo(b.patent.id);
    });

    return List<Patent>.unmodifiable(scored.map((e) => e.patent));
  }

  List<QueryConcept> _effectiveConcepts(PreparedQuery prepared) {
    if (prepared.concepts.isNotEmpty) {
      return prepared.concepts;
    }
    final stems = <String>{
      ...prepared.lemmatizedTokens,
      ..._lemmatizer.lemmatizeTokens(prepared.translatedTerms),
    };
    return stems
        .map(
          (s) => QueryConcept(
            sourceTerm: s,
            directStems: <String>[s],
          ),
        )
        .toList(growable: false);
  }

  List<List<String>> _buildOrderedStemGroups(PreparedQuery prepared) {
    final groups = <List<String>>[];
    final seen = <String>{};

    void addGroup(String raw, String langHint) {
      if (raw.trim().isEmpty) return;
      final stems = _lemmatizer.lemmatizeTokens(
        _normalizer.tokenize(raw),
        languageHint: langHint,
      );
      if (stems.isEmpty) return;
      final key = stems.join(' ');
      if (seen.add(key)) {
        groups.add(stems);
      }
    }

    addGroup(prepared.englishQuery, 'en');
    addGroup(prepared.russianQuery, 'ru');
    for (final entry in prepared.translatedQueriesByLang.entries) {
      addGroup(entry.value, entry.key.trim().toLowerCase());
    }
    return groups;
  }

  double _conceptTf(
    Map<String, int> counts,
    QueryConcept concept,
    Set<String> matchedSynTerms,
  ) {
    var directTf = 0;
    for (final stem in concept.directStems) {
      directTf += counts[stem] ?? 0;
    }
    var synTf = 0;
    for (final stem in concept.synonymStems) {
      final c = counts[stem] ?? 0;
      if (c > 0) {
        synTf += c;
        matchedSynTerms.add(stem);
      }
    }
    final cappedSyn = synTf > 2 ? 2 : synTf;
    return directTf + synonymWeight * cappedSyn;
  }

  double _bm25Saturation(
    double tf,
    int docLen,
    double avgDocLen, {
    required double b,
  }) {
    final denom = tf + k1 * (1.0 - b + b * (docLen / avgDocLen));
    if (denom <= 0.0) return 0.0;
    return (tf * (k1 + 1.0)) / denom;
  }

  bool _containsAdjacentPair(List<String> docStems, List<String> queryStems) {
    if (docStems.length < 2 || queryStems.length < 2) return false;
    for (var q = 0; q < queryStems.length - 1; q++) {
      final a = queryStems[q];
      final b = queryStems[q + 1];
      for (var d = 0; d < docStems.length - 1; d++) {
        if (docStems[d] == a && docStems[d + 1] == b) {
          return true;
        }
      }
    }
    return false;
  }

  ({double bonus, List<String> matchedCodes}) _computeIpcBonus(
    Patent patent, {
    required List<String> explicitCodes,
    required List<IpcPrediction> predicted,
  }) {
    final docCodes = <String>[
      ...patent.ipc,
      ...patent.cpc,
    ].map((c) => c.trim().toUpperCase().replaceAll(' ', '')).toList();

    if (docCodes.isEmpty) {
      return (bonus: 0.0, matchedCodes: const <String>[]);
    }

    var bonus = 0.0;
    final matched = <String>{};

    for (final code in explicitCodes) {
      final target = code.trim().toUpperCase().replaceAll(' ', '');
      if (target.isEmpty) continue;
      for (final docCode in docCodes) {
        if (docCode == target ||
            docCode.startsWith(target) ||
            target.startsWith(docCode)) {
          bonus += 2.2;
          matched.add(target);
          break;
        }
      }
    }

    for (final pred in predicted) {
      final target = pred.code.trim().toUpperCase().replaceAll(' ', '');
      if (target.isEmpty) continue;
      var bestMatch = 0.0;
      for (final docCode in docCodes) {
        if (docCode == target || docCode.startsWith(target)) {
          bestMatch = math.max(
            bestMatch,
            (target.length >= 4 ? 1.5 : 0.7) * pred.score,
          );
        } else if (target.length >= 3 &&
            docCode.length >= 3 &&
            docCode.substring(0, 3) == target.substring(0, 3)) {
          bestMatch = math.max(bestMatch, 0.45 * pred.score);
        }
      }
      if (bestMatch > 0.0) {
        bonus += bestMatch;
        matched.add(pred.code);
      }
    }

    return (
      bonus: math.min(bonus, 4.0),
      matchedCodes: List<String>.unmodifiable(matched),
    );
  }

  _TokenizedPatent _tokenizePatent(Patent patent) {
    final titleTokens = _normalizer.tokenize(patent.title);
    final abstractTokens =
        _normalizer.tokenize(patent.abstract ?? '');
    final claimsTokens = _normalizer.tokenize(patent.claims ?? '');

    final titleStems = _lemmatizer.lemmatizeTokens(titleTokens);
    final abstractStems = _lemmatizer.lemmatizeTokens(abstractTokens);
    final claimsStems = _lemmatizer.lemmatizeTokens(claimsTokens);

    return _TokenizedPatent(
      patent: patent,
      normalizedTitle: _normalizePhrase(patent.title),
      normalizedAbstract: _normalizePhrase(patent.abstract ?? ''),
      titleStems: titleStems,
      abstractStems: abstractStems,
      claimsStems: claimsStems,
      titleCounts: _countStems(titleStems),
      abstractCounts: _countStems(abstractStems),
      claimsCounts: _countStems(claimsStems),
      allStemSet: <String>{
        ...titleStems,
        ...abstractStems,
        ...claimsStems,
      },
    );
  }

  String _normalizePhrase(String text) {
    return _normalizer.normalize(text, removeStopWords: false).cleaned;
  }

  ({
    List<String> primary,
    List<String> secondary,
  }) _buildExactCandidates(PreparedQuery prepared) {
    final primary = <String>[];
    final secondary = <String>[];
    final seen = <String>{};

    void addCandidate(List<String> target, String? raw) {
      if (raw == null) return;
      var trimmed = raw.trim();
      if (trimmed.length >= 2 &&
          ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
              (trimmed.startsWith('«') && trimmed.endsWith('»')))) {
        trimmed = trimmed.substring(1, trimmed.length - 1).trim();
      }
      final norm = _normalizePhrase(trimmed);
      if (norm.isNotEmpty && seen.add(norm)) {
        target.add(norm);
      }
    }

    addCandidate(primary, prepared.exactPhrase);
    addCandidate(primary, prepared.originalQuery);

    addCandidate(secondary, prepared.englishQuery);
    addCandidate(secondary, prepared.russianQuery);
    for (final val in prepared.translatedQueriesByLang.values) {
      addCandidate(secondary, val);
    }

    return (primary: primary, secondary: secondary);
  }

  ({
    double? fullTitleScore,
    double titleSubstringBoost,
    double abstractPhraseBoost,
  }) _evaluateExactPhraseMatch({
    required _TokenizedPatent doc,
    required ({List<String> primary, List<String> secondary}) candidates,
    required bool isExplicitExact,
  }) {
    final normTitle = doc.normalizedTitle;
    final normAbstract = doc.normalizedAbstract;

    if (normTitle.isNotEmpty) {
      for (final p in candidates.primary) {
        if (normTitle == p) {
          return (
            fullTitleScore: 100.0,
            titleSubstringBoost: 0.0,
            abstractPhraseBoost: 0.0,
          );
        }
      }
      for (final s in candidates.secondary) {
        if (normTitle == s) {
          return (
            fullTitleScore: 98.5,
            titleSubstringBoost: 0.0,
            abstractPhraseBoost: 0.0,
          );
        }
      }
    }

    var titleSubstringBoost = 0.0;
    var abstractPhraseBoost = 0.0;

    final allCandidates = <String>[
      ...candidates.primary,
      ...candidates.secondary,
    ];
    for (final phrase in allCandidates) {
      if (!_isEligiblePhraseForSubstring(
        phrase,
        isExplicitExact: isExplicitExact,
      )) {
        continue;
      }
      if (titleSubstringBoost == 0.0 &&
          normTitle.isNotEmpty &&
          _containsExactPhrase(normTitle, phrase)) {
        titleSubstringBoost = 35.0;
      }
      if (abstractPhraseBoost == 0.0 &&
          normAbstract.isNotEmpty &&
          _containsExactPhrase(normAbstract, phrase)) {
        abstractPhraseBoost = 18.0;
      }
      if (titleSubstringBoost > 0.0 && abstractPhraseBoost > 0.0) {
        break;
      }
    }

    return (
      fullTitleScore: null,
      titleSubstringBoost: titleSubstringBoost,
      abstractPhraseBoost: abstractPhraseBoost,
    );
  }

  static bool _isEligiblePhraseForSubstring(
    String phraseNorm, {
    required bool isExplicitExact,
  }) {
    if (phraseNorm.isEmpty) return false;
    if (isExplicitExact) return true;
    if (phraseNorm.contains(' ')) return true;
    if (_cjkPattern.hasMatch(phraseNorm) && phraseNorm.length >= 2) {
      return true;
    }
    return false;
  }

  static bool _containsExactPhrase(String haystackNorm, String phraseNorm) {
    if (_cjkPattern.hasMatch(phraseNorm)) {
      return haystackNorm.contains(phraseNorm);
    }
    return ' $haystackNorm '.contains(' $phraseNorm ');
  }

  static Map<String, int> _countStems(List<String> stems) {
    final counts = <String, int>{};
    for (final stem in stems) {
      counts[stem] = (counts[stem] ?? 0) + 1;
    }
    return counts;
  }

  static double _round2(double value) =>
      double.parse(value.toStringAsFixed(2));
}

class _TokenizedPatent {
  const _TokenizedPatent({
    required this.patent,
    required this.normalizedTitle,
    required this.normalizedAbstract,
    required this.titleStems,
    required this.abstractStems,
    required this.claimsStems,
    required this.titleCounts,
    required this.abstractCounts,
    required this.claimsCounts,
    required this.allStemSet,
  });

  final Patent patent;
  final String normalizedTitle;
  final String normalizedAbstract;
  final List<String> titleStems;
  final List<String> abstractStems;
  final List<String> claimsStems;
  final Map<String, int> titleCounts;
  final Map<String, int> abstractCounts;
  final Map<String, int> claimsCounts;
  final Set<String> allStemSet;
}
