import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../data/providers/rate_limiter.dart';
import '../../data/providers/resilient_http_client.dart';
import '../../domain/interfaces/patent_provider.dart';
import '../../logging/app_logger.dart';

/// Zero-API-key, non-AI search query translator bridging arbitrary natural
/// language queries across major patent registry languages (`en`, `ru`, `de`,
/// `fr`, `zh`, `ja`, `ko`, `es`).
///
/// Uses a fast public translation endpoint ([clients5BaseUrl]) with automatic
/// fallback to MyMemory ([myMemoryBaseUrl]) and an in-memory LRU cache. Never
/// throws on network/HTTP/parse errors and returns `null` so search cleanly
/// falls back to the local glossary & offline terms dictionary.
class FreeQueryTranslator {
  FreeQueryTranslator({
    ResilientHttpClient? httpClient,
    http.Client? rawClient,
    this.clients5BaseUrl = defaultClients5BaseUrl,
    this.myMemoryBaseUrl = defaultMyMemoryBaseUrl,
    this.contactEmail = defaultContactEmail,
    AppLogger? logger,
  })  : _logger = logger ?? AppLogger('FreeQueryTranslator'),
        _http = httpClient ??
            ResilientHttpClient(
              client: rawClient,
              rateLimiter: RateLimiter(
                maxRequests: 100,
                perDuration: Duration.zero,
                maxConcurrent: 8,
                providerId: providerId,
              ),
              providerId: providerId,
              maxRetries: 0,
              timeout: const Duration(seconds: 4),
            ),
        _ownsHttp = httpClient == null;

  static const String providerId = 'free_query_translator';
  static const String defaultClients5BaseUrl =
      'https://clients5.google.com/translate_a/t';
  static const String defaultMyMemoryBaseUrl =
      'https://api.mymemory.translated.net/get';
  static const String defaultContactEmail = 'support@patentsearch.local';
  static const int maxCacheEntries = 500;

  static final RegExp _cyrillicRe = RegExp(r'[\u0400-\u04FF]');
  static const Set<String> _latinTargetLangs = <String>{
    'en',
    'de',
    'fr',
    'es',
  };

  final String clients5BaseUrl;
  final String myMemoryBaseUrl;
  final String contactEmail;
  final AppLogger _logger;
  final ResilientHttpClient _http;
  final bool _ownsHttp;
  final Map<String, String> _cache = <String, String>{};

  int get cacheLength => _cache.length;

