import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

/// Application logger wrapping `package:logging` with formatted UTC timestamps.
class AppLogger {
  AppLogger(String name) : _logger = Logger(name);

  final Logger _logger;

  static StreamSubscription<LogRecord>? _subscription;

  /// Underlying `package:logging` logger.
  Logger get logger => _logger;

  /// Configures root logging level and output [sink] (defaults to stdout).
  static void init({
    Level level = Level.INFO,
    void Function(String line)? sink,
  }) {
    Logger.root.level = level;
    unawaited(_subscription?.cancel());
    final writeLine = sink ?? stdout.writeln;
    _subscription = Logger.root.onRecord.listen((record) {
      writeLine(formatRecord(record));
    });
  }

  /// Formats a [LogRecord] with UTC ISO-8601 timestamp, level, logger name, and error/stack trace.
  static String formatRecord(LogRecord record) {
    final buffer = StringBuffer()
      ..write('[')
      ..write(record.time.toUtc().toIso8601String())
      ..write('] [')
      ..write(record.level.name)
      ..write('] [')
      ..write(record.loggerName)
      ..write('] ')
      ..write(record.message);

    if (record.error != null) {
      buffer
        ..write(' | error: ')
        ..write(record.error);
    }
    if (record.stackTrace != null) {
      buffer
        ..write('\n')
        ..write(record.stackTrace);
    }
    return buffer.toString();
  }

  void fine(Object? message, [Object? error, StackTrace? stackTrace]) {
    _logger.fine(message, error, stackTrace);
  }

  void info(Object? message, [Object? error, StackTrace? stackTrace]) {
    _logger.info(message, error, stackTrace);
  }

  void warning(Object? message, [Object? error, StackTrace? stackTrace]) {
    _logger.warning(message, error, stackTrace);
  }

  void severe(Object? message, [Object? error, StackTrace? stackTrace]) {
    _logger.severe(message, error, stackTrace);
  }
}
