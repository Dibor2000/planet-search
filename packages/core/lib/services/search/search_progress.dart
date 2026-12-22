import 'package:meta/meta.dart';

import '../../data/providers/federated_patent_search.dart';
import '../../domain/models/patent.dart';
import 'ipc_classifier.dart';
import 'provider_query_builder.dart';
import 'text_normalizer.dart';

/// Pipeline stages emitted during [QueryPreparationService.executeSearch].
enum SearchStage {
  preparing,
  translating,
  classifying,
  buildingQueries,
  searchingExact,
  searchingExpanded,
  deduplicating,
  ranking,
  completed,
  failed,
  cancelled,
}

/// Concept-level query representation pairing direct stems (original +
/// translated) with lower-weight synonym stems for BM25 ranking.
@immutable
class QueryConcept {
  const QueryConcept({
    required this.sourceTerm,
    required this.directStems,
    this.synonymStems = const <String>[],
  });

  final String sourceTerm;
  final List<String> directStems;
  final List<String> synonymStems;
}

/// Result of local query analysis, normalization, translation, and IPC classification.
@immutable
class PreparedQuery {
  const PreparedQuery({
    required this.originalQuery,
    required this.detectedLanguage,
    required this.normalized,
    required this.lemmatizedTokens,
    required this.englishQuery,
    required this.russianQuery,
    this.extractedPatentNumber,
    this.exactPhrase,
    this.translatedQueriesByLang = const <String, String>{},
    this.translatedTerms = const <String>[],
    this.appliedGlossaryTerms = const <String>[],
    this.expandedSynonyms = const <String>[],
    this.concepts = const <QueryConcept>[],
    this.predictedIpcs = const <IpcPrediction>[],
    this.explicitIpcCodes = const <String>[],
    this.countries = const <String>[],
    this.dateFrom,
    this.dateTo,
  });

  final String originalQuery;
  final String detectedLanguage;
  final NormalizedText normalized;
  final List<String> lemmatizedTokens;
  final String englishQuery;
  final String russianQuery;
  final String? extractedPatentNumber;
  final String? exactPhrase;
  final Map<String, String> translatedQueriesByLang;
  final List<String> translatedTerms;
  final List<String> appliedGlossaryTerms;
  final List<String> expandedSynonyms;
  final List<QueryConcept> concepts;
  final List<IpcPrediction> predictedIpcs;
  final List<String> explicitIpcCodes;
  final List<String> countries;
  final DateTime? dateFrom;
  final DateTime? dateTo;
}

/// Final aggregated, deduplicated, and ranked search result.
@immutable
class ExecutedSearchResult {
  const ExecutedSearchResult({
    required this.preparedQuery,
    required this.items,
    required this.totalRawHits,
    required this.deduplicatedCount,
    required this.tiersExecuted,
    required this.queryPlans,
    required this.elapsed,
    this.succeededProviders = const <String>[],
    this.providerErrors = const <ProviderFailure>[],
  });

  final PreparedQuery preparedQuery;
  final List<Patent> items;
  final int totalRawHits;
  final int deduplicatedCount;
  final List<SearchTier> tiersExecuted;
  final List<ProviderQueryPlan> queryPlans;
  final Duration elapsed;
  final List<String> succeededProviders;
  final List<ProviderFailure> providerErrors;

  bool get usedExpandedTier => tiersExecuted.contains(SearchTier.expanded);
  bool get hasErrors => providerErrors.isNotEmpty;
  bool get isPartial => hasErrors && succeededProviders.isNotEmpty;
}

/// Progress event streamed by [QueryPreparationService.executeSearch].
@immutable
class SearchProgress {
  const SearchProgress({
    required this.stage,
    required this.progress,
    required this.message,
    this.preparedQuery,
    this.activeTier,
    this.queryPlans = const <ProviderQueryPlan>[],
    this.result,
    this.partialResult,
    this.error,
  });

  final SearchStage stage;

  /// Fractional progress from `0.0` to `1.0`.
  final double progress;
  final String message;
  final PreparedQuery? preparedQuery;
  final SearchTier? activeTier;
  final List<ProviderQueryPlan> queryPlans;
  final ExecutedSearchResult? result;
  final ExecutedSearchResult? partialResult;
  final Object? error;
}
