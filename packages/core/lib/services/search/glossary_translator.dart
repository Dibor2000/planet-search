import '../../domain/interfaces/translator.dart';
import '../../domain/models/patent.dart';
import 'language_detector.dart';
import 'patent_dictionary.dart';
import 'stemmer.dart';
import 'text_normalizer.dart';

/// Bilingual RU<->EN patent term and phrase translator backed by [PatentDictionary].
///
/// Uses longest-match-first n-gram lookup over exact and lemmatized terms while
/// optionally preserving patent publication numbers and IPC/CPC codes.
class GlossaryTranslator implements Translator {
  GlossaryTranslator({
    required PatentDictionary dictionary,
    LanguageDetector languageDetector = const LanguageDetector(),
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer? lemmatizer,
  })  : _dictionary = dictionary,
        _languageDetector = languageDetector,
        _normalizer = normalizer,
        _lemmatizer = lemmatizer ??
            RuEnLemmatizer(languageDetector: languageDetector);

  static const String translatorEngineId = 'glossary_ru_en';

  final PatentDictionary _dictionary;
  final LanguageDetector _languageDetector;
  final TextNormalizer _normalizer;
  final RuEnLemmatizer _lemmatizer;

  static final RegExp _refPattern = RegExp(
    r'\b(?:(?:EP|US|WO|RU|CN|JP|KR|DE|FR|GB|EA|SU|CA|AU|BR|IN)[\s.\-/]*\d{4,12}(?:[\s.\-/]*[A-Z]\d?)?|[A-H]\d{2}[A-Z](?:\s*\d+/\d+)?)\b',
    caseSensitive: false,
  );

  static final RegExp _tokenPattern =
      RegExp(r'__PATENTREF_\d+__|[\p{L}\p{N}]+', unicode: true);

  @override
  String get engineId => translatorEngineId;

  @override
  Future<List<LanguagePair>> getInstalledPacks() async {
    return const <LanguagePair>[
      LanguagePair(sourceLang: 'ru', targetLang: 'en', version: '1.0.0'),
      LanguagePair(sourceLang: 'en', targetLang: 'ru', version: '1.0.0'),
    ];
  }

  @override
  Future<TranslationResult> translate(TranslationRequest request) async {
    return translateSync(request);
  }

  /// Synchronous translation entry point used both by [translate] and by the
  /// local query preparation pipeline.
  TranslationResult translateSync(TranslationRequest request) {
    final src = request.sourceLang.trim().toLowerCase();
    final dst = request.targetLang.trim().toLowerCase();
    final text = request.text;

    if (text.trim().isEmpty || src == dst) {
      return TranslationResult(
        sourceText: text,
        translatedText: text,
        sourceLang: src,
        targetLang: dst,
        engineId: engineId,
      );
    }

    if (!request.enforceGlossary ||
        !((src == 'ru' && dst == 'en') || (src == 'en' && dst == 'ru'))) {
      return TranslationResult(
        sourceText: text,
        translatedText: text,
        sourceLang: src,
        targetLang: dst,
        engineId: engineId,
      );
    }

    final placeholders = <String, String>{};
    var workingText = text;
    var preservedRefsCount = 0;

    if (request.preservePatentRefs) {
      var refIdx = 0;
      workingText = workingText.replaceAllMapped(_refPattern, (match) {
        final token = '__PATENTREF_${refIdx++}__';
        placeholders[token] = match.group(0)!;
        preservedRefsCount++;
        return token;
      });
    }

    final matches = _tokenPattern.allMatches(workingText).toList(growable: false);
    if (matches.isEmpty) {
      var restored = workingText;
      placeholders.forEach((key, value) {
        restored = restored.replaceAll(key, value);
      });
      return TranslationResult(
        sourceText: text,
        translatedText: restored,
        sourceLang: src,
        targetLang: dst,
        engineId: engineId,
        preservedRefsCount: preservedRefsCount,
      );
    }

    final appliedTerms = <String>[];
    final buffer = StringBuffer();
    var cursor = 0;
    var i = 0;

    while (i < matches.length) {
      final currentMatch = matches[i];
      if (currentMatch.start > cursor) {
        buffer.write(workingText.substring(cursor, currentMatch.start));
      }

      final currentToken = currentMatch.group(0)!;
      if (placeholders.containsKey(currentToken)) {
        buffer.write(placeholders[currentToken]);
        cursor = currentMatch.end;
        i++;
        continue;
      }

      // Greedy longest n-gram match (up to 4 tokens).
      var matchedSpan = 0;
      String? replacement;
      final maxSpan = (matches.length - i) < 4 ? (matches.length - i) : 4;

      for (var span = maxSpan; span >= 1; span--) {
        final phraseTokens = <String>[];
        var containsPlaceholder = false;
        for (var j = 0; j < span; j++) {
          final tok = matches[i + j].group(0)!;
          if (placeholders.containsKey(tok)) {
            containsPlaceholder = true;
            break;
          }
          phraseTokens.add(tok);
        }
        if (containsPlaceholder) continue;

        final candidatePhrase = phraseTokens.join(' ');
        final entries = src == 'ru'
            ? _dictionary.lookupRu(candidatePhrase)
            : _dictionary.lookupEn(candidatePhrase);
        if (entries.isNotEmpty) {
          final entry = entries.first;
          replacement = src == 'ru' ? entry.en : entry.ru;
          appliedTerms.add(
            '${phraseTokens.join(' ')} -> $replacement',
          );
          matchedSpan = span;
          break;
        }
      }

      if (matchedSpan > 0 && replacement != null) {
        buffer.write(replacement);
        cursor = matches[i + matchedSpan - 1].end;
        i += matchedSpan;
      } else {
        buffer.write(currentToken);
        cursor = currentMatch.end;
        i++;
      }
    }

    if (cursor < workingText.length) {
      buffer.write(workingText.substring(cursor));
    }

    return TranslationResult(
      sourceText: text,
      translatedText: buffer.toString(),
      sourceLang: src,
      targetLang: dst,
      engineId: engineId,
      glossaryTermsApplied: List<String>.unmodifiable(appliedTerms),
      preservedRefsCount: preservedRefsCount,
    );
  }

