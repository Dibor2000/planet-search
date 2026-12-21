import 'package:meta/meta.dart';

import '../models/patent.dart';

/// Execution modes supported by the AI layer.
enum AiMode {
  local,
  byok,
  subscription,
}

/// Supported AI task kinds.
enum AiTaskType {
  expandQuery,
  summarize,
  compareClaims,
  classify,
  custom,
}

/// Input specification for an [AiProvider] invocation.
@immutable
class AiTask {
  const AiTask({
    required this.type,
    required this.input,
    this.sourceLang,
    this.targetLang,
    this.patent,
    this.priorArt,
    this.context = const <String, Object?>{},
  });

  final AiTaskType type;
  final String input;
  final String? sourceLang;
  final String? targetLang;
  final Patent? patent;
  final Patent? priorArt;
  final Map<String, Object?> context;
}

/// Output produced by an [AiProvider] execution.
@immutable
class AiResult {
  const AiResult({
    required this.mode,
    required this.output,
    this.structuredData = const <String, Object?>{},
    this.tokensUsed,
    this.latencyMs,
  });

  final AiMode mode;
  final String output;
  final Map<String, Object?> structuredData;
  final int? tokensUsed;
  final int? latencyMs;
}

/// Contract for local, BYOK, and managed cloud AI backends.
abstract interface class AiProvider {
  AiMode get mode;

  Future<bool> isAvailable();

  Future<AiResult> execute(AiTask task);
}