  /// Translates [text] from [sourceLang] (or `'auto'`) into [targetLang].
  /// Returns `null` if unavailable, untranslated, cancelled, or empty.
  Future<String?> translate(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancelToken,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final normSrc = _normalizeInternalLang(sourceLang);
    final normTgt = _normalizeInternalLang(targetLang);
    if (normTgt.isEmpty || normSrc == normTgt) return null;
    if (cancelToken?.isCancelled == true) return null;

    final cacheKey = '$normSrc|$normTgt|${trimmed.toLowerCase()}';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    String? result = await _translateViaClients5(
      trimmed,
      sourceLang: normSrc,
      targetLang: normTgt,
      cancelToken: cancelToken,
    );

    if (result == null && cancelToken?.isCancelled != true) {
      result = await _translateViaMyMemory(
        trimmed,
        sourceLang: normSrc,
        targetLang: normTgt,
        cancelToken: cancelToken,
      );
    }

    if (result != null && result.isNotEmpty) {
      if (_cache.length >= maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[cacheKey] = result;
    }

    return result;
  }

  /// Concurrently translates [text] into all requested [targetLanguages],
  /// skipping [sourceLang] and returning only successful translations.
  Future<Map<String, String>> translateToLanguages(
    String text, {
    required String sourceLang,
    required List<String> targetLanguages,
    CancellationToken? cancelToken,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || cancelToken?.isCancelled == true) {
      return const <String, String>{};
    }

    final normSrc = _normalizeInternalLang(sourceLang);
    final targets = <String>[];
    final seen = <String>{};
    for (final raw in targetLanguages) {
      final norm = _normalizeInternalLang(raw);
      if (norm.isNotEmpty && norm != normSrc && seen.add(norm)) {
        targets.add(norm);
      }
    }
    if (targets.isEmpty) {
      return const <String, String>{};
    }

    final results = await Future.wait<MapEntry<String, String>?>(
      targets.map((lang) async {
        final translated = await translate(
          trimmed,
          sourceLang: normSrc,
          targetLang: lang,
          cancelToken: cancelToken,
        );
        if (translated == null || translated.isEmpty) return null;
        return MapEntry<String, String>(lang, translated);
      }),
    );

    final out = <String, String>{};
    for (final entry in results) {
      if (entry != null) {
        out[entry.key] = entry.value;
      }
    }
    return Map<String, String>.unmodifiable(out);
  }

  Future<String?> _translateViaClients5(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancelToken,
  }) async {
    try {
      final sl = sourceLang.isEmpty || sourceLang == 'mixed' || sourceLang == 'unknown'
          ? 'auto'
          : _toApiLangCode(sourceLang);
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
      final extracted = _extractClients5Text(decoded);
      return _validateTranslatedOutput(
        extracted,
        sourceText: text,
        sourceLang: sourceLang,
        targetLang: targetLang,
      );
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
              sourceLang == 'unknown')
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
          'User-Agent': 'PatentSearchDesktop/1.0 (mailto:support@patentsearch.local)',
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
      final rawText = responseData?['translatedText'] as String?;
      return _validateTranslatedOutput(
        rawText,
        sourceText: text,
        sourceLang: src,
        targetLang: targetLang,
      );
    } catch (error) {
      _logger.fine('MyMemory translation unavailable for $targetLang: $error');
      return null;
    }
  }

  static String? _extractClients5Text(Object? decoded) {
    if (decoded is List<dynamic>) {
      final parts = <String>[];
      for (final item in decoded) {
        if (item is String && item.trim().isNotEmpty) {
          parts.add(item.trim());
        } else if (item is List<dynamic> &&
            item.isNotEmpty &&
            item.first is String) {
          final first = (item.first as String).trim();
          if (first.isNotEmpty) parts.add(first);
        }
      }
      final joined = parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
      return joined.isEmpty ? null : joined;
    }
    if (decoded is Map<String, dynamic>) {
      final sentences = decoded['sentences'] as List<dynamic>?;
      if (sentences != null) {
        final parts = <String>[];
        for (final s in sentences) {
          if (s is Map<String, dynamic> && s['trans'] is String) {
            final t = (s['trans'] as String).trim();
            if (t.isNotEmpty) parts.add(t);
          }
        }
        final joined = parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
        return joined.isEmpty ? null : joined;
      }
    }
    return null;
  }

  static String? _validateTranslatedOutput(
    String? candidate, {
    required String sourceText,
    required String sourceLang,
    required String targetLang,
  }) {
    if (candidate == null) return null;
    final cleaned = candidate.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return null;

    if (sourceLang != targetLang &&
        _latinTargetLangs.contains(targetLang) &&
        _cyrillicRe.hasMatch(cleaned) &&
        _cyrillicRe.hasMatch(sourceText)) {
      return null;
    }

    if (cleaned.toLowerCase() == sourceText.toLowerCase() &&
        _cyrillicRe.hasMatch(sourceText) &&
        targetLang != 'ru') {
      return null;
    }

    return cleaned;
  }

  static String _normalizeInternalLang(String code) {
    final lower = code.trim().toLowerCase();
    if (lower.startsWith('zh')) return 'zh';
    if (lower.length >= 2 && lower != 'mixed' && lower != 'unknown') {
      return lower;
    }
    return lower;
  }

  static String _toApiLangCode(String code) {
    final norm = _normalizeInternalLang(code);
    if (norm == 'zh') return 'zh-CN';
    return norm;
  }

  void close() {
    if (_ownsHttp) {
      _http.close();
    }
  }
}