  /// Extracts target-language translated terms for a search query, returning
  /// both individual translated terms and the combined translated query string.
  ({
    String translatedQuery,
    List<String> translatedTerms,
    List<String> glossaryTermsApplied,
  }) translateQueryTerms(
    String query, {
    required String sourceLang,
    required String targetLang,
  }) {
    final result = translateSync(
      TranslationRequest(
        text: query,
        sourceLang: sourceLang,
        targetLang: targetLang,
        preservePatentRefs: true,
        enforceGlossary: true,
      ),
    );

    final norm = _normalizer.normalize(result.translatedText);
    final translatedTerms = <String>[];
    final seen = <String>{};

    // Collect only tokens in targetLang (or alphanumeric technical codes).
    for (final token in norm.tokens) {
      final isTargetScript = targetLang == 'en'
          ? !_languageDetector.containsCyrillic(token)
          : !_languageDetector.containsLatin(token) ||
              RegExp(r'\d').hasMatch(token);
      if (isTargetScript && seen.add(token)) {
        translatedTerms.add(token);
      }
    }

    // Also inspect individual source lemmas for glossary hits that may include
    // multi-word target equivalents or English/Russian variants.
    final sourceNorm = _normalizer.normalize(query);
    for (final token in sourceNorm.tokens) {
      final lemma = _lemmatizer.lemmatizeToken(token, languageHint: sourceLang);
      final entries = sourceLang == 'ru'
          ? _dictionary.lookupRu(token)
          : _dictionary.lookupEn(token);
      final fallbackEntries = entries.isNotEmpty
          ? entries
          : (sourceLang == 'ru'
              ? _dictionary.lookupRu(lemma)
              : _dictionary.lookupEn(lemma));
      for (final entry in fallbackEntries.take(1)) {
        final targetPhrase = sourceLang == 'ru' ? entry.en : entry.ru;
        for (final t in _normalizer.tokenize(targetPhrase)) {
          if (seen.add(t)) {
            translatedTerms.add(t);
          }
        }
      }
    }

    return (
      translatedQuery: result.translatedText,
      translatedTerms: List<String>.unmodifiable(translatedTerms),
      glossaryTermsApplied: result.glossaryTermsApplied,
    );
  }

  @override
  Future<Patent> translatePatentFields(
    Patent patent, {
    required String targetLang,
    bool includeClaims = true,
  }) async {
    final target = targetLang.trim().toLowerCase();
    final detectedTitle = _languageDetector.detectPrimary(
      patent.title,
      fallback: patent.language.toLowerCase(),
    );
    final sourceLang = (patent.language.toLowerCase() == 'ru' ||
            patent.language.toLowerCase() == 'en')
        ? patent.language.toLowerCase()
        : detectedTitle;

    if (sourceLang == target) {
      return patent;
    }

    final translatedTitle = translateSync(
      TranslationRequest(
        text: patent.title,
        sourceLang: sourceLang,
        targetLang: target,
      ),
    ).translatedText;

    final translatedAbstract = patent.abstract == null
        ? null
        : translateSync(
            TranslationRequest(
              text: patent.abstract!,
              sourceLang: sourceLang,
              targetLang: target,
            ),
          ).translatedText;

    final translatedClaims = (!includeClaims || patent.claims == null)
        ? patent.claims
        : translateSync(
            TranslationRequest(
              text: patent.claims!,
              sourceLang: sourceLang,
              targetLang: target,
            ),
          ).translatedText;

    return patent.copyWith(
      title: translatedTitle,
      abstract: translatedAbstract,
      claims: translatedClaims,
      language: target,
    );
  }
}
