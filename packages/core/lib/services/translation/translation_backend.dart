import '../../domain/interfaces/patent_provider.dart';

/// Exception thrown when an asynchronous translation or pack download operation
/// is aborted via a [CancellationToken].
class TranslationCancelledException implements Exception {
  const TranslationCancelledException([this.message = 'Operation cancelled.']);

  final String message;

  @override
  String toString() => 'TranslationCancelledException: $message';
}

/// Translation-specific helpers on [CancellationToken].
extension CancellationTokenTranslationX on CancellationToken {
  /// Throws [TranslationCancelledException] if cancellation has been requested.
  void throwIfCancelled() {
    if (isCancelled) {
      throw const TranslationCancelledException();
    }
  }
}

/// Low-level sequence-to-sequence translation backend contract (e.g. CTranslate2 FFI).
abstract interface class TranslationBackend {
  /// Stable identifier for this backend (used in translation cache keys).
  String get backendId;

  /// Returns `true` if this backend and a verified language pack are ready for
  /// [sourceLang] -> [targetLang]. Must never throw when native binaries or
  /// language packs are absent.
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  });

  /// Translates a batch of preprocessed sentences in a single backend pass.
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  });

  /// Releases native handles or worker isolates owned by this backend.
  Future<void> dispose();
}
