import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/providers/provider_exceptions.dart';
import '../../data/providers/rate_limiter.dart';
import '../../data/providers/resilient_http_client.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../logging/app_logger.dart';
import 'translation_backend.dart';

/// Zero-API-key online machine translation [TranslationBackend] with automatic
/// multi-mirror fallback (Google GTX -> Clients5 -> MyMemory) and sentence/clause
/// chunking for long patent texts.
///
/// When all online mirrors fail for a non-empty chunk, throws
/// [ProviderException] so [OfflineTranslatorService] never caches untranslated
/// text under this backend's ID and falls back cleanly to [GlossaryTranslator].
class OnlineMachineTranslationBackend implements TranslationBackend {
  OnlineMachineTranslationBackend({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    this.gtxBaseUrl = defaultGtxBaseUrl,
    this.clients5BaseUrl = defaultClients5BaseUrl,
    this.myMemoryBaseUrl = defaultMyMemoryBaseUrl,
    this.contactEmail = defaultContactEmail,
    this.maxChunkChars = 420,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('OnlineMachineTranslationBackend'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: RateLimiter(
                maxRequests: 60,
                perDuration: Duration.zero,
                maxConcurrent: 6,
                providerId: defaultBackendId,
              ),
              providerId: defaultBackendId,
              maxRetries: 1,
              initialBackoff: const Duration(milliseconds: 120),
              timeout: const Duration(seconds: 8),
            ),
        _ownsHttp = httpClient == null;

  static const String defaultBackendId = 'online_machine_translator';
  static const String defaultGtxBaseUrl =
      'https://translate.googleapis.com/translate_a/single';
  static const String defaultClients5BaseUrl =
      'https://clients5.google.com/translate_a/t';
  static const String defaultMyMemoryBaseUrl =
      'https://api.mymemory.translated.net/get';
  static const String defaultContactEmail = 'support@patentsearch.local';

  static final RegExp _cyrillicRe = RegExp(r'[\u0400-\u04FF]');

  final String gtxBaseUrl;
  final String clients5BaseUrl;
  final String myMemoryBaseUrl;
  final String contactEmail;
  final int maxChunkChars;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;

  @override
  String get backendId => defaultBackendId;

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async {
    final src = _normalizeInternalLang(sourceLang);
    final dst = _normalizeInternalLang(targetLang);
    return src.isNotEmpty && dst.isNotEmpty && src != dst;
  }

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    final src = _normalizeInternalLang(sourceLang);
    final dst = _normalizeInternalLang(targetLang);
    final out = <String>[];

    for (final text in texts) {
      cancellationToken?.throwIfCancelled();
      if (text.trim().isEmpty || src == dst) {
        out.add(text);
        continue;
      }

      final chunks = _splitIntoChunks(text, maxChunkChars);
      final translatedChunks = <String>[];
      for (final chunk in chunks) {
        cancellationToken?.throwIfCancelled();
        if (chunk.trim().isEmpty) {
          translatedChunks.add(chunk);
          continue;
        }
        final translated = await _translateChunkWithMirrors(
          chunk,
          sourceLang: src,
          targetLang: dst,
          cancellationToken: cancellationToken,
        );
        translatedChunks.add(translated);
      }
      out.add(translatedChunks.join(' '));
    }

    return out;
  }

  Future<String> _translateChunkWithMirrors(
    String chunk, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();

    final gtx = await _translateViaGtx(
      chunk,
      sourceLang: sourceLang,
      targetLang: targetLang,
      cancelToken: cancellationToken,
    );
    if (gtx != null && gtx.isNotEmpty) {
      return gtx;
    }

    cancellationToken?.throwIfCancelled();
    final clients5 = await _translateViaClients5(
      chunk,
      sourceLang: sourceLang,
      targetLang: targetLang,
      cancelToken: cancellationToken,
    );
    if (clients5 != null && clients5.isNotEmpty) {
      return clients5;
    }

    cancellationToken?.throwIfCancelled();
    final myMemory = await _translateViaMyMemory(
      chunk,
      sourceLang: sourceLang,
      targetLang: targetLang,
      cancelToken: cancellationToken,
    );
    if (myMemory != null && myMemory.isNotEmpty) {
      return myMemory;
    }

    throw const ProviderException(
      'Online machine translation unavailable',
      providerId: defaultBackendId,
    );
  }

  Future<String?> _translateViaGtx(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancelToken,
  }) async {
    try {
      final sl = _toGoogleSourceCode(sourceLang);
      final tl = _toApiLangCode(targetLang);
      final uri = Uri.parse(gtxBaseUrl).replace(
        queryParameters: <String, String>{
          'client': 'gtx',
          'sl': sl,
          'tl': tl,
          'dt': 't',
          'q': text,
        },
      );
      final response = await _http.get(
        uri,
        headers: const <String, String>{
          'Accept': 'application/json',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) PatentSearchDesktop/1.0',
        },
        cancelToken: cancelToken,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! List || decoded.isEmpty || decoded.first is! List) {
        return null;
      }

      final buffer = StringBuffer();
      for (final segment in decoded.first as List<dynamic>) {
        if (segment is List && segment.isNotEmpty && segment.first is String) {
          buffer.write(segment.first as String);
        }
      }
      final result = buffer.toString().trim();
      return result.isEmpty ? null : result;
    } catch (error) {
      _logger.fine('GTX translation unavailable for $targetLang: $error');
      return null;
    }
  }

  Future<String?> _translateViaClients5(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancelToken,
  }) async {
    try {
      final sl = _toGoogleSourceCode(sourceLang);
      final tl = _toApiLangCode(targetLang);
      final uri = Uri.parse(clients5BaseUrl).replace(
        queryParameters: <String, String>{
          'client': 'dict-chrome-ex',
          'sl': sl,
          'tl': tl,
          'q': text,
        },
      );
      final response = await _http.get(
        uri,
        headers: const <String, String>{
          'Accept': 'application/json',
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) PatentSearchDesktop/1.0',
        },
        cancelToken: cancelToken,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      final extracted = _extractClients5Text(decoded)?.trim();
      return (extracted == null || extracted.isEmpty) ? null : extracted;
    } catch (error) {
      _logger.fine('Clients5 translation unavailable for $targetLang: $error');
      return null;
    }
  }

  Future<String?> _translateViaMyMemory(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancelToken,
  }) async {
    try {
      final src = (sourceLang.isEmpty ||
              sourceLang == 'mixed' ||
              sourceLang == 'unknown' ||
              sourceLang == 'und')
          ? (_cyrillicRe.hasMatch(text) ? 'ru' : 'en')
          : sourceLang;
      if (src == targetLang) return null;

      final uri = Uri.parse(myMemoryBaseUrl).replace(
        queryParameters: <String, String>{
          'q': text,
          'langpair': '${_toApiLangCode(src)}|${_toApiLangCode(targetLang)}',
          if (contactEmail.trim().isNotEmpty) 'de': contactEmail.trim(),
        },
      );
      final response = await _http.get(
        uri,
        headers: const <String, String>{
          'Accept': 'application/json',
          'User-Agent':
              'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)',
        },
        cancelToken: cancelToken,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(
        utf8.decode(response.bodyBytes, allowMalformed: true),
      );
      if (decoded is! Map<String, dynamic>) return null;
      final status = (decoded['responseStatus'] as num?)?.toInt();
      if (status != null && status != 200) return null;
      if (decoded['quotaFinished'] == true) return null;

      final responseData = decoded['responseData'] as Map<String, dynamic>?;
      final rawText = responseData?['translatedText']?.toString().trim();
      if (rawText == null || rawText.isEmpty) return null;
      return rawText;
    } catch (error) {
      _logger.fine('MyMemory translation unavailable for $targetLang: $error');
      return null;
    }
  }

  static String? _extractClients5Text(Object? decoded) {
    if (decoded is String) return decoded;
    if (decoded is List && decoded.isNotEmpty) {
      final buffer = StringBuffer();
      for (final item in decoded) {
        if (item is String) {
          buffer.write(item);
        } else if (item is List && item.isNotEmpty && item.first is String) {
          buffer.write(item.first as String);
        }
      }
      final joined = buffer.toString();
      return joined.isEmpty ? null : joined;
    }
    return null;
  }

  static List<String> _splitIntoChunks(String text, int maxLen) {
    final trimmed = text.trim();
    if (trimmed.length <= maxLen) {
      return <String>[trimmed];
    }

    final chunks = <String>[];
    var remaining = trimmed;
    while (remaining.length > maxLen) {
      var cut = -1;
      final window = remaining.substring(0, maxLen);

      for (final sep in const <String>['. ', '; ', '! ', '? ', '。', '；', ', ']) {
        final idx = window.lastIndexOf(sep);
        if (idx >= maxLen ~/ 3) {
          cut = idx + sep.length;
          break;
        }
      }
      if (cut == -1) {
        final spaceIdx = window.lastIndexOf(' ');
        if (spaceIdx > 0) {
          cut = spaceIdx + 1;
        } else {
          cut = maxLen;
        }
      }

      final part = remaining.substring(0, cut).trim();
      if (part.isNotEmpty) {
        chunks.add(part);
      }
      remaining = remaining.substring(cut).trim();
    }
    if (remaining.isNotEmpty) {
      chunks.add(remaining);
    }
    return chunks;
  }

  static String _normalizeInternalLang(String lang) {
    final lower = lang.trim().toLowerCase().replaceAll('_', '-');
    if (lower.isEmpty) return '';
    if (lower.startsWith('zh')) return 'zh';
    final dash = lower.indexOf('-');
    return dash > 0 ? lower.substring(0, dash) : lower;
  }

  static String _toGoogleSourceCode(String lang) {
    if (lang.isEmpty || lang == 'mixed' || lang == 'unknown' || lang == 'und') {
      return 'auto';
    }
    return _toApiLangCode(lang);
  }

  static String _toApiLangCode(String lang) {
    if (lang == 'zh') return 'zh-CN';
    return lang;
  }

  @override
  Future<void> dispose() async {
    if (_ownsHttp) {
      _http.close();
    }
  }
}

