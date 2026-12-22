import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../../domain/interfaces/patent_provider.dart';
import '../../domain/interfaces/storage_repositories.dart';
import '../../domain/interfaces/translator.dart';
import '../../domain/models/patent.dart';
import '../search/glossary_translator.dart';
import '../search/language_detector.dart';
import '../search/patent_dictionary.dart';
import 'language_pack_manager.dart';
import 'text_protection.dart';
import 'translation_backend.dart';

/// Offline-first patent [Translator] combining:
/// 1. [PatentTextProtector] sentence segmentation, placeholder masking/restoration,
///    and post-translation glossary enforcement,
/// 2. Primary [TranslationBackend] (e.g. [CTranslate2FfiBackend]) with graceful
///    fallback to [GlossaryTranslator] when native DLL or packs are unavailable,
/// 3. SHA-256 block-level caching via [TranslationCacheRepository],
/// 4. Serialized FIFO async queue with cooperative [CancellationToken] support.
class OfflineTranslatorService implements Translator {
  OfflineTranslatorService({
    required TranslationBackend primaryBackend,
    required GlossaryTranslator fallbackTranslator,
    TranslationCacheRepository? cacheRepository,
    LanguagePackManager? packManager,
    PatentTextProtector textProtector = const PatentTextProtector(),
    List<GlossaryRule> glossaryRules = const <GlossaryRule>[],
    PatentDictionary? dictionary,
    LanguageDetector languageDetector = const LanguageDetector(),
  })  : _primaryBackend = primaryBackend,
        _fallbackTranslator = fallbackTranslator,
        _cacheRepository = cacheRepository,
        _packManager = packManager,
        _textProtector = textProtector,
        _explicitGlossaryRules = List<GlossaryRule>.unmodifiable(glossaryRules),
        _dictionary = dictionary,
        _languageDetector = languageDetector;

  static const String serviceEngineId = 'offline_patent_translator';

  /// Computes the SHA-256 hex cache key for a source text block.
  static String computeSourceHash(String text) => _sha256Hex(text);

  final TranslationBackend _primaryBackend;
  final GlossaryTranslator _fallbackTranslator;
  final TranslationCacheRepository? _cacheRepository;
  final LanguagePackManager? _packManager;
  final PatentTextProtector _textProtector;
  final List<GlossaryRule> _explicitGlossaryRules;
  final PatentDictionary? _dictionary;
  final LanguageDetector _languageDetector;

  Future<void> _queueTail = Future<void>.value();
  final Map<String, List<GlossaryRule>> _glossaryCache =
      <String, List<GlossaryRule>>{};

  @override
  String get engineId => serviceEngineId;

  @override
  Future<List<LanguagePair>> getInstalledPacks() async {
    if (_packManager == null) {
      return _fallbackTranslator.getInstalledPacks();
    }
    final packs = await _packManager.listPacks();
    return packs
        .where((info) => info.isInstalled && info.installedPack != null)
        .map((info) => info.installedPack!.toLanguagePair())
        .toList(growable: false);
  }

  Future<T> _enqueue<T>(
    Future<T> Function() task, {
    CancellationToken? cancellationToken,
  }) {
    cancellationToken?.throwIfCancelled();

    final completer = Completer<T>();
    void onCancel() {
      if (!completer.isCompleted) {
        completer.completeError(const TranslationCancelledException());
      }
    }

    cancellationToken?.addListener(onCancel);

    final next = _queueTail.then((_) async {
      if (completer.isCompleted) {
        return;
      }
      try {
        cancellationToken?.throwIfCancelled();
        final result = await task();
        if (!completer.isCompleted) {
          completer.complete(result);
        }
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      } finally {
        cancellationToken?.removeListener(onCancel);
      }
    });

    _queueTail = next.catchError((Object _) {});
    return completer.future;
  }

  @override
  Future<TranslationResult> translate(
    TranslationRequest request, {
    CancellationToken? cancellationToken,
  }) {
    return _enqueue<TranslationResult>(
      () => _translateSingleBlock(
        request,
        cancellationToken: cancellationToken,
      ),
      cancellationToken: cancellationToken,
    );
  }

