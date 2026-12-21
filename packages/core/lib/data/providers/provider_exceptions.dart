/// Base exception thrown by patent provider implementations and HTTP helpers.
class ProviderException implements Exception {
  const ProviderException(
    this.message, {
    this.providerId,
    this.statusCode,
    this.cause,
    this.stackTrace,
  });

  final String message;
  final String? providerId;
  final int? statusCode;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() {
    final buffer = StringBuffer('$runtimeType');
    if (providerId != null) {
      buffer.write('[$providerId]');
    }
    if (statusCode != null) {
      buffer.write(' (HTTP $statusCode)');
    }
    buffer.write(': $message');
    return buffer.toString();
  }
}

/// Thrown when an upstream provider enforces rate limiting or quota throttling.
class ProviderRateLimitException extends ProviderException {
  const ProviderRateLimitException(
    super.message, {
    super.providerId,
    super.statusCode = 429,
    this.retryAfter,
    super.cause,
    super.stackTrace,
  });

  final Duration? retryAfter;
}

/// Thrown when authentication or API key authorization fails.
class ProviderAuthException extends ProviderException {
  const ProviderAuthException(
    super.message, {
    super.providerId,
    super.statusCode,
    super.cause,
    super.stackTrace,
  });
}

/// Thrown when a provider request exceeds its configured timeout.
class ProviderTimeoutException extends ProviderException {
  const ProviderTimeoutException(
    super.message, {
    super.providerId,
    this.timeout,
    super.cause,
    super.stackTrace,
  });

  final Duration? timeout;
}

/// Thrown when a provider operation is cancelled via `CancellationToken`.
class ProviderCancelledException extends ProviderException {
  const ProviderCancelledException([
    super.message = 'Operation cancelled',
  ]) : super();

  const ProviderCancelledException.forProvider({
    String message = 'Operation cancelled',
    super.providerId,
  }) : super(message);
}
