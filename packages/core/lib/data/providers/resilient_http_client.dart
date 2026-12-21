import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../domain/interfaces/patent_provider.dart';
import '../../logging/app_logger.dart';
import 'provider_exceptions.dart';
import 'rate_limiter.dart';

/// Resilient HTTP client with rate limiting, timeouts, cancellation, and retries.
class ResilientHttpClient {
  ResilientHttpClient({
    http.Client? client,
    this.rateLimiter,
    this.timeout = const Duration(seconds: 20),
    this.maxRetries = 3,
    this.initialBackoff = const Duration(milliseconds: 500),
    this.maxBackoff = const Duration(seconds: 30),
    this.providerId,
    Future<void> Function(Duration delay)? sleep,
    double Function()? jitterRandom,
    DateTime Function()? now,
    AppLogger? logger,
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _sleep = sleep ?? Future<void>.delayed,
        _jitterRandom = jitterRandom ?? _defaultRandom.nextDouble,
        _now = now ?? (() => DateTime.now().toUtc()),
        _logger = logger ?? AppLogger('ResilientHttpClient') {
    if (maxRetries < 0) {
      throw ArgumentError.value(maxRetries, 'maxRetries', 'Must be >= 0');
    }
  }

  static final Random _defaultRandom = Random();

  final http.Client _client;
  final bool _ownsClient;
  final RateLimiter? rateLimiter;
  final Duration timeout;
  final int maxRetries;
  final Duration initialBackoff;
  final Duration maxBackoff;
  final String? providerId;
  final Future<void> Function(Duration delay) _sleep;
  final double Function() _jitterRandom;
  final DateTime Function() _now;
  final AppLogger _logger;

  Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    CancellationToken? cancelToken,
  }) {
    return sendRequest(
      'GET',
      url,
      headers: headers,
      cancelToken: cancelToken,
    );
  }

  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    CancellationToken? cancelToken,
  }) {
    return sendRequest(
      'POST',
      url,
      headers: headers,
      body: body,
      encoding: encoding,
      cancelToken: cancelToken,
    );
  }

  Future<http.Response> sendRequest(
    String method,
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    CancellationToken? cancelToken,
  }) async {
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      _checkCancelled(cancelToken);

      try {
        final response = await _executeSingle(
          method,
          url,
          headers: headers,
          body: body,
          encoding: encoding,
          cancelToken: cancelToken,
        );

        _checkCancelled(cancelToken);

        final retryAfter = _parseRetryAfter(response.headers);
        if (response.statusCode == 401 ||
            (response.statusCode == 403 && retryAfter == null)) {
          throw ProviderAuthException(
            'Authentication failed for $url',
            providerId: providerId,
            statusCode: response.statusCode,
          );
        }

        if (response.statusCode == 429 ||
            (response.statusCode == 403 && retryAfter != null)) {
          if (attempt < maxRetries) {
            final delay = _computeBackoff(attempt, retryAfter: retryAfter);
            _logger.warning(
              'Rate limited ($method $url, status ${response.statusCode}); '
              'retrying in ${delay.inMilliseconds}ms',
            );
            await _sleepWithCancellation(delay, cancelToken);
            continue;
          }
          throw ProviderRateLimitException(
            'Rate limit exceeded for $url',
            providerId: providerId,
            statusCode: response.statusCode,
            retryAfter: retryAfter,
          );
        }

        if (_isTransientStatus(response.statusCode)) {
          if (attempt < maxRetries) {
            final delay = _computeBackoff(attempt, retryAfter: retryAfter);
            _logger.warning(
              'Transient HTTP ${response.statusCode} for $method $url; '
              'retrying in ${delay.inMilliseconds}ms',
            );
            await _sleepWithCancellation(delay, cancelToken);
            continue;
          }
          throw ProviderException(
            'Server returned HTTP ${response.statusCode} for $url',
            providerId: providerId,
            statusCode: response.statusCode,
          );
        }

        return response;
      } on ProviderCancelledException {
        rethrow;
      } on ProviderAuthException {
        rethrow;
      } on ProviderRateLimitException {
        rethrow;
      } on TimeoutException catch (error, stackTrace) {
        _checkCancelled(cancelToken);
        if (attempt < maxRetries) {
          final delay = _computeBackoff(attempt);
          _logger.warning(
            'Request timeout for $method $url; retrying in ${delay.inMilliseconds}ms',
          );
          await _sleepWithCancellation(delay, cancelToken);
          continue;
        }
        throw ProviderTimeoutException(
          'Request timed out after ${timeout.inMilliseconds}ms for $url',
          providerId: providerId,
          timeout: timeout,
          cause: error,
          stackTrace: stackTrace,
        );
      } on ProviderException {
        rethrow;
      } catch (error, stackTrace) {
        _checkCancelled(cancelToken);
        if (attempt < maxRetries && _isRetryableError(error)) {
          final delay = _computeBackoff(attempt);
          _logger.warning(
            'Transport error for $method $url ($error); '
            'retrying in ${delay.inMilliseconds}ms',
          );
          await _sleepWithCancellation(delay, cancelToken);
          continue;
        }
        throw ProviderException(
          'HTTP request failed for $url: $error',
          providerId: providerId,
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    throw ProviderException(
      'Exhausted retries for $url',
      providerId: providerId,
    );
  }

  Future<http.Response> _executeSingle(
    String method,
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    CancellationToken? cancelToken,
  }) async {
    Future<http.Response> invoke() async {
      _checkCancelled(cancelToken);
      final request = http.Request(method, url);
      if (headers != null) {
        request.headers.addAll(headers);
      }
      if (encoding != null) {
        request.encoding = encoding;
      }
      if (body is String) {
        request.body = body;
      } else if (body is List<int>) {
        request.bodyBytes = body;
      } else if (body is Map<String, String>) {
        request.bodyFields = body;
      } else if (body != null) {
        throw ArgumentError.value(
          body,
          'body',
          'Unsupported body type ${body.runtimeType}',
        );
      }

      final streamed = await _client.send(request).timeout(timeout);
      return http.Response.fromStream(streamed).timeout(timeout);
    }

    final limiter = rateLimiter;
    if (limiter == null) {
      return invoke();
    }
    return limiter.run(invoke, cancelToken: cancelToken);
  }

  Future<void> _sleepWithCancellation(
    Duration delay,
    CancellationToken? cancelToken,
  ) async {
    _checkCancelled(cancelToken);
    if (delay > Duration.zero) {
      await _sleep(delay);
    }
    _checkCancelled(cancelToken);
  }

  Duration _computeBackoff(int attempt, {Duration? retryAfter}) {
    final exponent = 1 << attempt.clamp(0, 15);
    final baseMs = initialBackoff.inMilliseconds * exponent;
    final jitterFactor = 0.8 + (_jitterRandom().clamp(0.0, 1.0) * 0.4);
    var delayMs = (baseMs * jitterFactor).round();
    if (delayMs > maxBackoff.inMilliseconds) {
      delayMs = maxBackoff.inMilliseconds;
    }
    if (retryAfter != null && retryAfter.inMilliseconds > delayMs) {
      delayMs = retryAfter.inMilliseconds;
    }
    return Duration(milliseconds: delayMs < 0 ? 0 : delayMs);
  }

  Duration? _parseRetryAfter(Map<String, String> headers) {
    String? raw;
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'retry-after') {
        raw = entry.value.trim();
        break;
      }
    }
    if (raw == null || raw.isEmpty) {
      return null;
    }

    final seconds = int.tryParse(raw);
    if (seconds != null) {
      return Duration(seconds: seconds < 0 ? 0 : seconds);
    }

    try {
      final target = HttpDate.parse(raw).toUtc();
      final diff = target.difference(_now().toUtc());
      return diff.isNegative ? Duration.zero : diff;
    } on FormatException {
      return null;
    }
  }

  bool _isTransientStatus(int statusCode) {
    return statusCode == 408 ||
        statusCode == 500 ||
        statusCode == 502 ||
        statusCode == 503 ||
        statusCode == 504;
  }

  bool _isRetryableError(Object error) {
    return error is http.ClientException ||
        error is SocketException ||
        error is HttpException ||
        error is TimeoutException;
  }

  void _checkCancelled(CancellationToken? cancelToken) {
    if (cancelToken?.isCancelled == true) {
      throw ProviderCancelledException.forProvider(providerId: providerId);
    }
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
