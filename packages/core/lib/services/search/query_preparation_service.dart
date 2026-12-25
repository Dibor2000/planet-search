import 'dart:async';
import 'dart:math' as math;

import '../../data/ai/custom_ai_provider.dart';
import '../../data/providers/federated_patent_search.dart';
import '../../data/providers/provider_exceptions.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'bm25_ranker.dart';
import 'family_deduplicator.dart';
import 'free_query_translator.dart';
import 'glossary_translator.dart';
import 'ipc_classifier.dart';
import 'language_detector.dart';
import 'multilingual_patent_terms.dart';
import 'patent_dictionary.dart';
import 'provider_query_builder.dart';
import 'search_progress.dart';
import 'stemmer.dart';
import 'text_normalizer.dart';

/// Orchestrates the local search intelligence pipeline, optional BYOK AI
/// refinement/reranking, and progressive multi-tier concurrent execution
/// across [PatentProvider]s.
class QueryPreparationService {
  QueryPreparationService({
    required PatentDictionary dictionary,
    LanguageDetector languageDetector = const LanguageDetector(),
    TextNormalizer textNormalizer = const TextNormalizer(),
    RuEnLemmatizer? lemmatizer,
    GlossaryTranslator? translator,
    IpcCpcClassifier? ipcClassifier,
    ProviderQueryBuilder queryBuilder = const ProviderQueryBuilder(),
    FamilyDeduplicator deduplicator = const FamilyDeduplicator(),
    PatentRanker? ranker,
    SearchAiProvider? aiProvider,
    FreeQueryTranslator? freeTranslator,
    List<String> targetLanguages = defaultTargetLanguages,
    MultilingualPatentTerms multilingualTerms = const MultilingualPatentTerms(),
    AppLogger? logger,
  })  : _dictionary = dictionary,
        _languageDetector = languageDetector,
        _normalizer = textNormalizer,
        _lemmatizer =
            lemmatizer ?? RuEnLemmatizer(languageDetector: languageDetector),
        _translator = translator ??
            GlossaryTranslator(
              dictionary: dictionary,
              languageDetector: languageDetector,
              normalizer: textNormalizer,
              lemmatizer: lemmatizer ??
                  RuEnLemmatizer(languageDetector: languageDetector),
            ),
        _ipcClassifier = ipcClassifier ??
            IpcCpcClassifier(
              dictionary: dictionary,
              normalizer: textNormalizer,
              lemmatizer: lemmatizer ??
                  RuEnLemmatizer(languageDetector: languageDetector),
            ),
        _queryBuilder = queryBuilder,
        _deduplicator = deduplicator,
        _ranker = ranker ??
            PatentRanker(
              normalizer: textNormalizer,
              lemmatizer: lemmatizer ??
                  RuEnLemmatizer(languageDetector: languageDetector),
            ),
        _aiProvider = aiProvider,
        _freeTranslator = freeTranslator,
        _targetLanguages = List<String>.unmodifiable(
          targetLanguages.isEmpty ? defaultTargetLanguages : targetLanguages,
        ),
        _multilingualTerms = multilingualTerms,
        _logger = logger ?? AppLogger('QueryPreparationService');

  static const List<String> defaultTargetLanguages = <String>[
    'en',
    'ru',
    'zh',
    'ja',
    'ko',
    'de',
    'fr',
    'es',
  ];

  final PatentDictionary _dictionary;
  final LanguageDetector _languageDetector;
  final TextNormalizer _normalizer;
  final RuEnLemmatizer _lemmatizer;
  final GlossaryTranslator _translator;
  final IpcCpcClassifier _ipcClassifier;
  final ProviderQueryBuilder _queryBuilder;
  final FamilyDeduplicator _deduplicator;
  final PatentRanker _ranker;
  final SearchAiProvider? _aiProvider;
  final FreeQueryTranslator? _freeTranslator;
  final List<String> _targetLanguages;
  final MultilingualPatentTerms _multilingualTerms;
  final AppLogger _logger;

  /// Runs language detection, normalization, lemmatization, multilingual
  /// translation (via [SearchAiProvider] when available, with [GlossaryTranslator]
  /// + built-in multilingual terms fallback), synonym extraction, and IPC/CPC
  /// classification on [rawQuery].
  Future<PreparedQuery> prepare(
    String rawQuery, {
    List<String> countries = const <String>[],
    List<String> ipcCodes = const <String>[],
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? targetLanguages,
    int maxIpcPredictions = 5,
    int maxSynonymsPerTerm = 4,
    CancellationToken? cancelToken,
  }) async {
    _throwIfCancelled(cancelToken);
    final analyzed = _analyzeQuery(rawQuery);
    _throwIfCancelled(cancelToken);

    final effectiveLanguages = _normalizeTargetLanguages(targetLanguages);
    final translated = await _translateWithOptionalAi(
      rawQuery: rawQuery,
      analyzed: analyzed,
      targetLanguages: effectiveLanguages,
      cancelToken: cancelToken,
    );
    _throwIfCancelled(cancelToken);

    return _classifyAndBuildPrepared(
      rawQuery: rawQuery,
      analyzed: analyzed,
      translated: translated,
      countries: countries,
      ipcCodes: ipcCodes,
      dateFrom: dateFrom,
      dateTo: dateTo,
      maxIpcPredictions: maxIpcPredictions,
      maxSynonymsPerTerm: maxSynonymsPerTerm,
    );
  }

