import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/ai_provider.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import '../providers/provider_exceptions.dart';
import '../providers/resilient_http_client.dart';

/// Structured query refinement and multilingual translation returned by Gemini.
@immutable
class GeminiQueryRefinement {
  const GeminiQueryRefinement({
    this.exactPhrase,
    this.translations = const <String, String>{},
    this.ipcCodes = const <String>[],
    this.synonyms = const <String>[],
  });

  final String? exactPhrase;
  final Map<String, String> translations;
  final List<String> ipcCodes;
  final List<String> synonyms;
}

/// Candidate patent relevance score and explanation returned by Gemini reranking.
@immutable
class GeminiRerankScore {
  const GeminiRerankScore({
    required this.patentId,
    required this.score,
    required this.explanation,
  });

  final String patentId;
  final double score;
  final String explanation;
}

/// Google Gemini BYOK AI provider using the `generateContent` REST endpoint
/// over [ResilientHttpClient].
///
/// Search-time helper methods ([refineAndTranslateQuery], [rerankPatents])
/// never throw on HTTP, network, safety-block, or JSON errors and instead return
/// `null` so search cleanly falls back to local intelligence.
class GeminiAiProvider implements AiProvider {
  GeminiAiProvider({
    required this.apiKey,
    this.model = defaultModel,
    this.baseUrl = defaultBaseUrl,
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('GeminiAiProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              providerId: providerId,
              maxRetries: 1,
              initialBackoff: const Duration(milliseconds: 100),
              timeout: const Duration(seconds: 15),
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'gemini_ai';
  static const String defaultModel = 'gemini-2.5-flash';
  static const String defaultBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta';

  static const List<String> defaultTargetLanguages = <String>[
    'en',
    'ru',
    'zh',
    'ja',
    'ko',
    'de',
    'fr',
    'es',
  ];

  final String apiKey;
  final String model;
  final String baseUrl;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  AiMode get mode => AiMode.byok;

  @override
  Future<bool> isAvailable() async => apiKey.trim().isNotEmpty;

  @override
  Future<AiResult> execute(AiTask task) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const ProviderAuthException(
        'Gemini API key is not configured',
        providerId: providerId,
      );
    }

    final stopwatch = Stopwatch()..start();
    final prompt = _buildTaskPrompt(task);
    final payload = await _postGenerateContent(
      prompt: prompt,
      temperature: 0.2,
    );
    stopwatch.stop();

    final text = _extractText(payload);
    if (text == null || text.trim().isEmpty) {
      throw const ProviderException(
        'Gemini returned an empty or blocked response',
        providerId: providerId,
      );
    }

    return AiResult(
      mode: mode,
      output: text.trim(),
      structuredData: _tryDecodeJsonMap(text) ?? const <String, Object?>{},
      tokensUsed: _extractTotalTokens(payload),
      latencyMs: stopwatch.elapsedMilliseconds,
    );
  }

  /// Refines [rawQuery] into an optional canonical `exactPhrase`, native
  /// translations across [targetLanguages], predicted `ipcCodes`, and technical
  /// `synonyms`. Returns `null` cleanly on any failure or blocked response.
  Future<GeminiQueryRefinement?> refineAndTranslateQuery(
    String rawQuery, {
    required List<String> targetLanguages,
    CancellationToken? cancelToken,
  }) async {
    final trimmedKey = apiKey.trim();
    final trimmedQuery = rawQuery.trim();
    if (trimmedKey.isEmpty || trimmedQuery.isEmpty) {
      return null;
    }

    final langs = _normalizeLanguages(
      targetLanguages.isEmpty ? defaultTargetLanguages : targetLanguages,
    );
    final langList = langs.join(', ');

    final prompt = '''
You are a multilingual patent search query optimizer.
Analyze the user's patent search query and respond with STRICT JSON ONLY (no markdown, no explanation).

User query: ${jsonEncode(trimmedQuery)}
Target languages: $langList

Return a single JSON object with exactly these keys:
{
  "exactPhrase": string or null (set to the exact patent title or quoted phrase if the query is a title or quoted phrase; otherwise null),
  "translations": { "<langCode>": "concise native patent search translation for each requested language ($langList)" },
  "ipcCodes": ["relevant IPC/CPC subclass or group codes like H01M10/052 or G06N"],
  "synonyms": ["3 to 8 concise technical patent synonyms in English or source language"]
}
''';

    try {
      final responseJson = await _postGenerateContent(
        prompt: prompt,
        responseMimeType: 'application/json',
        temperature: 0.1,
        cancelToken: cancelToken,
      );
      if (responseJson == null) return null;

      final text = _extractText(responseJson);
      if (text == null || text.trim().isEmpty) return null;

      final parsed = _tryDecodeJsonMap(text);
      if (parsed == null) return null;

      final rawExact = parsed['exactPhrase'];
      final exactPhrase = rawExact is String && rawExact.trim().isNotEmpty
          ? rawExact.trim()
          : null;

      final translations = <String, String>{};
      final rawTranslations = parsed['translations'];
      if (rawTranslations is Map) {
        for (final entry in rawTranslations.entries) {
          final lang = entry.key.toString().trim().toLowerCase();
          final val = entry.value?.toString().trim() ?? '';
          if (lang.isNotEmpty && val.isNotEmpty) {
            translations[lang] = val;
          }
        }
      }

      final ipcCodes = _readCleanStringList(
        parsed['ipcCodes'],
        uppercase: true,
      );
      final synonyms = _readCleanStringList(parsed['synonyms']);

      if (exactPhrase == null &&
          translations.isEmpty &&
          ipcCodes.isEmpty &&
          synonyms.isEmpty) {
        return null;
      }

      return GeminiQueryRefinement(
        exactPhrase: exactPhrase,
        translations: Map<String, String>.unmodifiable(translations),
        ipcCodes: ipcCodes,
        synonyms: synonyms,
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'Gemini refineAndTranslateQuery fallback to local pipeline',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// Reranks up to 15 [candidates] for relevance against [rawQuery], returning
  /// scores in `0..100` with concise explanations in [responseLang].
  /// Returns `null` cleanly on any failure or blocked response.
  Future<Map<String, GeminiRerankScore>?> rerankPatents(
    String rawQuery,
    List<Patent> candidates, {
    String responseLang = 'ru',
    CancellationToken? cancelToken,
  }) async {
    final trimmedKey = apiKey.trim();
    final trimmedQuery = rawQuery.trim();
    if (trimmedKey.isEmpty || trimmedQuery.isEmpty || candidates.isEmpty) {
      return null;
    }

    final limited = candidates.take(15).toList(growable: false);
    final candidateJson = limited.map((p) {
      final abs = (p.abstract ?? '').trim();
      final truncatedAbs =
          abs.length > 400 ? '${abs.substring(0, 400)}...' : abs;
      return <String, Object?>{
        'id': p.id,
        'number': p.number,
        'title': p.title,
        if (truncatedAbs.isNotEmpty) 'abstract': truncatedAbs,
        if (p.ipc.isNotEmpty) 'ipc': p.ipc.take(4).toList(growable: false),
      };
    }).toList(growable: false);

    final lang = responseLang.trim().isEmpty ? 'ru' : responseLang.trim();
    final prompt = '''
You are a senior patent examiner reranking patent search candidates.
Score each candidate from 0 to 100 for technical relevance to the query and give a concise 1-sentence explanation in language "$lang".
Respond with STRICT JSON ONLY (no markdown).

Query: ${jsonEncode(trimmedQuery)}
Candidates: ${jsonEncode(candidateJson)}

Return JSON:
{
  "results": [
    { "id": "<candidate id>", "score": 0..100, "explanation": "<concise explanation in $lang>" }
  ]
}
''';

    try {
      final responseJson = await _postGenerateContent(
        prompt: prompt,
        responseMimeType: 'application/json',
        temperature: 0.1,
        cancelToken: cancelToken,
      );
      if (responseJson == null) return null;

      final text = _extractText(responseJson);
      if (text == null || text.trim().isEmpty) return null;

      final rawItems = _extractRerankItemList(text);
      if (rawItems == null || rawItems.isEmpty) return null;

      final validIds = limited.map((p) => p.id).toSet();
      final numberToId = <String, String>{
        for (final p in limited) p.number.toUpperCase(): p.id,
      };

      final scores = <String, GeminiRerankScore>{};
      for (final item in rawItems) {
        if (item is! Map) continue;
        final rawId = (item['id'] ?? item['patentId'] ?? '').toString().trim();
        if (rawId.isEmpty) continue;
        final resolvedId = validIds.contains(rawId)
            ? rawId
            : numberToId[rawId.toUpperCase()];
        if (resolvedId == null) continue;

        final rawScore = item['score'];
        final numericScore = rawScore is num
            ? rawScore.toDouble()
            : double.tryParse(rawScore?.toString() ?? '');
        if (numericScore == null || numericScore.isNaN) continue;

        final clamped = numericScore.clamp(0.0, 100.0).toDouble();
        final explanation =
            (item['explanation'] ?? item['reason'] ?? '').toString().trim();

        scores[resolvedId] = GeminiRerankScore(
          patentId: resolvedId,
          score: double.parse(clamped.toStringAsFixed(2)),
          explanation: explanation,
        );
      }

      return scores.isEmpty
          ? null
          : Map<String, GeminiRerankScore>.unmodifiable(scores);
    } catch (error, stackTrace) {
      _logger.warning(
        'Gemini rerankPatents fallback to local ranking',
        error,
        stackTrace,
      );
      return null;
    }
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }

  Future<Map<String, dynamic>?> _postGenerateContent({
    required String prompt,
    String? responseMimeType,
    double temperature = 0.2,
    CancellationToken? cancelToken,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/models/$model:generateContent',
    ).replace(
      queryParameters: <String, String>{'key': apiKey.trim()},
    );

    final generationConfig = <String, Object?>{
      'temperature': temperature,
      if (responseMimeType != null) 'responseMimeType': responseMimeType,
    };

    final body = jsonEncode(<String, Object?>{
      'contents': <Map<String, Object?>>[
        <String, Object?>{
          'parts': <Map<String, String>>[
            <String, String>{'text': prompt},
          ],
        },
      ],
      'generationConfig': generationConfig,
    });

    final response = await _http.post(
      uri,
      headers: const <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: body,
      cancelToken: cancelToken,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'Gemini API returned HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    if (decoded['promptFeedback'] is Map &&
        (decoded['promptFeedback'] as Map)['blockReason'] != null) {
      return null;
    }
    return decoded;
  }

  static String? _extractText(Map<String, dynamic>? payload) {
    if (payload == null) return null;
    final candidates = payload['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;

    final first = candidates.first;
    if (first is! Map) return null;

    final finishReason = first['finishReason']?.toString().toUpperCase();
    if (finishReason == 'SAFETY' ||
        finishReason == 'RECITATION' ||
        finishReason == 'PROHIBITED_CONTENT' ||
        finishReason == 'BLOCKLIST') {
      return null;
    }

    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map && part['text'] is String) {
        buffer.write(part['text'] as String);
      }
    }
    final text = buffer.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int? _extractTotalTokens(Map<String, dynamic>? payload) {
    final usage = payload?['usageMetadata'];
    if (usage is Map && usage['totalTokenCount'] is num) {
      return (usage['totalTokenCount'] as num).toInt();
    }
    return null;
  }

  static String _stripJsonFences(String raw) {
    var trimmed = raw.trim();
    if (trimmed.startsWith('```')) {
      final firstNewline = trimmed.indexOf('\n');
      if (firstNewline != -1) {
        trimmed = trimmed.substring(firstNewline + 1);
      }
      if (trimmed.endsWith('```')) {
        trimmed = trimmed.substring(0, trimmed.length - 3);
      }
      trimmed = trimmed.trim();
    }
    return trimmed;
  }

  static Map<String, Object?>? _tryDecodeJsonMap(String raw) {
    final cleaned = _stripJsonFences(raw);
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map(
          (key, value) => MapEntry(key.toString(), value),
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static List<dynamic>? _extractRerankItemList(String raw) {
    final cleaned = _stripJsonFences(raw);
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is List) {
        return decoded;
      }
      if (decoded is Map) {
        for (final key in const <String>['results', 'scores', 'items', 'patents']) {
          final value = decoded[key];
          if (value is List) {
            return value;
          }
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static List<String> _readCleanStringList(
    Object? raw, {
    bool uppercase = false,
  }) {
    if (raw is! List) return const <String>[];
    final seen = <String>{};
    final result = <String>[];
    for (final item in raw) {
      var val = item?.toString().trim() ?? '';
      if (val.isEmpty) continue;
      if (uppercase) {
        val = val.toUpperCase().replaceAll(RegExp(r'\s+'), '');
      }
      if (seen.add(val.toLowerCase())) {
        result.add(val);
      }
    }
    return List<String>.unmodifiable(result);
  }

  static List<String> _normalizeLanguages(List<String> languages) {
    final seen = <String>{};
    final out = <String>[];
    for (final lang in languages) {
      final norm = lang.trim().toLowerCase();
      if (norm.isNotEmpty && seen.add(norm)) {
        out.add(norm);
      }
    }
    return out;
  }

  static String _buildTaskPrompt(AiTask task) {
    switch (task.type) {
      case AiTaskType.expandQuery:
        return 'Expand this patent search query with technical synonyms and IPC codes: ${task.input}';
      case AiTaskType.summarize:
        final title = task.patent?.title ?? '';
        final abs = task.patent?.abstract ?? task.input;
        return 'Summarize this patent concisely (${task.targetLang ?? 'ru'}): $title\n$abs';
      case AiTaskType.compareClaims:
        return 'Compare patent claims against prior art:\nPatent: ${task.patent?.claims ?? task.input}\nPrior art: ${task.priorArt?.claims ?? task.priorArt?.abstract ?? ''}';
      case AiTaskType.classify:
        return 'Suggest relevant IPC/CPC classification codes for: ${task.input}';
      case AiTaskType.custom:
        return task.input;
    }
  }
}
