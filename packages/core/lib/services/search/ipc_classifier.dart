import 'package:meta/meta.dart';

import 'patent_dictionary.dart';
import 'stemmer.dart';
import 'text_normalizer.dart';

/// Predicted IPC/CPC classification candidate for a search query.
@immutable
class IpcPrediction {
  const IpcPrediction({
    required this.code,
    required this.titleEn,
    required this.titleRu,
    required this.score,
    this.level = 'subclass',
    this.matchedKeywords = const <String>[],
  });

  final String code;
  final String titleEn;
  final String titleRu;

  /// Normalized confidence score in `0.0..1.0`.
  final double score;
  final String level;
  final List<String> matchedKeywords;
}

/// Rule- and keyword-based IPC/CPC classifier backed by [PatentDictionary].
class IpcCpcClassifier {
  IpcCpcClassifier({
    required PatentDictionary dictionary,
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer lemmatizer = const RuEnLemmatizer(),
  })  : _dictionary = dictionary,
        _normalizer = normalizer,
        _lemmatizer = lemmatizer {
    _indexEntries();
  }

  final PatentDictionary _dictionary;
  final TextNormalizer _normalizer;
  final RuEnLemmatizer _lemmatizer;

  final List<_IndexedIpcEntry> _indexed = <_IndexedIpcEntry>[];

  void _indexEntries() {
    for (final entry in _dictionary.ipcCpcEntries) {
      final keywordStems = <String>{};
      final keywordPhrases = <String>[];
      for (final kw in <String>[...entry.keywordsEn, ...entry.keywordsRu]) {
        final norm = _normalizer.normalize(kw);
        if (norm.cleaned.isNotEmpty) {
          keywordPhrases.add(norm.cleaned);
        }
        keywordStems.addAll(_lemmatizer.lemmatizeTokens(norm.tokens));
      }

      final titleStems = <String>{
        ..._lemmatizer.lemmatizeTokens(_normalizer.tokenize(entry.titleEn)),
        ..._lemmatizer.lemmatizeTokens(_normalizer.tokenize(entry.titleRu)),
      };

      _indexed.add(
        _IndexedIpcEntry(
          entry: entry,
          keywordPhrases: List<String>.unmodifiable(keywordPhrases),
          keywordStems: Set<String>.unmodifiable(keywordStems),
          titleStems: Set<String>.unmodifiable(titleStems),
        ),
      );
    }
  }

  /// Predicts up to [topK] IPC/CPC classifications for [query] (optionally
  /// augmented with [translatedQuery] and glossary hints).
  List<IpcPrediction> classify(
    String query, {
    String? translatedQuery,
    int topK = 5,
    double minScore = 0.1,
  }) {
    if (_indexed.isEmpty) {
      return const <IpcPrediction>[];
    }

    final combined = translatedQuery == null || translatedQuery.trim().isEmpty
        ? query
        : '$query $translatedQuery';
    final norm = _normalizer.normalize(combined);
    final queryStems = _lemmatizer.uniqueLemmas(norm.tokens).toSet();
    final explicitCodes = TextNormalizer.extractIpcCodes(combined);

    // Gather glossary IPC hints matching query tokens.
    final glossaryHintWeights = <String, double>{};
    for (final token in norm.tokens) {
      for (final entry in <GlossaryEntry>[
        ..._dictionary.lookupEn(token),
        ..._dictionary.lookupRu(token),
      ]) {
        for (final hint in entry.ipcHints) {
          final upper = hint.trim().toUpperCase();
          if (upper.isNotEmpty) {
            glossaryHintWeights[upper] =
                (glossaryHintWeights[upper] ?? 0.0) + 1.0;
          }
        }
      }
    }

    final rawScored = <_ScoredPrediction>[];

    for (final item in _indexed) {
      final codeUpper = item.entry.code.toUpperCase();
      var rawScore = 0.0;
      final matched = <String>[];

      // 1. Direct IPC/CPC code match in query.
      for (final explicit in explicitCodes) {
        if (explicit == codeUpper ||
            explicit.startsWith(codeUpper) ||
            codeUpper.startsWith(explicit)) {
          rawScore += explicit == codeUpper ? 10.0 : 5.0;
          matched.add(explicit);
        }
      }

      // 2. Exact keyword phrase match.
      for (final phrase in item.keywordPhrases) {
        if (phrase.contains(' ') && norm.cleaned.contains(phrase)) {
          rawScore += 3.5;
          matched.add(phrase);
        }
      }

      // 3. Keyword stem overlap.
      for (final stem in queryStems) {
        if (item.keywordStems.contains(stem)) {
          rawScore += 2.2;
          matched.add(stem);
        } else if (item.titleStems.contains(stem)) {
          rawScore += 0.9;
          matched.add(stem);
        }
      }

      // 4. Glossary IPC hint boost.
      for (final hintEntry in glossaryHintWeights.entries) {
        if (codeUpper == hintEntry.key ||
            codeUpper.startsWith(hintEntry.key)) {
          rawScore += 0.8 * hintEntry.value;
        }
      }

      if (rawScore <= 0.0) continue;

      // Prefer more specific levels (subclass/group over top-level section)
      // when keyword matches are tied.
      final specificityMultiplier = switch (item.entry.level.toLowerCase()) {
        'group' || 'subgroup' => 1.25,
        'subclass' => 1.15,
        'class' => 1.0,
        _ => 0.85,
      };
      rawScore *= specificityMultiplier;

      rawScored.add(
        _ScoredPrediction(
          entry: item.entry,
          rawScore: rawScore,
          matchedKeywords: matched.toSet().toList(growable: false),
        ),
      );
    }

    if (rawScored.isEmpty) {
      return const <IpcPrediction>[];
    }

    rawScored.sort((a, b) => b.rawScore.compareTo(a.rawScore));
    final maxRaw = rawScored.first.rawScore;

    final predictions = <IpcPrediction>[];
    for (final item in rawScored.take(topK)) {
      final normalizedScore =
          maxRaw <= 0.0 ? 0.0 : (item.rawScore / maxRaw).clamp(0.0, 1.0);
      if (normalizedScore < minScore) continue;
      predictions.add(
        IpcPrediction(
          code: item.entry.code,
          titleEn: item.entry.titleEn,
          titleRu: item.entry.titleRu,
          score: double.parse(normalizedScore.toStringAsFixed(4)),
          level: item.entry.level,
          matchedKeywords: List<String>.unmodifiable(item.matchedKeywords),
        ),
      );
    }

    return List<IpcPrediction>.unmodifiable(predictions);
  }
}

class _IndexedIpcEntry {
  const _IndexedIpcEntry({
    required this.entry,
    required this.keywordPhrases,
    required this.keywordStems,
    required this.titleStems,
  });

  final IpcCpcEntry entry;
  final List<String> keywordPhrases;
  final Set<String> keywordStems;
  final Set<String> titleStems;
}

class _ScoredPrediction {
  const _ScoredPrediction({
    required this.entry,
    required this.rawScore,
    required this.matchedKeywords,
  });

  final IpcCpcEntry entry;
  final double rawScore;
  final List<String> matchedKeywords;
}
