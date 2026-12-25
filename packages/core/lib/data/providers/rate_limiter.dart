import 'dart:async';
import 'dart:collection';

import '../../domain/interfaces/patent_provider.dart';
import 'provider_exceptions.dart';

class _RateLimiterWaiter {
  _RateLimiterWaiter(this.completer, this.cancelToken);

  final Completer<void> completer;
  final CancellationToken? cancelToken;
}

/// Async sliding-window rate limiter and concurrency semaphore.
class RateLimiter {
  RateLimiter({
    required this.maxRequests,
    required this.perDuration,
    this.maxConcurrent = 4,
    this.providerId,
    DateTime Function()? now,
  }) : _now = now ?? (() => DateTime.now().toUtc()) {
    if (maxRequests <= 0) {
      throw ArgumentError.value(maxRequests, 'maxRequests', 'Must be positive');
    }
    if (perDuration.isNegative) {
      throw ArgumentError.value(
        perDuration,
        'perDuration',
        'Must not be negative',
      );
    }
    if (maxConcurrent <= 0) {
      throw ArgumentError.value(
        maxConcurrent,
        'maxConcurrent',
        'Must be positive',
      );
    }
  }

  final int maxRequests;
  final Duration perDuration;
  final int maxConcurrent;
  final String? providerId;
  final DateTime Function() _now;

  final ListQueue<DateTime> _timestamps = ListQueue<DateTime>();
  final ListQueue<_RateLimiterWaiter> _waiters = ListQueue<_RateLimiterWaiter>();
  int _activeCount = 0;
  DateTime? _minClock;
  Timer? _timer;
  bool _disposed = false;

  int get activeCount => _activeCount;
  int get pendingCount => _waiters.length;

  /// Runs [action] once both concurrency and sliding-window slots are available.
  Future<T> run<T>(
    Future<T> Function() action, {
    CancellationToken? cancelToken,
  }) async {
    await acquire(cancelToken: cancelToken);
    try {
      if (cancelToken?.isCancelled == true) {
        throw ProviderCancelledException.forProvider(providerId: providerId);
      }
      return await action();
    } finally {
      release();
    }
  }

  /// Acquires an execution slot, waiting in FIFO order if limits are reached.
  Future<void> acquire({CancellationToken? cancelToken}) async {
    if (_disposed) {
      throw StateError('RateLimiter has been disposed');
    }
    if (cancelToken?.isCancelled == true) {
      throw ProviderCancelledException.forProvider(providerId: providerId);
    }

    final waiter = _RateLimiterWaiter(Completer<void>(), cancelToken);
    _waiters.addLast(waiter);

    void Function()? onCancel;
    if (cancelToken != null) {
      onCancel = () {
        if (!waiter.completer.isCompleted) {
          _waiters.remove(waiter);
          waiter.completer.completeError(
            ProviderCancelledException.forProvider(providerId: providerId),
          );
        }
      };
      cancelToken.addListener(onCancel);
    }

    _pump();
    try {
      await waiter.completer.future;
    } finally {
      if (onCancel != null) {
        cancelToken?.removeListener(onCancel);
      }
    }

    if (cancelToken?.isCancelled == true) {
      release();
      throw ProviderCancelledException.forProvider(providerId: providerId);
    }
  }

  /// Releases a previously acquired concurrency slot.
  void release() {
    if (_activeCount > 0) {
      _activeCount--;
    }
    _pump();
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    while (_waiters.isNotEmpty) {
      final waiter = _waiters.removeFirst();
      if (!waiter.completer.isCompleted) {
        waiter.completer.completeError(
          ProviderCancelledException.forProvider(
            message: 'RateLimiter disposed',
            providerId: providerId,
          ),
        );
      }
    }
  }

  void _pump() {
    if (_disposed) {
      return;
    }

    final rawNow = _now().toUtc();
    final current =
        (_minClock != null && _minClock!.isAfter(rawNow)) ? _minClock! : rawNow;
    _pruneExpired(current);

    while (_waiters.isNotEmpty) {
      final head = _waiters.first;
      if (head.cancelToken?.isCancelled == true) {
        _waiters.removeFirst();
        if (!head.completer.isCompleted) {
          head.completer.completeError(
            ProviderCancelledException.forProvider(providerId: providerId),
          );
        }
        continue;
      }

      if (_activeCount >= maxConcurrent) {
        break;
      }

      if (perDuration > Duration.zero && _timestamps.length >= maxRequests) {
        final oldest = _timestamps.first;
        final unlockAt = oldest.add(perDuration);
        final waitDuration = unlockAt.difference(current);
        if (waitDuration > Duration.zero) {
          _scheduleWakeup(waitDuration, current);
          break;
        }
        _timestamps.removeFirst();
      }

      _waiters.removeFirst();
      _activeCount++;
      if (perDuration > Duration.zero) {
        _timestamps.addLast(current);
      }
      if (!head.completer.isCompleted) {
        head.completer.complete();
      }
    }
  }

  void _pruneExpired(DateTime current) {
    if (perDuration <= Duration.zero) {
      _timestamps.clear();
      return;
    }
    final cutoff = current.subtract(perDuration);
    while (_timestamps.isNotEmpty && !_timestamps.first.isAfter(cutoff)) {
      _timestamps.removeFirst();
    }
  }

  void _scheduleWakeup(Duration delay, DateTime scheduledAt) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      _timer = null;
      final wakeupTime = scheduledAt.add(delay);
      if (_minClock == null || wakeupTime.isAfter(_minClock!)) {
        _minClock = wakeupTime;
      }
      _pump();
    });
  }
}