  Future<TranslationResult> _translateSingleBlock(
    TranslationRequest request, {
    CancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();

    final src = request.sourceLang.trim().toLowerCase();
    final dst = request.targetLang.trim().toLowerCase();
    final text = request.text;

    if (text.trim().isEmpty || src == dst) {
      return TranslationResult(
        sourceText: text,
        translatedText: text,
        sourceLang: src,
        targetLang: dst,
        engineId: engineId,
      );
    }

    final sourceHash = _sha256Hex(text);
    final primaryAvailable = await _primaryBackend.isAvailable(
      sourceLang: src,
      targetLang: dst,
    );

    if (primaryAvailable) {
      final cached = await _cacheRepository?.lookup(
        sourceHash: sourceHash,
        sourceLang: src,
        targetLang: dst,
        engine: _primaryBackend.backendId,
      );
      if (cached != null) {
        return TranslationResult(
          sourceText: text,
          translatedText: cached.translatedText,
          sourceLang: src,
          targetLang: dst,
          engineId: _primaryBackend.backendId,
        );
      }

      try {
        final result = await _translateWithPrimaryBackend(
          request,
          src: src,
          dst: dst,
          cancellationToken: cancellationToken,
        );
        await _cacheRepository?.put(
          sourceHash: sourceHash,
          sourceLang: src,
          targetLang: dst,
          sourceText: text,
          translatedText: result.translatedText,
          engine: _primaryBackend.backendId,
        );
        return result;
      } on TranslationCancelledException {
        rethrow;
      } catch (_) {
        // Fall through to GlossaryTranslator when primary NMT fails at runtime.
      }
    }

    cancellationToken?.throwIfCancelled();
    final fallbackEngine = _fallbackTranslator.engineId;
    final cachedFallback = await _cacheRepository?.lookup(
      sourceHash: sourceHash,
      sourceLang: src,
      targetLang: dst,
      engine: fallbackEngine,
    );
    if (cachedFallback != null) {
      return TranslationResult(
        sourceText: text,
        translatedText: cachedFallback.translatedText,
        sourceLang: src,
        targetLang: dst,
        engineId: fallbackEngine,
      );
    }

    final fallbackResult = await _fallbackTranslator.translate(request);
    await _cacheRepository?.put(
      sourceHash: sourceHash,
      sourceLang: src,
      targetLang: dst,
      sourceText: text,
      translatedText: fallbackResult.translatedText,
      engine: fallbackEngine,
    );
    return fallbackResult;
  }

  Future<TranslationResult> _translateWithPrimaryBackend(
    TranslationRequest request, {
    required String src,
    required String dst,
    CancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();

    final normalizedText =
        request.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final lines = normalizedText.split('\n');

    final lineSentenceCounts = <int>[];
    final protectedSentences = <ProtectedText>[];
    final batchInputs = <String>[];
    var preservedRefsCount = 0;

    for (final line in lines) {
      if (line.trim().isEmpty) {
        lineSentenceCounts.add(0);
        continue;
      }

      final segments = _textProtector.segmentSentences(line, lang: src);
      if (segments.isEmpty) {
        lineSentenceCounts.add(0);
        continue;
      }

      lineSentenceCounts.add(segments.length);
      for (final segment in segments) {
        if (request.preservePatentRefs) {
          final prot = _textProtector.protectText(segment);
          protectedSentences.add(prot);
          batchInputs.add(prot.text);
          preservedRefsCount += prot.placeholders.length;
        } else {
          protectedSentences.add(
            ProtectedText(text: segment, originalText: segment),
          );
          batchInputs.add(segment);
        }
      }
    }

    if (batchInputs.isEmpty) {
      return TranslationResult(
        sourceText: request.text,
        translatedText: request.text,
        sourceLang: src,
        targetLang: dst,
        engineId: _primaryBackend.backendId,
      );
    }

    final rawTranslations = await _primaryBackend.translateBatch(
      batchInputs,
      sourceLang: src,
      targetLang: dst,
      cancellationToken: cancellationToken,
    );

    if (rawTranslations.length != batchInputs.length) {
      throw StateError(
        'Backend ${_primaryBackend.backendId} returned '
        '${rawTranslations.length} translations for ${batchInputs.length} inputs.',
      );
    }

    var cursor = 0;
    final rebuiltLines = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final count = lineSentenceCounts[i];
      if (count == 0) {
        rebuiltLines.add(lines[i]);
        continue;
      }

      final lineParts = <String>[];
      for (var j = 0; j < count; j++) {
        final raw = rawTranslations[cursor];
        final prot = protectedSentences[cursor];
        cursor++;
        final restored = request.preservePatentRefs
            ? _textProtector.restoreText(raw, prot)
            : raw;
        lineParts.add(restored);
      }
      rebuiltLines.add(lineParts.join(' '));
    }

    var finalText = rebuiltLines.join('\n');
    var appliedTerms = const <String>[];

    if (request.enforceGlossary) {
      final rules = await _loadEffectiveGlossaryRules(src, dst);
      if (rules.isNotEmpty) {
        final enforced = _textProtector.enforceGlossary(
          request.text,
          finalText,
          rules,
        );
        finalText = enforced.text;
        appliedTerms = enforced.appliedTerms;
      }
    }

    return TranslationResult(
      sourceText: request.text,
      translatedText: finalText,
      sourceLang: src,
      targetLang: dst,
      engineId: _primaryBackend.backendId,
      glossaryTermsApplied: appliedTerms,
      preservedRefsCount: preservedRefsCount,
    );
  }

  Future<List<GlossaryRule>> _loadEffectiveGlossaryRules(
    String src,
    String dst,
  ) async {
    final key = '$src->$dst';
    final cached = _glossaryCache[key];
    if (cached != null) return cached;

    final rules = <GlossaryRule>[..._explicitGlossaryRules];
    if (_dictionary != null) {
      rules.addAll(
        _textProtector.rulesFromDictionary(
          _dictionary,
          sourceLang: src,
          targetLang: dst,
        ),
      );
    }

    if (_packManager != null) {
      final pack = await _packManager.getInstalledPack(
        sourceLang: src,
        targetLang: dst,
      );
      if (pack != null) {
        final sep = Platform.pathSeparator;
        final glossaryFile = File('${pack.directoryPath}${sep}glossary.json');
        if (await glossaryFile.exists()) {
          try {
            final content = await glossaryFile.readAsString();
            rules.addAll(
              _textProtector.parseGlossaryJson(
                content,
                sourceLang: src,
                targetLang: dst,
              ),
            );
          } catch (_) {
            // Ignore malformed optional pack glossary.
          }
        }
      }
    }

    final frozen = List<GlossaryRule>.unmodifiable(rules);
    _glossaryCache[key] = frozen;
    return frozen;
  }

  @override
  Future<Patent> translatePatentFields(
    Patent patent, {
    required String targetLang,
    bool includeClaims = true,
    bool includeDescription = false,
    CancellationToken? cancellationToken,
  }) async {
    cancellationToken?.throwIfCancelled();

    final target = targetLang.trim().toLowerCase();
    final rawLang = patent.language.trim().toLowerCase();
    final sourceLang =
        (rawLang.isNotEmpty && rawLang != 'unknown' && rawLang != 'und')
            ? rawLang
            : _languageDetector.detectPrimary(patent.title, fallback: 'en');

    if (sourceLang == target) {
      return patent;
    }

    final translatedTitle = (await translate(
      TranslationRequest(
        text: patent.title,
        sourceLang: sourceLang,
        targetLang: target,
      ),
      cancellationToken: cancellationToken,
    ))
        .translatedText;

    final translatedAbstract = patent.abstract == null
        ? null
        : await _translateMultiBlockField(
            patent.abstract!,
            sourceLang: sourceLang,
            targetLang: target,
            cancellationToken: cancellationToken,
          );

    final translatedClaims = (!includeClaims || patent.claims == null)
        ? patent.claims
        : await _translateMultiBlockField(
            patent.claims!,
            sourceLang: sourceLang,
            targetLang: target,
            cancellationToken: cancellationToken,
          );

    final translatedDescription =
        (!includeDescription || patent.description == null)
            ? patent.description
            : await _translateMultiBlockField(
                patent.description!,
                sourceLang: sourceLang,
                targetLang: target,
                cancellationToken: cancellationToken,
              );

    return patent.copyWith(
      title: translatedTitle,
      abstract: translatedAbstract,
      claims: translatedClaims,
      description: translatedDescription,
      language: target,
    );
  }

  /// Translates a multi-line/multi-paragraph field block by block so each
  /// paragraph or claim is independently cached by SHA-256 and cancellation
  /// can stop work cleanly between blocks.
  Future<String> _translateMultiBlockField(
    String text, {
    required String sourceLang,
    required String targetLang,
    CancellationToken? cancellationToken,
  }) async {
    if (text.trim().isEmpty) return text;
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final blocks = normalized.split('\n');
    final out = <String>[];

    for (final block in blocks) {
      cancellationToken?.throwIfCancelled();
      if (block.trim().isEmpty) {
        out.add(block);
        continue;
      }
      final result = await translate(
        TranslationRequest(
          text: block,
          sourceLang: sourceLang,
          targetLang: targetLang,
        ),
        cancellationToken: cancellationToken,
      );
      out.add(result.translatedText);
    }

    return out.join('\n');
  }

  static String _sha256Hex(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }

  /// Disposes the underlying [TranslationBackend].
  Future<void> dispose() => _primaryBackend.dispose();
}