/// Composite [TranslationBackend] that tries child [backends] in priority order
/// (for example: local CTranslate2 NMT -> zero-key online machine translation).
class CompositeTranslationBackend implements TranslationBackend {
  CompositeTranslationBackend({
    required List<TranslationBackend> backends,
    this.backendId = 'hybrid_machine_translator',
  }) : _backends = List<TranslationBackend>.unmodifiable(backends);

  final List<TranslationBackend> _backends;

  @override
  final String backendId;

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async {
    for (final backend in _backends) {
      if (await backend.isAvailable(
        sourceLang: sourceLang,
        targetLang: targetLang,
      )) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    Object? lastError;
    StackTrace? lastStack;

    for (final backend in _backends) {
      cancellationToken?.throwIfCancelled();
      final available = await backend.isAvailable(
        sourceLang: sourceLang,
        targetLang: targetLang,
      );
      if (!available) continue;

      try {
        return await backend.translateBatch(
          texts,
          sourceLang: sourceLang,
          targetLang: targetLang,
          beamSize: beamSize,
          maxDecodingLength: maxDecodingLength,
          cancellationToken: cancellationToken,
        );
      } on TranslationCancelledException {
        rethrow;
      } catch (error, stackTrace) {
        lastError = error;
        lastStack = stackTrace;
      }
    }

    if (lastError != null) {
      Error.throwWithStackTrace(lastError, lastStack ?? StackTrace.current);
    }
    throw ProviderException(
      'No translation backend available for $sourceLang -> $targetLang',
      providerId: backendId,
    );
  }

  @override
  Future<void> dispose() async {
    for (final backend in _backends) {
      await backend.dispose();
    }
  }
}
