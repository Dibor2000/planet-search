import 'package:meta/meta.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';

/// Failure record captured when one provider fails during a federated search.
@immutable
class ProviderFailure {
  const ProviderFailure({
    required this.providerId,
    required this.error,
    this.stackTrace,
  });

  final String providerId;
  final Object error;
  final StackTrace? stackTrace;

  @override
  String toString() => 'ProviderFailure($providerId: $error)';
}

/// Aggregated search response returned by [FederatedSearchService].
@immutable
class FederatedSearchResult {
  const FederatedSearchResult({
    required this.items,
    required this.totalCount,
    this.providerErrors = const <ProviderFailure>[],
    this.succeededProviders = const <String>[],
  });

  final List<Patent> items;
  final int totalCount;
  final List<ProviderFailure> providerErrors;
  final List<String> succeededProviders;

  bool get hasErrors => providerErrors.isNotEmpty;
  bool get isPartial => hasErrors && succeededProviders.isNotEmpty;
}

/// Executes searches concurrently across multiple [PatentProvider]s, propagating
/// [CancellationToken] and returning partial results when individual providers fail.
class FederatedSearchService {
  FederatedSearchService(
    List<PatentProvider> providers, {
    this.deduplicateByNumber = true,
    AppLogger? logger,
  })  : providers = List<PatentProvider>.unmodifiable(providers),
        _logger = logger ?? AppLogger('FederatedSearchService');

  final List<PatentProvider> providers;
  final bool deduplicateByNumber;
  final AppLogger _logger;

  /// Searches all active providers concurrently and merges their responses.
  Future<FederatedSearchResult> search(
    SearchQuery query, {
    CancellationToken? cancelToken,
    List<String>? providerIds,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }

    final selected = providers.where((provider) {
      if (!provider.capabilities.supportsSearch) return false;
      if (providerIds != null && !providerIds.contains(provider.id)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    if (selected.isEmpty) {
      return const FederatedSearchResult(
        items: <Patent>[],
        totalCount: 0,
      );
    }

    final succeeded = <String>[];
    final errors = <ProviderFailure>[];
    final rawItems = <Patent>[];
    var totalCount = 0;

    await Future.wait(
      selected.map((provider) async {
        try {
          final result = await provider.search(query, cancelToken: cancelToken);
          succeeded.add(provider.id);
          rawItems.addAll(result.items);
          totalCount += result.totalCount;
        } on ProviderCancelledException {
          rethrow;
        } catch (error, stackTrace) {
          _logger.warning(
            'Federated search provider ${provider.id} failed',
            error,
            stackTrace,
          );
          errors.add(
            ProviderFailure(
              providerId: provider.id,
              error: error,
              stackTrace: stackTrace,
            ),
          );
        }
      }),
    );

    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }

    final mergedItems = deduplicateByNumber
        ? _deduplicate(rawItems)
        : List<Patent>.unmodifiable(rawItems);

    return FederatedSearchResult(
      items: mergedItems,
      totalCount: totalCount,
      providerErrors: List<ProviderFailure>.unmodifiable(errors),
      succeededProviders: List<String>.unmodifiable(succeeded),
    );
  }

  /// Fetches patent details from the first matching provider that returns a document.
  Future<Patent?> getDetails(
    String publicationNumber, {
    CancellationToken? cancelToken,
    List<String>? providerIds,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const ProviderCancelledException();
    }

    final selected = providers.where((provider) {
      if (!provider.capabilities.supportsDetails) return false;
      if (providerIds != null && !providerIds.contains(provider.id)) {
        return false;
      }
      return true;
    });

    for (final provider in selected) {
      if (cancelToken?.isCancelled == true) {
        throw const ProviderCancelledException();
      }
      try {
        final patent = await provider.getDetails(
          publicationNumber,
          cancelToken: cancelToken,
        );
        if (patent != null) {
          return patent;
        }
      } on ProviderCancelledException {
        rethrow;
      } catch (error, stackTrace) {
        _logger.warning(
          'Federated details lookup failed on ${provider.id}',
          error,
          stackTrace,
        );
      }
    }
    return null;
  }

  static List<Patent> _deduplicate(List<Patent> items) {
    final seen = <String>{};
    final result = <Patent>[];
    for (final item in items) {
      final key =
          item.number.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_/]+'), '');
      if (seen.add(key)) {
        result.add(item);
      }
    }
    return List<Patent>.unmodifiable(result);
  }
}
