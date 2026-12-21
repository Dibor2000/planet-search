import 'dart:io';

import 'package:patent_search_core/patent_search_core.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('rotating_logger_test_');
  });

  tearDown(() async {
    AppLogger.init(sink: (_) {});
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('RotatingFileLogger', () {
    test('writes structured timestamped lines via attachToAppLogger', () async {
      final logger = RotatingFileLogger(
        logDirectory: tempDir,
        baseFileName: 'app.log',
        maxFileSizeBytes: 4096,
        maxBackups: 2,
      );
      logger.attachToAppLogger(level: Level.FINE);

      final appLog = AppLogger('search.engine');
      appLog.info('Indexed 42 patents');
      appLog.warning('Slow upstream response');

      // Allow the broadcast stream listener to deliver records.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await logger.close();

      expect(logger.activeLogFile.existsSync(), isTrue);
      final lines = logger.activeLogFile.readAsLinesSync();
      expect(lines, hasLength(2));
      expect(
        lines[0],
        matches(
          r'^\[\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}.*Z\] \[INFO\] \[search\.engine\] Indexed 42 patents$',
        ),
      );
      expect(
        lines[1],
        matches(
          r'^\[\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}.*Z\] \[WARNING\] \[search\.engine\] Slow upstream response$',
        ),
      );
    });

    test('rotates backups and caps backup count at maxBackups', () async {
      // Each structured line is ~65-75 bytes; maxFileSizeBytes=160 fits ~2 lines per file.
      final logger = RotatingFileLogger(
        logDirectory: tempDir,
        baseFileName: 'patent_search.log',
        maxFileSizeBytes: 160,
        maxBackups: 3,
      );

      const totalEntries = 14;
      for (var i = 1; i <= totalEntries; i++) {
        logger.log(
          Level.INFO,
          'ops',
          'entry-${i.toString().padLeft(2, '0')}',
        );
      }
      await logger.close();

      final active = File('${tempDir.path}${Platform.pathSeparator}patent_search.log');
      final backup1 = File('${active.path}.1');
      final backup2 = File('${active.path}.2');
      final backup3 = File('${active.path}.3');
      final backup4 = File('${active.path}.4');

      expect(active.existsSync(), isTrue);
      expect(backup1.existsSync(), isTrue);
      expect(backup2.existsSync(), isTrue);
      expect(backup3.existsSync(), isTrue);
      expect(backup4.existsSync(), isFalse);
      expect(logger.existingBackupFiles, hasLength(3));

      // Verify newest-to-oldest ordering across active and backup files.
      final activeContent = active.readAsStringSync();
      final b1Content = backup1.readAsStringSync();
      final b2Content = backup2.readAsStringSync();
      final b3Content = backup3.readAsStringSync();

      expect(activeContent, contains('entry-14'));
      expect(b3Content, isNotEmpty);

      // All retained entries must remain intact and in chronological order from .3 -> .2 -> .1 -> active.
      final combinedLines = <String>[
        ...backup3.readAsLinesSync(),
        ...backup2.readAsLinesSync(),
        ...backup1.readAsLinesSync(),
        ...active.readAsLinesSync(),
      ];
      expect(combinedLines.length, greaterThanOrEqualTo(4));
      for (var i = 0; i < combinedLines.length; i++) {
        expect(combinedLines[i], contains('[INFO] [ops] entry-'));
      }

      // Oldest dropped entries must not appear in newer files; newest must be in active.
      expect(b1Content, isNot(contains('entry-14')));
      expect(b2Content, isNot(contains('entry-14')));
      expect(b3Content, isNot(contains('entry-14')));

      // Verify sequential entry numbers across retained files without gaps inside retained range.
      final retainedIds = combinedLines
          .map((line) => int.parse(RegExp(r'entry-(\d+)').firstMatch(line)!.group(1)!))
          .toList();
      for (var i = 1; i < retainedIds.length; i++) {
        expect(retainedIds[i], equals(retainedIds[i - 1] + 1));
      }
      expect(retainedIds.last, equals(totalEntries));
    });

    test('supports maxBackups = 0 and idempotent close', () async {
      final logger = RotatingFileLogger(
        logDirectory: tempDir,
        baseFileName: 'single.log',
        maxFileSizeBytes: 80,
        maxBackups: 0,
      );

      for (var i = 1; i <= 5; i++) {
        logger.log(Level.INFO, 'core', 'line-$i-with-padding-for-rotation');
      }
      await logger.close();
      await logger.close();

      expect(logger.isClosed, isTrue);
      expect(logger.existingBackupFiles, isEmpty);
      expect(
        File('${tempDir.path}${Platform.pathSeparator}single.log.1').existsSync(),
        isFalse,
      );
      expect(logger.activeLogFile.existsSync(), isTrue);
    });
  });
}