  /// Streams real-time [SearchProgress] events through query preparation,
  /// exact-tier concurrent native-language search, optional expanded-tier
  /// fallback when exact hits fall below [exactThreshold], deduplication, and
  /// BM25+IPC ranking (with optional Gemini reranking).
  Stream<SearchProgress> executeSearch({
    required String query,
    required List<PatentProvider> providers,
    List<String>? providerIds,
    List<String> countries = const <String>[],
    List<String> ipcCodes = const <String>[],
    DateTime? dateFrom,
    DateTime? dateTo,
    List<String>? targetLanguages,
    String responseLang = 'ru',
    int page = 1,
    int pageSize = 25,
    int exactThreshold = 5,
    bool enableExpandedFallback = true,
    int maxIpcPredictions = 5,
    int maxSynonymsPerTerm = 4,
    CancellationToken? cancelToken,
  }) async* {
    final stopwatch = Stopwatch()..start();

    bool checkCancelled() => cancelToken?.isCancelled == true;

    try {
      if (checkCancelled()) {
        yield const SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.0,
          message: 'Search cancelled before start',
        );
        return;
      }

      // Stage 1: Preparing (language detection + normalization + lemmatization)
      yield const SearchProgress(
        stage: SearchStage.preparing,
        progress: 0.10,
        message: 'Detecting language, normalizing, and lemmatizing query',
      );
      final analyzed = _analyzeQuery(query);
      if (checkCancelled()) {
        yield const SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.10,
          message: 'Search cancelled during query normalization',
        );
        return;
      }

