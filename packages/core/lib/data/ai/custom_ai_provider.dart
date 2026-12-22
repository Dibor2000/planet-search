import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';

import '../../domain/interfaces/ai_provider.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../domain/models/patent.dart';
import '../../logging/app_logger.dart';
import '../providers/provider_exceptions.dart';
import '../providers/resilient_http_client.dart';

/// Structured query refinement and multilingual translation returned by an AI provider.
@immutable
class AiQueryRefinement {
  const AiQueryRefinement({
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

/// Candidate patent relevance score and explanation returned by AI reranking.
@immutable
class AiRerankScore {
  const AiRerankScore({
    required this.patentId,
    required this.score,
    required this.explanation,
  });

  final String patentId;
  final double score;
  final String explanation;
}

/// Model metadata returned when querying a provider's model list endpoint.
@immutable
class AiProviderModelInfo {
  const AiProviderModelInfo({
    required this.id,
    this.displayName,
    this.ownedBy,
  });

  final String id;
  final String? displayName;
  final String? ownedBy;

  String get label =>
      (displayName != null &&
              displayName!.trim().isNotEmpty &&
              displayName!.trim() != id)
          ? '${displayName!.trim()} ($id)'
          : id;
}

/// Wire protocol family detected for a user-supplied AI endpoint URL.
enum AiApiProtocol {
  openAiCompatible,
  openAiResponses,
  anthropic,
  googleGenerateContent,
}

/// Contract for AI providers capable of enhancing patent search queries and
/// reranking candidate results.
abstract interface class SearchAiProvider implements AiProvider {
  Future<AiQueryRefinement?> refineAndTranslateQuery(
    String rawQuery, {
    required List<String> targetLanguages,
    CancellationToken? cancelToken,
  });

  Future<Map<String, AiRerankScore>?> rerankPatents(
    String rawQuery,
    List<Patent> candidates, {
    String responseLang = 'ru',
    CancellationToken? cancelToken,
  });
}

/// Provider-agnostic BYOK AI client supporting OpenAI-compatible
/// `/chat/completions`, OpenAI `/responses`, Anthropic `/messages`, and
/// `:generateContent` endpoints via a user-supplied URL and API key.
///
/// Search-time helper methods ([refineAndTranslateQuery], [rerankPatents])
/// never throw on HTTP, network, or JSON errors and instead return `null` so
/// search cleanly falls back to local intelligence.
class CustomAiProvider implements SearchAiProvider {
  CustomAiProvider({
    required this.baseUrl,
    required this.apiKey,
    this.model = '',
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('CustomAiProvider'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              providerId: providerId,
              maxRetries: 1,
              initialBackoff: const Duration(milliseconds: 100),
              timeout: const Duration(seconds: 20),
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'custom_ai';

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

  final String baseUrl;
  final String apiKey;
  final String model;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  AiMode get mode => AiMode.byok;

  /// Returns `true` when [rawUrl] is a valid `http://` or `https://` URL with
  /// a non-empty host.
  static bool isValidProviderUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.trim().isNotEmpty;
  }

  /// Detects the wire protocol from the provider endpoint [uri].
  static AiApiProtocol detectProtocol(Uri uri) {
    final host = uri.host.toLowerCase();
    final path = _stripTrailingSlash(uri.path).toLowerCase();
    if (host.contains('anthropic.com') || path.endsWith('/messages')) {
      return AiApiProtocol.anthropic;
    }
    if (host.contains('generativelanguage.googleapis.com') ||
        path.contains(':generatecontent')) {
      return AiApiProtocol.googleGenerateContent;
    }
    if (path.endsWith('/responses')) {
      return AiApiProtocol.openAiResponses;
    }
    return AiApiProtocol.openAiCompatible;
  }

  /// Picks a sensible default model name when the user leaves the model field empty.
  static String resolveDefaultModel(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.contains('openai.com')) return 'gpt-4o-mini';
    if (host.contains('deepseek.com')) return 'deepseek-chat';
    if (host.contains('anthropic.com')) return 'claude-3-5-haiku-latest';
    if (host.contains('openrouter.ai')) return 'openai/gpt-4o-mini';
    if (host.contains('groq.com')) return 'llama-3.3-70b-versatile';
    if (host.contains('mistral.ai')) return 'mistral-small-latest';
    if (host.contains('x.ai')) return 'grok-2-latest';
    if (host.contains('generativelanguage.googleapis.com')) {
      return 'gemini-2.5-flash';
    }
    return 'gpt-4o-mini';
  }

  /// Resolves the final request [Uri] for the detected [protocol].
  static Uri resolveEndpointUri(
    Uri base, {
    required AiApiProtocol protocol,
    required String model,
    required String apiKey,
  }) {
    final cleanPath = _stripTrailingSlash(base.path);
    switch (protocol) {
      case AiApiProtocol.openAiCompatible:
        final String targetPath;
        if (cleanPath.toLowerCase().endsWith('/chat/completions')) {
          targetPath = cleanPath;
        } else if (cleanPath.isNotEmpty) {
          targetPath = '$cleanPath/chat/completions';
        } else {
          targetPath = '/v1/chat/completions';
        }
        return base.replace(path: targetPath);
      case AiApiProtocol.openAiResponses:
        return base.replace(path: cleanPath.isEmpty ? '/v1/responses' : cleanPath);
      case AiApiProtocol.anthropic:
        final String targetPath;
        if (cleanPath.toLowerCase().endsWith('/messages')) {
          targetPath = cleanPath;
        } else if (cleanPath.toLowerCase().endsWith('/v1')) {
          targetPath = '$cleanPath/messages';
        } else {
          targetPath = '$cleanPath/v1/messages';
        }
        return base.replace(path: targetPath);
      case AiApiProtocol.googleGenerateContent:
        final String targetPath;
        if (cleanPath.toLowerCase().contains(':generatecontent')) {
          targetPath = cleanPath;
        } else if (cleanPath.isEmpty) {
          targetPath = '/v1beta/models/$model:generateContent';
        } else {
          targetPath = '$cleanPath/models/$model:generateContent';
        }
        final params = Map<String, String>.from(base.queryParameters);
        params['key'] = apiKey.trim();
        return base.replace(path: targetPath, queryParameters: params);
    }
  }

  /// Resolves the provider's model-discovery (`GET /models`) endpoint [Uri].
  static Uri resolveModelsUri(
    Uri base, {
    required AiApiProtocol protocol,
    required String apiKey,
  }) {
    final cleanPath = _stripTrailingSlash(base.path);
    final lowerPath = cleanPath.toLowerCase();
    switch (protocol) {
      case AiApiProtocol.openAiCompatible:
      case AiApiProtocol.openAiResponses:
        var prefix = cleanPath;
        if (lowerPath.endsWith('/chat/completions')) {
          prefix = cleanPath.substring(
            0,
            cleanPath.length - '/chat/completions'.length,
          );
        } else if (lowerPath.endsWith('/responses')) {
          prefix = cleanPath.substring(
            0,
            cleanPath.length - '/responses'.length,
          );
        }
        prefix = _stripTrailingSlash(prefix);
        final String targetPath;
        if (prefix.toLowerCase().endsWith('/models')) {
          targetPath = prefix;
        } else if (prefix.isEmpty) {
          targetPath = '/v1/models';
        } else {
          targetPath = '$prefix/models';
        }
        return base.replace(path: targetPath);
      case AiApiProtocol.anthropic:
        var prefix = cleanPath;
        if (lowerPath.endsWith('/messages')) {
          prefix = cleanPath.substring(
            0,
            cleanPath.length - '/messages'.length,
          );
        }
        prefix = _stripTrailingSlash(prefix);
        final String targetPath;
        if (prefix.toLowerCase().endsWith('/models')) {
          targetPath = prefix;
        } else if (prefix.toLowerCase().endsWith('/v1')) {
          targetPath = '$prefix/models';
        } else {
          targetPath = '$prefix/v1/models';
        }
        return base.replace(path: targetPath);
      case AiApiProtocol.googleGenerateContent:
        var prefix = cleanPath;
        final modelsIdx = lowerPath.indexOf('/models/');
        if (modelsIdx != -1) {
          prefix = cleanPath.substring(0, modelsIdx);
        }
        prefix = _stripTrailingSlash(prefix);
        final String targetPath;
        if (prefix.isEmpty) {
          targetPath = '/v1beta/models';
        } else if (prefix.toLowerCase().endsWith('/models')) {
          targetPath = prefix;
        } else {
          targetPath = '$prefix/models';
        }
        final params = Map<String, String>.from(base.queryParameters);
        params['key'] = apiKey.trim();
        return base.replace(path: targetPath, queryParameters: params);
    }
  }

  static final RegExp _nonChatModelPattern = RegExp(
    r'(whisper|tts|dall-e|embedding|moderation|imagen|veo|sora|realtime|transcribe|audio|rerank|babbage-002|davinci-002)',
    caseSensitive: false,
  );

  /// Queries the configured provider for available models and returns a sorted,
  /// deduplicated list of chat/text-capable [AiProviderModelInfo] entries.
  Future<List<AiProviderModelInfo>> listModels({
    CancellationToken? cancelToken,
  }) async {
    final trimmedUrl = baseUrl.trim();
    final trimmedKey = apiKey.trim();
    if (!isValidProviderUrl(trimmedUrl)) {
      throw const ProviderAuthException(
        'AI provider URL is not configured or invalid',
        providerId: providerId,
      );
    }
    if (trimmedKey.isEmpty) {
      throw const ProviderAuthException(
        'AI provider API key is not configured',
        providerId: providerId,
      );
    }

    final baseUri = Uri.parse(trimmedUrl);
    final protocol = detectProtocol(baseUri);
    final modelsUri = resolveModelsUri(
      baseUri,
      protocol: protocol,
      apiKey: trimmedKey,
    );

    final headers = <String, String>{
      'Accept': 'application/json',
      if (protocol == AiApiProtocol.openAiCompatible ||
          protocol == AiApiProtocol.openAiResponses)
        'Authorization': 'Bearer $trimmedKey',
      if (protocol == AiApiProtocol.anthropic) ...<String, String>{
        'x-api-key': trimmedKey,
        'anthropic-version': '2023-06-01',
      },
    };

    final response = await _http.get(
      modelsUri,
      headers: headers,
      cancelToken: cancelToken,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'AI provider returned HTTP ${response.statusCode}',
        providerId: providerId,
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(
      utf8.decode(response.bodyBytes, allowMalformed: true),
    );
    List<dynamic>? rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map) {
      if (decoded['data'] is List) {
        rawList = decoded['data'] as List<dynamic>;
      } else if (decoded['models'] is List) {
        rawList = decoded['models'] as List<dynamic>;
      }
    }
    if (rawList == null || rawList.isEmpty) {
      return const <AiProviderModelInfo>[];
    }

    final seen = <String>{};
    final allModels = <AiProviderModelInfo>[];
    for (final entry in rawList) {
      if (entry is! Map) continue;
      if (protocol == AiApiProtocol.googleGenerateContent) {
        final methods = entry['supportedGenerationMethods'];
        if (methods is List && !methods.contains('generateContent')) {
          continue;
        }
      }
      var id = (entry['id'] ?? entry['name'] ?? '').toString().trim();
      if (id.isEmpty) continue;
      if (id.startsWith('models/')) {
        id = id.substring('models/'.length);
      }
      if (!seen.add(id.toLowerCase())) continue;

      final rawDisplay =
          (entry['display_name'] ?? entry['displayName'])?.toString().trim();
      final rawOwnedBy =
          (entry['owned_by'] ?? entry['ownedBy'])?.toString().trim();

      allModels.add(
        AiProviderModelInfo(
          id: id,
          displayName:
              (rawDisplay != null && rawDisplay.isNotEmpty) ? rawDisplay : null,
          ownedBy:
              (rawOwnedBy != null && rawOwnedBy.isNotEmpty) ? rawOwnedBy : null,
        ),
      );
    }

    final chatModels = allModels
        .where((m) => !_nonChatModelPattern.hasMatch(m.id))
        .toList(growable: false);
    final result = (chatModels.isNotEmpty ? chatModels : allModels)
        .toList(growable: true)
      ..sort((a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()));
    return List<AiProviderModelInfo>.unmodifiable(result);
  }

  @override
  Future<bool> isAvailable() async =>
      isValidProviderUrl(baseUrl) && apiKey.trim().isNotEmpty;

  @override
  Future<AiResult> execute(AiTask task) async {
    final trimmedUrl = baseUrl.trim();
    final trimmedKey = apiKey.trim();
    if (!isValidProviderUrl(trimmedUrl)) {
      throw const ProviderAuthException(
        'AI provider URL is not configured or invalid',
        providerId: providerId,
      );
    }
    if (trimmedKey.isEmpty) {
      throw const ProviderAuthException(
        'AI provider API key is not configured',
        providerId: providerId,
      );
    }

    final baseUri = Uri.parse(trimmedUrl);
    final protocol = detectProtocol(baseUri);
    final stopwatch = Stopwatch()..start();
    final response = await _postPrompt(
      baseUri: baseUri,
      protocol: protocol,
      prompt: _buildTaskPrompt(task),
      temperature: 0.2,
    );
    stopwatch.stop();

    final text = _extractText(response, protocol);
    if (text == null || text.trim().isEmpty) {
      throw const ProviderException(
        'AI provider returned an empty or blocked response',
        providerId: providerId,
      );
    }

    return AiResult(
      mode: mode,
      output: text.trim(),
      structuredData: _tryDecodeJsonMap(text) ?? const <String, Object?>{},
      tokensUsed: _extractTotalTokens(response, protocol),
      latencyMs: stopwatch.elapsedMilliseconds,
    );
  }

  /// Translates a patent document section into [targetLang] using the configured
  /// AI provider, preserving patent numbers, claim numbering, figure references,
  /// and formulas. Long sections are chunked along paragraph/line boundaries.
  Future<String> translatePatentText({
    required String text,
    required String sourceLang,
    required String targetLang,
    String? sectionName,
    CancellationToken? cancelToken,
    int maxChunkChars = 3500,
  }) async {
    final trimmedUrl = baseUrl.trim();
    final trimmedKey = apiKey.trim();
    if (!isValidProviderUrl(trimmedUrl)) {
      throw const ProviderAuthException(
        'AI provider URL is not configured or invalid',
        providerId: providerId,
      );
    }
    if (trimmedKey.isEmpty) {
      throw const ProviderAuthException(
        'AI provider API key is not configured',
        providerId: providerId,
      );
    }

    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (normalized.trim().isEmpty) {
      return text;
    }

    final baseUri = Uri.parse(trimmedUrl);
    final protocol = detectProtocol(baseUri);
    final chunks = _splitTranslationChunks(normalized, maxChunkChars);
    final sectionLabel = (sectionName != null && sectionName.trim().isNotEmpty)
        ? ' (${sectionName.trim()})'
        : '';
    final translatedParts = <String>[];

    for (final chunk in chunks) {
      if (cancelToken?.isCancelled == true) {
        throw const ProviderCancelledException('AI translation cancelled.');
      }
      if (chunk.trim().isEmpty) {
        translatedParts.add(chunk);
        continue;
      }

      final prompt = '''
You are a professional technical patent translator.
Translate the following patent text$sectionLabel from "$sourceLang" to "$targetLang".
Preserve all patent numbers, claim numbering, figure references, chemical/mathematical formulas, and line breaks.
Return ONLY the translated text without commentary, introductions, or markdown fences.

Text:
$chunk''';

      final response = await _postPrompt(
        baseUri: baseUri,
        protocol: protocol,
        prompt: prompt,
        expectJson: false,
        temperature: 0.1,
        cancelToken: cancelToken,
      );
      final rawText = _extractText(response, protocol);
      if (rawText == null || rawText.trim().isEmpty) {
        throw const ProviderException(
          'AI provider returned an empty or blocked translation',
          providerId: providerId,
        );
      }
      translatedParts.add(_stripJsonFences(rawText).trim());
    }

    return translatedParts.join('\n\n');
  }

  static List<String> _splitTranslationChunks(String text, int maxLen) {
    if (text.length <= maxLen) {
      return <String>[text];
    }
    final paragraphs = text.split('\n\n');
    final chunks = <String>[];
    final current = StringBuffer();

    void flush() {
      final value = current.toString().trim();
      if (value.isNotEmpty) {
        chunks.add(value);
      }
      current.clear();
    }

    for (final para in paragraphs) {
      if (para.length > maxLen) {
        flush();
        final lines = para.split('\n');
        for (final line in lines) {
          if (current.length + line.length + 1 > maxLen && current.isNotEmpty) {
            flush();
          }
          if (current.isNotEmpty) current.write('\n');
          current.write(line);
        }
        flush();
        continue;
      }
      if (current.length + para.length + 2 > maxLen && current.isNotEmpty) {
        flush();
      }
      if (current.isNotEmpty) current.write('\n\n');
      current.write(para);
    }
    flush();
    return chunks.isEmpty ? <String>[text] : chunks;
  }

  @override
  Future<AiQueryRefinement?> refineAndTranslateQuery(
    String rawQuery, {
    required List<String> targetLanguages,
    CancellationToken? cancelToken,
  }) async {
    final trimmedUrl = baseUrl.trim();
    final trimmedKey = apiKey.trim();
    final trimmedQuery = rawQuery.trim();
    if (!isValidProviderUrl(trimmedUrl) ||
        trimmedKey.isEmpty ||
        trimmedQuery.isEmpty) {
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
      final baseUri = Uri.parse(trimmedUrl);
      final protocol = detectProtocol(baseUri);
      final responseJson = await _postPrompt(
        baseUri: baseUri,
        protocol: protocol,
        prompt: prompt,
        expectJson: true,
        temperature: 0.1,
        cancelToken: cancelToken,
      );
      if (responseJson == null) return null;

      final text = _extractText(responseJson, protocol);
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

      return AiQueryRefinement(
        exactPhrase: exactPhrase,
        translations: Map<String, String>.unmodifiable(translations),
        ipcCodes: ipcCodes,
        synonyms: synonyms,
      );
    } catch (error, stackTrace) {
      _logger.warning(
        'CustomAiProvider refineAndTranslateQuery fallback to local pipeline',
        error,
        stackTrace,
      );
      return null;
    }
  }

  @override
  Future<Map<String, AiRerankScore>?> rerankPatents(
    String rawQuery,
    List<Patent> candidates, {
    String responseLang = 'ru',
    CancellationToken? cancelToken,
  }) async {
    final trimmedUrl = baseUrl.trim();
    final trimmedKey = apiKey.trim();
    final trimmedQuery = rawQuery.trim();
    if (!isValidProviderUrl(trimmedUrl) ||
        trimmedKey.isEmpty ||
        trimmedQuery.isEmpty ||
        candidates.isEmpty) {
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
      final baseUri = Uri.parse(trimmedUrl);
      final protocol = detectProtocol(baseUri);
      final responseJson = await _postPrompt(
        baseUri: baseUri,
        protocol: protocol,
        prompt: prompt,
        expectJson: true,
        temperature: 0.1,
        cancelToken: cancelToken,
      );
      if (responseJson == null) return null;

      final text = _extractText(responseJson, protocol);
      if (text == null || text.trim().isEmpty) return null;

      final rawItems = _extractRerankItemList(text);
      if (rawItems == null || rawItems.isEmpty) return null;

      final validIds = limited.map((p) => p.id).toSet();
      final numberToId = <String, String>{
        for (final p in limited) p.number.toUpperCase(): p.id,
      };

      final scores = <String, AiRerankScore>{};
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

        scores[resolvedId] = AiRerankScore(
          patentId: resolvedId,
          score: double.parse(clamped.toStringAsFixed(2)),
          explanation: explanation,
        );
      }

      return scores.isEmpty
          ? null
          : Map<String, AiRerankScore>.unmodifiable(scores);
    } catch (error, stackTrace) {
      _logger.warning(
        'CustomAiProvider rerankPatents fallback to local ranking',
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

  Future<Map<String, dynamic>?> _postPrompt({
    required Uri baseUri,
    required AiApiProtocol protocol,
    required String prompt,
    bool expectJson = false,
    double temperature = 0.2,
    CancellationToken? cancelToken,
  }) async {
    final effectiveModel =
        model.trim().isNotEmpty ? model.trim() : resolveDefaultModel(baseUri);
    final trimmedKey = apiKey.trim();
    final endpointUri = resolveEndpointUri(
      baseUri,
      protocol: protocol,
      model: effectiveModel,
      apiKey: trimmedKey,
    );

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final Map<String, Object?> payload;

    switch (protocol) {
      case AiApiProtocol.openAiCompatible:
        headers['Authorization'] = 'Bearer $trimmedKey';
        payload = <String, Object?>{
          'model': effectiveModel,
          'messages': <Map<String, String>>[
            <String, String>{'role': 'user', 'content': prompt},
          ],
          'temperature': temperature,
        };
      case AiApiProtocol.openAiResponses:
        headers['Authorization'] = 'Bearer $trimmedKey';
        payload = <String, Object?>{
          'model': effectiveModel,
          'input': prompt,
          'temperature': temperature,
        };
      case AiApiProtocol.anthropic:
        headers['x-api-key'] = trimmedKey;
        headers['anthropic-version'] = '2023-06-01';
        payload = <String, Object?>{
          'model': effectiveModel,
          'max_tokens': 1024,
          'temperature': temperature,
          'messages': <Map<String, String>>[
            <String, String>{'role': 'user', 'content': prompt},
          ],
        };
      case AiApiProtocol.googleGenerateContent:
        payload = <String, Object?>{
          'contents': <Map<String, Object?>>[
            <String, Object?>{
              'parts': <Map<String, String>>[
                <String, String>{'text': prompt},
              ],
            },
          ],
          'generationConfig': <String, Object?>{
            'temperature': temperature,
            if (expectJson) 'responseMimeType': 'application/json',
          },
        };
    }

    final response = await _http.post(
      endpointUri,
      headers: headers,
      body: jsonEncode(payload),
      cancelToken: cancelToken,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ProviderException(
        'AI provider returned HTTP ${response.statusCode}',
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
    if (protocol == AiApiProtocol.googleGenerateContent &&
        decoded['promptFeedback'] is Map &&
        (decoded['promptFeedback'] as Map)['blockReason'] != null) {
      return null;
    }
    return decoded;
  }

  static String? _extractText(
    Map<String, dynamic>? payload,
    AiApiProtocol protocol,
  ) {
    if (payload == null) return null;
    switch (protocol) {
      case AiApiProtocol.openAiCompatible:
        final choices = payload['choices'];
        if (choices is! List || choices.isEmpty) return null;
        final first = choices.first;
        if (first is! Map) return null;
        final message = first['message'];
        if (message is! Map) return null;
        final content = message['content'];
        if (content is String) {
          final text = content.trim();
          return text.isEmpty ? null : text;
        }
        if (content is List) {
          final buffer = StringBuffer();
          for (final block in content) {
            if (block is Map && block['text'] is String) {
              buffer.write(block['text'] as String);
            }
          }
          final text = buffer.toString().trim();
          return text.isEmpty ? null : text;
        }
        return null;
      case AiApiProtocol.openAiResponses:
        final outputText = payload['output_text'];
        if (outputText is String && outputText.trim().isNotEmpty) {
          return outputText.trim();
        }
        final output = payload['output'];
        if (output is List) {
          final buffer = StringBuffer();
          for (final item in output) {
            if (item is Map && item['content'] is List) {
              for (final part in item['content'] as List) {
                if (part is Map && part['text'] is String) {
                  buffer.write(part['text'] as String);
                }
              }
            }
          }
          final text = buffer.toString().trim();
          return text.isEmpty ? null : text;
        }
        return null;
      case AiApiProtocol.anthropic:
        final content = payload['content'];
        if (content is! List || content.isEmpty) return null;
        final buffer = StringBuffer();
        for (final block in content) {
          if (block is Map && block['text'] is String) {
            buffer.write(block['text'] as String);
          }
        }
        final text = buffer.toString().trim();
        return text.isEmpty ? null : text;
      case AiApiProtocol.googleGenerateContent:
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
  }

  static int? _extractTotalTokens(
    Map<String, dynamic>? payload,
    AiApiProtocol protocol,
  ) {
    if (payload == null) return null;
    switch (protocol) {
      case AiApiProtocol.openAiCompatible:
      case AiApiProtocol.openAiResponses:
        final usage = payload['usage'];
        if (usage is Map && usage['total_tokens'] is num) {
          return (usage['total_tokens'] as num).toInt();
        }
        return null;
      case AiApiProtocol.anthropic:
        final usage = payload['usage'];
        if (usage is Map) {
          final input = usage['input_tokens'] is num
              ? (usage['input_tokens'] as num).toInt()
              : 0;
          final output = usage['output_tokens'] is num
              ? (usage['output_tokens'] as num).toInt()
              : 0;
          final total = input + output;
          return total > 0 ? total : null;
        }
        return null;
      case AiApiProtocol.googleGenerateContent:
        final usage = payload['usageMetadata'];
        if (usage is Map && usage['totalTokenCount'] is num) {
          return (usage['totalTokenCount'] as num).toInt();
        }
        return null;
    }
  }

  static String _stripTrailingSlash(String path) {
    var trimmed = path.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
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
        for (final key in const <String>[
          'results',
          'scores',
          'items',
          'patents',
        ]) {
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
