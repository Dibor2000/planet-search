import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

import 'app_logger.dart';

/// Size-based rotating file logger writing structured UTC log lines.
///
/// Writes lines formatted by [AppLogger.formatRecord] (`[ISO8601] [LEVEL] [logger] message`)
/// to [activeLogFile] and rotates `.log` -> `.log.1` -> `.log.2` -> ... ->
/// `.log.<maxBackups>` whenever adding an entry would exceed [maxFileSizeBytes].
class RotatingFileLogger {
  RotatingFileLogger({
    required Directory logDirectory,
    this.baseFileName = 'patent_search.log',
    this.maxFileSizeBytes = 5 * 1024 * 1024,
    this.maxBackups = 3,
  }) : _logDirectory = logDirectory {
    if (baseFileName.trim().isEmpty) {
      throw ArgumentError.value(
        baseFileName,
        'baseFileName',
        'Base file name must not be empty.',
      );
    }
    if (maxFileSizeBytes <= 0) {
      throw ArgumentError.value(
        maxFileSizeBytes,
        'maxFileSizeBytes',
        'Must be greater than 0.',
      );
    }
    if (maxBackups < 0) {
      throw ArgumentError.value(
        maxBackups,
        'maxBackups',
        'Must be greater than or equal to 0.',
      );
    }
  }

  final Directory _logDirectory;
  final String baseFileName;
  final int maxFileSizeBytes;
  final int maxBackups;

  RandomAccessFile? _raf;
  int _currentSizeBytes = 0;
  bool _closed = false;

  /// Directory where the active log file and rotated backups are stored.
  Directory get logDirectory => _logDirectory;

  /// Whether [close] has been called.
  bool get isClosed => _closed;

  /// Active log file (`<logDirectory>/<baseFileName>`).
  File get activeLogFile => File(_joinPath(_logDirectory.path, baseFileName));

  /// Existing backup files ordered from newest (`.1`) to oldest (`.maxBackups`).
  List<File> get existingBackupFiles {
    final files = <File>[];
    for (var i = 1; i <= maxBackups; i++) {
      final candidate = _backupFile(i);
      if (candidate.existsSync()) {
        files.add(candidate);
      }
    }
    return files;
  }

  /// Attaches this rotating file logger to [AppLogger] so all `package:logging`
  /// records at or above [level] are written to the rotating log files.
  void attachToAppLogger({
    Level level = Level.INFO,
    bool alsoWriteToStdout = false,
  }) {
    if (_closed) {
      throw StateError('Cannot attach a closed RotatingFileLogger.');
    }
    AppLogger.init(
      level: level,
      sink: (line) {
        writeLine(line);
        if (alsoWriteToStdout) {
          stdout.writeln(line);
        }
      },
    );
  }

  /// Formats [record] with [AppLogger.formatRecord] and writes it to the log.
  void writeRecord(LogRecord record) {
    writeLine(AppLogger.formatRecord(record));
  }

  /// Creates and writes a structured log entry without needing a [Logger] instance.
  void log(
    Level level,
    String loggerName,
    Object? message, [
    Object? error,
    StackTrace? stackTrace,
  ]) {
    final record = LogRecord(
      level,
      message?.toString() ?? 'null',
      loggerName,
      error,
      stackTrace,
    );
    writeRecord(record);
  }

  /// Writes a single pre-formatted log line, rotating files if needed.
  void writeLine(String line) {
    if (_closed) return;
    _ensureOpen();

    final normalized = line.endsWith('\n') ? line : '$line\n';
    final bytes = utf8.encode(normalized);

    if (_currentSizeBytes > 0 &&
        _currentSizeBytes + bytes.length > maxFileSizeBytes) {
      _rotate();
    }

    _raf!.writeFromSync(bytes);
    _currentSizeBytes += bytes.length;

    if (_currentSizeBytes > maxFileSizeBytes) {
      _rotate();
    }
  }

  /// Flushes buffered OS writes for the active log file.
  Future<void> flush() async {
    if (_closed) return;
    _raf?.flushSync();
  }

  /// Flushes and closes the underlying file handle. Safe to call multiple times.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final raf = _raf;
    _raf = null;
    if (raf != null) {
      try {
        raf.flushSync();
      } finally {
        raf.closeSync();
      }
    }
  }

  void _ensureOpen() {
    if (_raf != null) return;
    if (!_logDirectory.existsSync()) {
      _logDirectory.createSync(recursive: true);
    }
    final file = activeLogFile;
    _currentSizeBytes = file.existsSync() ? file.lengthSync() : 0;
    _raf = file.openSync(mode: FileMode.append);
  }

  void _rotate() {
    _raf?.flushSync();
    _raf?.closeSync();
    _raf = null;

    final file = activeLogFile;
    if (maxBackups == 0) {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } else {
      final oldest = _backupFile(maxBackups);
      if (oldest.existsSync()) {
        oldest.deleteSync();
      }

      for (var index = maxBackups - 1; index >= 1; index--) {
        final src = _backupFile(index);
        if (!src.existsSync()) continue;
        final dst = _backupFile(index + 1);
        if (dst.existsSync()) {
          dst.deleteSync();
        }
        src.renameSync(dst.path);
      }

      if (file.existsSync()) {
        final firstBackup = _backupFile(1);
        if (firstBackup.existsSync()) {
          firstBackup.deleteSync();
        }
        file.renameSync(firstBackup.path);
      }
    }

    _currentSizeBytes = 0;
    _raf = file.openSync(mode: FileMode.append);
  }

  File _backupFile(int index) {
    return File(_joinPath(_logDirectory.path, '$baseFileName.$index'));
  }

  static String _joinPath(String dirPath, String fileName) {
    final sep = Platform.pathSeparator;
    if (dirPath.endsWith(sep) || dirPath.endsWith('/')) {
      return '$dirPath$fileName';
    }
    return '$dirPath$sep$fileName';
  }
}