      // Stage 2: Translating & expanding glossary/AI synonyms
      yield const SearchProgress(
        stage: SearchStage.translating,
        progress: 0.25,
        message: 'Translating patent terms and collecting synonyms',
      );
      final effectiveLanguages = _normalizeTargetLanguages(targetLanguages);
      final translated = await _translateWithOptionalAi(
        rawQuery: query,
        analyzed: analyzed,
        targetLanguages: effectiveLanguages,
        cancelToken: cancelToken,
      );
      if (checkCancelled()) {
        yield const SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.25,
          message: 'Search cancelled during translation',
        );
        return;
      }

      // Stage 3: Classifying IPC/CPC
      yield const SearchProgress(
        stage: SearchStage.classifying,
        progress: 0.40,
        message: 'Predicting relevant IPC/CPC classifications',
      );
      final prepared = _classifyAndBuildPrepared(
        rawQuery: query,
        analyzed: analyzed,
        translated: translated,
        countries: countries,
        ipcCodes: ipcCodes,
        dateFrom: dateFrom,
        dateTo: dateTo,
        maxIpcPredictions: maxIpcPredictions,
        maxSynonymsPerTerm: maxSynonymsPerTerm,
      );
      if (checkCancelled()) {
        yield SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.40,
          message: 'Search cancelled during classification',
          preparedQuery: prepared,
        );
        return;
      }

      // Select active providers
      final selectedProviders = providers.where((p) {
        if (!p.capabilities.supportsSearch) return false;
        if (providerIds != null && !providerIds.contains(p.id)) return false;
        return true;
      }).toList(growable: false);

      // Stage 4: Building Tier 1 (exact) native-language provider queries
      final exactPlans = _queryBuilder.buildNativeLanguagePlans(
        prepared: prepared,
        providerIds: selectedProviders.map((p) => p.id).toList(growable: false),
        tier: SearchTier.exact,
        targetLanguages: effectiveLanguages,
        countries: countries,
        explicitIpcCodes: prepared.explicitIpcCodes,
        dateFrom: dateFrom,
        dateTo: dateTo,
        page: page,
        pageSize: pageSize,
      );

      yield SearchProgress(
        stage: SearchStage.buildingQueries,
        progress: 0.50,
        message: 'Built ${exactPlans.length} provider query plan(s)',
        preparedQuery: prepared,
        activeTier: SearchTier.exact,
        queryPlans: exactPlans,
      );
      if (checkCancelled()) {
        yield SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.50,
          message: 'Search cancelled before provider execution',
          preparedQuery: prepared,
          queryPlans: exactPlans,
        );
        return;
      }

      // Stage 5: Tier 1 Exact search
      yield SearchProgress(
        stage: SearchStage.searchingExact,
        progress: 0.60,
        message: 'Executing exact search across ${selectedProviders.length} provider(s)',
        preparedQuery: prepared,
        activeTier: SearchTier.exact,
        queryPlans: exactPlans,
      );

      final tiersExecuted = <SearchTier>[SearchTier.exact];
      final allPlans = <ProviderQueryPlan>[...exactPlans];
      final rawHits = <Patent>[];
      final succeededProviders = <String>{};
      final providerErrorMap = <String, ProviderFailure>{};
      var lastPartialEmitMs = -1000;
      var exactCancelled = false;

      ExecutedSearchResult buildPartialResult() {
        final deduped = _deduplicator.deduplicate(rawHits);
        final rankedPartial = _ranker.rank(deduped, prepared);
        return ExecutedSearchResult(
          preparedQuery: prepared,
          items: rankedPartial,
          totalRawHits: rawHits.length,
          deduplicatedCount: deduped.length,
          tiersExecuted: List<SearchTier>.unmodifiable(tiersExecuted),
          queryPlans: List<ProviderQueryPlan>.unmodifiable(allPlans),
          elapsed: stopwatch.elapsed,
          succeededProviders:
              List<String>.unmodifiable(succeededProviders.toList()),
          providerErrors:
              List<ProviderFailure>.unmodifiable(providerErrorMap.values),
        );
      }

      await for (final update in _streamProviderPlans(
        providers: selectedProviders,
        plans: exactPlans,
        cancelToken: cancelToken,
      )) {
        if (update.cancelled || checkCancelled()) {
          exactCancelled = true;
          break;
        }
        rawHits.addAll(update.items);
        if (update.succeededProviderId != null) {
          succeededProviders.add(update.succeededProviderId!);
          providerErrorMap.remove(update.succeededProviderId!);
        }
        if (update.error != null &&
            !succeededProviders.contains(update.error!.providerId)) {
          providerErrorMap[update.error!.providerId] = update.error!;
        }

        final fraction = update.totalPlans > 0
            ? update.completedPlans / update.totalPlans
            : 1.0;
        final elapsedMs = stopwatch.elapsedMilliseconds;
        final shouldEmitPartial = rawHits.isNotEmpty &&
            (lastPartialEmitMs < 0 ||
                elapsedMs - lastPartialEmitMs >= 150 ||
                update.completedPlans == update.totalPlans);
        if (shouldEmitPartial) {
          lastPartialEmitMs = elapsedMs;
          yield SearchProgress(
            stage: SearchStage.searchingExact,
            progress: 0.60 + 0.10 * fraction,
            message:
                'Searching (${update.completedPlans}/${update.totalPlans}) — ${rawHits.length} raw hit(s)',
            preparedQuery: prepared,
            activeTier: SearchTier.exact,
            queryPlans: allPlans,
            partialResult: buildPartialResult(),
          );
        }
      }
      if (exactCancelled || checkCancelled()) {
        yield SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.65,
          message: 'Search cancelled during exact provider lookup',
          preparedQuery: prepared,
          activeTier: SearchTier.exact,
          queryPlans: allPlans,
        );
        return;
      }

      // Check deduplicated exact count against threshold for Tier 2 expansion.
      final exactDedupedCount = _deduplicator.deduplicate(rawHits).length;
      final shouldExpand = enableExpandedFallback &&
          selectedProviders.isNotEmpty &&
          prepared.extractedPatentNumber == null &&
          exactDedupedCount < exactThreshold;

      if (shouldExpand) {
        if (checkCancelled()) {
          yield SearchProgress(
            stage: SearchStage.cancelled,
            progress: 0.70,
            message: 'Search cancelled before expanded fallback',
            preparedQuery: prepared,
            queryPlans: allPlans,
          );
          return;
        }

        final expandedPlans = _queryBuilder.buildNativeLanguagePlans(
          prepared: prepared,
          providerIds:
              selectedProviders.map((p) => p.id).toList(growable: false),
          tier: SearchTier.expanded,
          targetLanguages: effectiveLanguages,
          countries: countries,
          explicitIpcCodes: prepared.explicitIpcCodes,
          dateFrom: dateFrom,
          dateTo: dateTo,
          page: page,
          pageSize: pageSize,
        );
        tiersExecuted.add(SearchTier.expanded);
        allPlans.addAll(expandedPlans);

        yield SearchProgress(
          stage: SearchStage.searchingExpanded,
          progress: 0.75,
          message:
              'Exact hits ($exactDedupedCount) below threshold ($exactThreshold); running expanded search',
          preparedQuery: prepared,
          activeTier: SearchTier.expanded,
          queryPlans: expandedPlans,
          partialResult: rawHits.isNotEmpty ? buildPartialResult() : null,
        );

        var expandedCancelled = false;
        await for (final update in _streamProviderPlans(
          providers: selectedProviders,
          plans: expandedPlans,
          cancelToken: cancelToken,
        )) {
          if (update.cancelled || checkCancelled()) {
            expandedCancelled = true;
            break;
          }
          rawHits.addAll(update.items);
          if (update.succeededProviderId != null) {
            succeededProviders.add(update.succeededProviderId!);
            providerErrorMap.remove(update.succeededProviderId!);
          }
          if (update.error != null &&
              !succeededProviders.contains(update.error!.providerId)) {
            providerErrorMap[update.error!.providerId] = update.error!;
          }

          final fraction = update.totalPlans > 0
              ? update.completedPlans / update.totalPlans
              : 1.0;
          final elapsedMs = stopwatch.elapsedMilliseconds;
          final shouldEmitPartial = rawHits.isNotEmpty &&
              (lastPartialEmitMs < 0 ||
                  elapsedMs - lastPartialEmitMs >= 150 ||
                  update.completedPlans == update.totalPlans);
          if (shouldEmitPartial) {
            lastPartialEmitMs = elapsedMs;
            yield SearchProgress(
              stage: SearchStage.searchingExpanded,
              progress: 0.75 + 0.08 * fraction,
              message:
                  'Expanded search (${update.completedPlans}/${update.totalPlans}) — ${rawHits.length} raw hit(s)',
              preparedQuery: prepared,
              activeTier: SearchTier.expanded,
              queryPlans: allPlans,
              partialResult: buildPartialResult(),
            );
          }
        }
        if (expandedCancelled || checkCancelled()) {
          yield SearchProgress(
            stage: SearchStage.cancelled,
            progress: 0.80,
            message: 'Search cancelled during expanded provider lookup',
            preparedQuery: prepared,
            activeTier: SearchTier.expanded,
            queryPlans: allPlans,
          );
          return;
        }
      }

      // Stage 6: Deduplicating
      yield SearchProgress(
        stage: SearchStage.deduplicating,
        progress: 0.85,
        message: 'Deduplicating ${rawHits.length} raw patent hit(s)',
        preparedQuery: prepared,
        queryPlans: allPlans,
      );
      final deduplicated = _deduplicator.deduplicate(rawHits);
      if (checkCancelled()) {
        yield SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.85,
          message: 'Search cancelled during deduplication',
          preparedQuery: prepared,
          queryPlans: allPlans,
        );
        return;
      }

      // Stage 7: BM25 + IPC ranking (+ optional Gemini rerank blend)
      yield SearchProgress(
        stage: SearchStage.ranking,
        progress: 0.93,
        message: 'Scoring and ranking ${deduplicated.length} unique patent(s)',
        preparedQuery: prepared,
        queryPlans: allPlans,
      );
      var ranked = _ranker.rank(deduplicated, prepared);
      if (_aiProvider != null &&
          ranked.isNotEmpty &&
          prepared.extractedPatentNumber == null &&
          !checkCancelled()) {
        final rerankScores = await _aiProvider.rerankPatents(
          query,
          ranked.take(15).toList(growable: false),
          responseLang: responseLang,
          cancelToken: cancelToken,
        );
        if (rerankScores != null && rerankScores.isNotEmpty) {
          ranked = _blendRerankScores(ranked, rerankScores);
        }
      }
      if (checkCancelled()) {
        yield SearchProgress(
          stage: SearchStage.cancelled,
          progress: 0.93,
          message: 'Search cancelled during ranking',
          preparedQuery: prepared,
          queryPlans: allPlans,
        );
        return;
      }

      stopwatch.stop();
      final result = ExecutedSearchResult(
        preparedQuery: prepared,
        items: ranked,
        totalRawHits: rawHits.length,
        deduplicatedCount: deduplicated.length,
        tiersExecuted: List<SearchTier>.unmodifiable(tiersExecuted),
        queryPlans: List<ProviderQueryPlan>.unmodifiable(allPlans),
        elapsed: stopwatch.elapsed,
        succeededProviders: List<String>.unmodifiable(succeededProviders),
        providerErrors:
            List<ProviderFailure>.unmodifiable(providerErrorMap.values),
      );

      yield SearchProgress(
        stage: SearchStage.completed,
        progress: 1.0,
        message: 'Completed search with ${ranked.length} ranked result(s)',
        preparedQuery: prepared,
        queryPlans: allPlans,
        result: result,
      );
    } on ProviderCancelledException {
      yield const SearchProgress(
        stage: SearchStage.cancelled,
        progress: 0.0,
        message: 'Search cancelled',
      );
    } catch (error, stackTrace) {
      _logger.severe('Search pipeline failed', error, stackTrace);
      yield SearchProgress(
        stage: SearchStage.failed,
        progress: 1.0,
        message: 'Search failed: $error',
        error: error,
      );
    }
  }

  _AnalyzedQuery _analyzeQuery(String rawQuery) {
    final normalized = _normalizer.normalize(rawQuery);
    final detectedLanguage = _languageDetector.detect(rawQuery);
    final hint =
        detectedLanguage == 'ru' || detectedLanguage == 'en'
            ? detectedLanguage
            : null;
    final lemmatizedTokens = _lemmatizer.lemmatizeTokens(
      normalized.tokens,
      languageHint: hint,
    );
    return _AnalyzedQuery(
      normalized: normalized,
      detectedLanguage: detectedLanguage,
      lemmatizedTokens: lemmatizedTokens,
    );
  }

  List<String> _normalizeTargetLanguages(List<String>? override) {
    final source =
        (override != null && override.isNotEmpty) ? override : _targetLanguages;
    final seen = <String>{};
    final result = <String>[];
    for (final lang in source) {
      final norm = lang.trim().toLowerCase();
      if (norm.isNotEmpty && seen.add(norm)) {
        result.add(norm);
      }
    }
    return result.isEmpty ? defaultTargetLanguages : result;
  }

  Future<_TranslatedQuery> _translateWithOptionalAi({
    required String rawQuery,
    required _AnalyzedQuery analyzed,
    required List<String> targetLanguages,
    CancellationToken? cancelToken,
  }) async {
    final local = _translateAnalyzed(analyzed);

    AiQueryRefinement? aiRefinement;
    if (_aiProvider != null &&
        analyzed.normalized.extractedPatentNumber == null &&
        cancelToken?.isCancelled != true) {
      aiRefinement = await _aiProvider.refineAndTranslateQuery(
        rawQuery,
        targetLanguages: targetLanguages,
        cancelToken: cancelToken,
      );
    }

    final translatedByLang = <String, String>{};
    if (aiRefinement != null) {
      for (final entry in aiRefinement.translations.entries) {
        final lang = entry.key.trim().toLowerCase();
        final text = entry.value.trim();
        if (lang.isNotEmpty && text.isNotEmpty) {
          translatedByLang[lang] = text;
        }
      }
    }

    if (_freeTranslator != null &&
        analyzed.normalized.extractedPatentNumber == null &&
        cancelToken?.isCancelled != true) {
      final cleanRaw = _stripOuterQuotes(rawQuery.trim());
      final missingLangs = targetLanguages
          .map((l) => l.trim().toLowerCase())
          .where(
            (l) =>
                l.isNotEmpty &&
                l != analyzed.detectedLanguage &&
                !translatedByLang.containsKey(l),
          )
          .toList(growable: false);
      if (cleanRaw.isNotEmpty && missingLangs.isNotEmpty) {
        final freeTranslations = await _freeTranslator.translateToLanguages(
          cleanRaw,
          sourceLang: analyzed.detectedLanguage,
          targetLanguages: missingLangs,
          cancelToken: cancelToken,
        );
        for (final entry in freeTranslations.entries) {
          translatedByLang.putIfAbsent(entry.key, () => entry.value);
        }
      }
    }

    final effectiveEn =
        (translatedByLang['en']?.isNotEmpty == true)
            ? translatedByLang['en']!
            : local.englishQuery;
    final effectiveRu =
        (translatedByLang['ru']?.isNotEmpty == true)
            ? translatedByLang['ru']!
            : local.russianQuery;

    if (targetLanguages.contains('en') &&
        !translatedByLang.containsKey('en') &&
        effectiveEn.trim().isNotEmpty) {
      translatedByLang['en'] = effectiveEn.trim();
    }
    if (targetLanguages.contains('ru') &&
        !translatedByLang.containsKey('ru') &&
        effectiveRu.trim().isNotEmpty) {
      translatedByLang['ru'] = effectiveRu.trim();
    }

    final fallbackSourceEn = effectiveEn.trim().isNotEmpty
        ? effectiveEn.trim()
        : (analyzed.detectedLanguage == 'en'
            ? analyzed.normalized.cleaned
            : '');

    for (final lang in targetLanguages) {
      if (translatedByLang.containsKey(lang)) continue;
      if (fallbackSourceEn.isNotEmpty) {
        final termTranslated =
            _multilingualTerms.translateFromEnglish(fallbackSourceEn, lang);
        if (termTranslated != null && termTranslated.isNotEmpty) {
          translatedByLang[lang] = termTranslated;
        }
      }
    }

    final exactPhrase = analyzed.normalized.isExactPhrase
        ? _stripOuterQuotes(rawQuery.trim())
        : (aiRefinement?.exactPhrase != null &&
                aiRefinement!.exactPhrase!.trim().isNotEmpty
            ? _stripOuterQuotes(aiRefinement.exactPhrase!.trim())
            : null);

    final mergedTranslatedTerms = <String>[
      ...local.translatedTerms,
    ];
    final seenTerms = mergedTranslatedTerms.map((t) => t.toLowerCase()).toSet();
    for (final val in translatedByLang.values) {
      for (final tok in _normalizer.tokenize(val)) {
        if (seenTerms.add(tok.toLowerCase())) {
          mergedTranslatedTerms.add(tok);
        }
      }
    }

    return _TranslatedQuery(
      englishQuery: effectiveEn,
      russianQuery: effectiveRu,
      exactPhrase: (exactPhrase != null && exactPhrase.isNotEmpty)
          ? exactPhrase
          : null,
      translatedQueriesByLang:
          Map<String, String>.unmodifiable(translatedByLang),
      translatedTerms: List<String>.unmodifiable(mergedTranslatedTerms),
      appliedGlossaryTerms: local.appliedGlossaryTerms,
      aiSynonyms: aiRefinement?.synonyms ?? const <String>[],
      aiIpcCodes: aiRefinement?.ipcCodes ?? const <String>[],
    );
  }

  _TranslatedQuery _translateAnalyzed(_AnalyzedQuery analyzed) {
    final tokens = analyzed.normalized.tokens;
    final lang = analyzed.detectedLanguage;

    final enTerms = <String>[];
    final ruTerms = <String>[];
    final enSeen = <String>{};
    final ruSeen = <String>{};
    final appliedGlossary = <String>[];

    if (lang == 'ru') {
      for (final t in tokens) {
        if (ruSeen.add(t)) ruTerms.add(t);
      }
      final res = _translator.translateQueryTerms(
        analyzed.normalized.original,
        sourceLang: 'ru',
        targetLang: 'en',
      );
      for (final t in res.translatedTerms) {
        if (enSeen.add(t)) enTerms.add(t);
      }
      appliedGlossary.addAll(res.glossaryTermsApplied);
    } else if (lang == 'en') {
      for (final t in tokens) {
        if (enSeen.add(t)) enTerms.add(t);
      }
      final res = _translator.translateQueryTerms(
        analyzed.normalized.original,
        sourceLang: 'en',
        targetLang: 'ru',
      );
      for (final t in res.translatedTerms) {
        if (ruSeen.add(t)) ruTerms.add(t);
      }
      appliedGlossary.addAll(res.glossaryTermsApplied);
    } else {
      // Mixed or unknown: preserve script tokens in their native bucket and
      // translate both ways.
      final ruPart = <String>[];
      final enPart = <String>[];
      for (final t in tokens) {
        if (_languageDetector.containsCyrillic(t)) {
          if (ruSeen.add(t)) ruTerms.add(t);
          ruPart.add(t);
        } else {
          if (enSeen.add(t)) enTerms.add(t);
          enPart.add(t);
        }
      }
      if (ruPart.isNotEmpty) {
        final res = _translator.translateQueryTerms(
          ruPart.join(' '),
          sourceLang: 'ru',
          targetLang: 'en',
        );
        for (final t in res.translatedTerms) {
          if (enSeen.add(t)) enTerms.add(t);
        }
        appliedGlossary.addAll(res.glossaryTermsApplied);
      }
      if (enPart.isNotEmpty) {
        final res = _translator.translateQueryTerms(
          enPart.join(' '),
          sourceLang: 'en',
          targetLang: 'ru',
        );
        for (final t in res.translatedTerms) {
          if (ruSeen.add(t)) ruTerms.add(t);
        }
        appliedGlossary.addAll(res.glossaryTermsApplied);
      }
    }

    return _TranslatedQuery(
      englishQuery: enTerms.join(' '),
      russianQuery: ruTerms.join(' '),
      translatedTerms: lang == 'ru'
          ? List<String>.unmodifiable(enTerms)
          : List<String>.unmodifiable(ruTerms),
      appliedGlossaryTerms: List<String>.unmodifiable(appliedGlossary),
    );
  }

  PreparedQuery _classifyAndBuildPrepared({
    required String rawQuery,
    required _AnalyzedQuery analyzed,
    required _TranslatedQuery translated,
    required List<String> countries,
    required List<String> ipcCodes,
    required DateTime? dateFrom,
    required DateTime? dateTo,
    required int maxIpcPredictions,
    required int maxSynonymsPerTerm,
  }) {
    final tokens = analyzed.normalized.tokens;
    final conceptDirectStems = <Set<String>>[];
    final conceptSynonymStems = <Set<String>>[];
    final expandedSynonyms = <String>[];
    final expandedSeen = <String>{};

    for (final token in tokens) {
      final tokenLang =
          _languageDetector.containsCyrillic(token) ? 'ru' : 'en';
      final directStems = <String>{
        _lemmatizer.lemmatizeToken(token, languageHint: tokenLang),
      };
      final synonymStems = <String>{};

      // Monolingual synonyms for source token.
      for (final syn in _dictionary.getSynonyms(
        token,
        language: tokenLang,
        maxSynonyms: maxSynonymsPerTerm,
      )) {
        if (expandedSeen.add(syn.toLowerCase())) {
          expandedSynonyms.add(syn);
        }
        for (final sTok in _normalizer.tokenize(syn)) {
          synonymStems.add(
            _lemmatizer.lemmatizeToken(sTok, languageHint: tokenLang),
          );
        }
      }

      // Cross-lingual glossary translations for this token.
      final targetLang = tokenLang == 'ru' ? 'en' : 'ru';
      final entries = tokenLang == 'ru'
          ? _dictionary.lookupRu(token)
          : _dictionary.lookupEn(token);
      for (final entry in entries.take(2)) {
        final targetPhrase = tokenLang == 'ru' ? entry.en : entry.ru;
        for (final tTok in _normalizer.tokenize(targetPhrase)) {
          directStems.add(
            _lemmatizer.lemmatizeToken(tTok, languageHint: targetLang),
          );
          for (final tSyn in _dictionary.getSynonyms(
            tTok,
            language: targetLang,
            maxSynonyms: maxSynonymsPerTerm,
          )) {
            if (expandedSeen.add(tSyn.toLowerCase())) {
              expandedSynonyms.add(tSyn);
            }
            for (final sTok in _normalizer.tokenize(tSyn)) {
              synonymStems.add(
                _lemmatizer.lemmatizeToken(sTok, languageHint: targetLang),
              );
            }
          }
        }
      }

      for (final syn in translated.aiSynonyms) {
        final trimmed = syn.trim();
        if (trimmed.isNotEmpty && expandedSeen.add(trimmed.toLowerCase())) {
          expandedSynonyms.add(trimmed);
        }
      }

      conceptDirectStems.add(directStems);
      conceptSynonymStems.add(synonymStems);
    }

    // Align full-query translations (from FreeQueryTranslator / Gemini / local
    // multilingual terms) onto the query concepts so foreign-language patents
    // score symmetrically with source-language hits in BM25 ranking.
    if (conceptDirectStems.isNotEmpty) {
      final translationsByLang = <String, String>{
        ...translated.translatedQueriesByLang,
      };
      if (translated.englishQuery.trim().isNotEmpty) {
        translationsByLang.putIfAbsent('en', () => translated.englishQuery);
      }
      if (translated.russianQuery.trim().isNotEmpty) {
        translationsByLang.putIfAbsent('ru', () => translated.russianQuery);
      }

      for (final entry in translationsByLang.entries) {
        final lang = entry.key.trim().toLowerCase();
        if (lang.isEmpty || lang == analyzed.detectedLanguage) continue;
        final tTokens = _normalizer.tokenize(entry.value);
        if (tTokens.isEmpty) continue;
        final tStems = tTokens
            .map((tok) => _lemmatizer.lemmatizeToken(tok, languageHint: lang))
            .where((s) => s.isNotEmpty)
            .toList(growable: false);
        if (tStems.isEmpty) continue;

        if (conceptDirectStems.length == 1) {
          conceptDirectStems[0].addAll(tStems);
        } else if (tStems.length == conceptDirectStems.length) {
          for (var i = 0; i < conceptDirectStems.length; i++) {
            conceptDirectStems[i].add(tStems[i]);
          }
        } else if (tStems.length < conceptDirectStems.length) {
          for (final stemSet in conceptDirectStems) {
            stemSet.addAll(tStems);
          }
        } else {
          for (var j = 0; j < tStems.length; j++) {
            final bucket = (j * conceptDirectStems.length) ~/ tStems.length;
            conceptDirectStems[bucket].add(tStems[j]);
          }
        }
      }
    }

    final concepts = <QueryConcept>[
      for (var i = 0; i < tokens.length; i++)
        QueryConcept(
          sourceTerm: tokens[i],
          directStems: List<String>.unmodifiable(conceptDirectStems[i]),
          synonymStems: List<String>.unmodifiable(
            conceptSynonymStems[i].difference(conceptDirectStems[i]),
          ),
        ),
    ];

    final ipcText = <String>[
      translated.englishQuery,
      translated.russianQuery,
    ].where((s) => s.isNotEmpty).join(' ');
    final predictedIpcs = _ipcClassifier.classify(
      rawQuery,
      translatedQuery: ipcText,
      topK: maxIpcPredictions,
    );

    final mergedPredictedIpcs = <IpcPrediction>[...predictedIpcs];
    final predictedCodesSeen =
        mergedPredictedIpcs.map((p) => p.code.toUpperCase()).toSet();
    for (final aiCode in translated.aiIpcCodes) {
      final normCode = aiCode.trim().toUpperCase().replaceAll(' ', '');
      if (normCode.isNotEmpty && predictedCodesSeen.add(normCode)) {
        mergedPredictedIpcs.add(
          IpcPrediction(
            code: normCode,
            titleEn: normCode,
            titleRu: normCode,
            score: 0.85,
          ),
        );
      }
    }

    final mergedExplicitIpcs = <String>{
      ...ipcCodes.map((c) => c.trim().toUpperCase()).where((c) => c.isNotEmpty),
      ...analyzed.normalized.extractedIpcCodes,
    }.toList(growable: false);

    return PreparedQuery(
      originalQuery: rawQuery,
      detectedLanguage: analyzed.detectedLanguage,
      normalized: analyzed.normalized,
      lemmatizedTokens: analyzed.lemmatizedTokens,
      englishQuery: translated.englishQuery,
      russianQuery: translated.russianQuery,
      extractedPatentNumber: analyzed.normalized.extractedPatentNumber,
      exactPhrase: translated.exactPhrase,
      translatedQueriesByLang: translated.translatedQueriesByLang,
      translatedTerms: translated.translatedTerms,
      appliedGlossaryTerms: translated.appliedGlossaryTerms,
      expandedSynonyms: List<String>.unmodifiable(expandedSynonyms),
      concepts: List<QueryConcept>.unmodifiable(concepts),
      predictedIpcs: List<IpcPrediction>.unmodifiable(mergedPredictedIpcs),
      explicitIpcCodes: List<String>.unmodifiable(mergedExplicitIpcs),
      countries: List<String>.unmodifiable(countries),
      dateFrom: dateFrom,
      dateTo: dateTo,
    );
  }

  Stream<
      ({
        List<Patent> items,
        String? succeededProviderId,
        ProviderFailure? error,
        int completedPlans,
        int totalPlans,
        bool cancelled,
      })> _streamProviderPlans({
    required List<PatentProvider> providers,
    required List<ProviderQueryPlan> plans,
    CancellationToken? cancelToken,
  }) {
    final controller = StreamController<
        ({
          List<Patent> items,
          String? succeededProviderId,
          ProviderFailure? error,
          int completedPlans,
          int totalPlans,
          bool cancelled,
        })>();

    if (providers.isEmpty || plans.isEmpty) {
      unawaited(controller.close());
      return controller.stream;
    }

    final providerById = <String, PatentProvider>{
      for (final provider in providers) provider.id: provider,
    };
    final providerTokens = <String, CancellationToken>{};
    final parentListeners = <void Function()>[];
    for (final provider in providers) {
      final childToken = CancellationToken();
      providerTokens[provider.id] = childToken;
      if (cancelToken != null) {
        void listener() => childToken.cancel();
        parentListeners.add(listener);
        cancelToken.addListener(listener);
        if (cancelToken.isCancelled) {
          childToken.cancel();
        }
      }
    }
    final succeededInBatch = <String>{};
    final trippedProviders = <String>{};
    final total = plans.length;
    var completed = 0;

    final futures = plans.map((plan) async {
      final provider = providerById[plan.providerId];
      if (provider == null) {
        completed++;
        return;
      }
      final providerToken = providerTokens[provider.id]!;
      try {
        if (cancelToken?.isCancelled == true) {
          completed++;
          if (!controller.isClosed) {
            controller.add((
              items: const <Patent>[],
              succeededProviderId: null,
              error: null,
              completedPlans: completed,
              totalPlans: total,
              cancelled: true,
            ));
          }
          return;
        }
        if (providerToken.isCancelled) {
          completed++;
          if (!controller.isClosed) {
            controller.add((
              items: const <Patent>[],
              succeededProviderId: null,
              error: null,
              completedPlans: completed,
              totalPlans: total,
              cancelled: false,
            ));
          }
          return;
        }
        final result = await provider.search(
          plan.searchQuery,
          cancelToken: providerToken,
        );
        completed++;
        succeededInBatch.add(provider.id);
        if (!controller.isClosed) {
          controller.add((
            items: result.items,
            succeededProviderId: provider.id,
            error: null,
            completedPlans: completed,
            totalPlans: total,
            cancelled: cancelToken?.isCancelled == true,
          ));
        }
      } on ProviderCancelledException {
        completed++;
        if (!controller.isClosed) {
          controller.add((
            items: const <Patent>[],
            succeededProviderId: null,
            error: null,
            completedPlans: completed,
            totalPlans: total,
            cancelled: cancelToken?.isCancelled == true,
          ));
        }
      } catch (error, stackTrace) {
        completed++;
        final shouldTrip = !succeededInBatch.contains(provider.id) &&
            _isProviderUnavailableError(error);
        final isFirstTrip = shouldTrip && trippedProviders.add(provider.id);
        if (isFirstTrip) {
          providerToken.cancel();
        }
        final suppressDuplicate =
            shouldTrip && !isFirstTrip && trippedProviders.contains(provider.id);
        if (!suppressDuplicate) {
          _logger.warning(
            'Search tier ${plan.tier.name} (${plan.language ?? 'default'}) '
            'failed for ${provider.id}',
            error,
            stackTrace,
          );
        }
        if (!controller.isClosed) {
          controller.add((
            items: const <Patent>[],
            succeededProviderId: null,
            error: suppressDuplicate
                ? null
                : ProviderFailure(
                    providerId: provider.id,
                    error: error,
                    stackTrace: stackTrace,
                  ),
            completedPlans: completed,
            totalPlans: total,
            cancelled: cancelToken?.isCancelled == true,
          ));
        }
      }
    }).toList(growable: false);

    unawaited(
      Future.wait(futures).whenComplete(() {
        if (cancelToken != null) {
          for (final listener in parentListeners) {
            cancelToken.removeListener(listener);
          }
        }
        if (!controller.isClosed) {
          unawaited(controller.close());
        }
      }),
    );

    return controller.stream;
  }

  static bool _isProviderUnavailableError(Object error) {
    if (error is ProviderTimeoutException ||
        error is ProviderRateLimitException ||
        error is ProviderAuthException) {
      return true;
    }
    if (error is ProviderException) {
      final code = error.statusCode;
      return code == 429 || (code != null && code >= 500) || error.cause != null;
    }
    return false;
  }

  static List<Patent> _blendRerankScores(
    List<Patent> ranked,
    Map<String, AiRerankScore> rerankScores,
  ) {
    final blended = ranked.map((patent) {
      final aiScore = rerankScores[patent.id] ?? rerankScores[patent.number];
      if (aiScore == null) {
        return patent;
      }

      final localScore = patent.score ?? 0.0;
      final double combinedScore;
      if (localScore >= 98.0) {
        combinedScore = double.parse(
          math.max(localScore, aiScore.score).clamp(98.0, 100.0).toStringAsFixed(2),
        );
      } else {
        combinedScore = double.parse(
          (0.55 * localScore + 0.45 * aiScore.score)
              .clamp(0.0, 100.0)
              .toStringAsFixed(2),
        );
      }

      final existingExp = patent.scoreExplanation;
      final existingSummary = existingExp?.summary;
      final combinedSummary = aiScore.explanation.isNotEmpty
          ? (existingSummary != null && existingSummary.isNotEmpty
              ? '${aiScore.explanation} • $existingSummary'
              : aiScore.explanation)
          : existingSummary;

      final updatedExp = (existingExp ??
              ScoreExplanation(totalScore: combinedScore))
          .copyWith(
        totalScore: combinedScore,
        semanticContribution: aiScore.score,
        summary: combinedSummary,
      );

      return patent.copyWith(
        score: combinedScore,
        scoreExplanation: updatedExp,
      );
    }).toList(growable: false);

    blended.sort((a, b) {
      final cmp = (b.score ?? 0.0).compareTo(a.score ?? 0.0);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });

    return List<Patent>.unmodifiable(blended);
  }

  static String _stripOuterQuotes(String raw) {
    var trimmed = raw.trim();
    if (trimmed.length >= 2 &&
        ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
            (trimmed.startsWith('«') && trimmed.endsWith('»')))) {
      trimmed = trimmed.substring(1, trimmed.length - 1).trim();
    }
    return trimmed;
  }

  static void _throwIfCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }
  }
}

class _AnalyzedQuery {
  const _AnalyzedQuery({
    required this.normalized,
    required this.detectedLanguage,
    required this.lemmatizedTokens,
  });

  final NormalizedText normalized;
  final String detectedLanguage;
  final List<String> lemmatizedTokens;
}

class _TranslatedQuery {
  const _TranslatedQuery({
    required this.englishQuery,
    required this.russianQuery,
    this.exactPhrase,
    this.translatedQueriesByLang = const <String, String>{},
    required this.translatedTerms,
    required this.appliedGlossaryTerms,
    this.aiSynonyms = const <String>[],
    this.aiIpcCodes = const <String>[],
  });

  final String englishQuery;
  final String russianQuery;
  final String? exactPhrase;
  final Map<String, String> translatedQueriesByLang;
  final List<String> translatedTerms;
  final List<String> appliedGlossaryTerms;
  final List<String> aiSynonyms;
  final List<String> aiIpcCodes;
}
