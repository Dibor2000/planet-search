import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'app/error_boundary.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final supportDir = await getApplicationSupportDirectory();
    final logDir = Directory(p.join(supportDir.path, 'logs'));
    final fileLogger = RotatingFileLogger(
      logDirectory: logDir,
      baseFileName: 'patent_search.log',
      maxFileSizeBytes: 5 * 1024 * 1024,
      maxBackups: 3,
    );
    fileLogger.attachToAppLogger(alsoWriteToStdout: kDebugMode);
  } catch (error, stackTrace) {
    AppLogger.init();
    AppLogger('main').warning(
      'Failed to initialize RotatingFileLogger; using stdout logging.',
      error,
      stackTrace,
    );
  }

  AppErrorBoundary.installGlobalHooks();

  runApp(
    const ProviderScope(
      child: PatentSearchApp(),
    ),
  );
}
