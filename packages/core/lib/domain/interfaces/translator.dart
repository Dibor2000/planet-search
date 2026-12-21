import 'package:meta/meta.dart';

import '../models/patent.dart';

/// Installed offline or remote translation language pair metadata.
@immutable
class LanguagePair {
  const LanguagePair({
    required this.sourceLang,
    required this.targetLang,
    this.version,
  });

  final String sourceLang;
  final String targetLang;
  final String? version;
}

/// Request payload for patent text translation.
@immutable
class TranslationRequest {
  const TranslationRequest({
    required this.text,
    required this.sourceLang,
    required this.targetLang,
    this.preservePatentRefs = true,
    this.enforceGlossary = true,
  });

  final String text;
  final String sourceLang;
  final String targetLang;
  final bool preservePatentRefs;
  final bool enforceGlossary;
}

/// Result returned by a [Translator] engine.
@immutable
class TranslationResult {
  const TranslationResult({
    required this.sourceText,
    required this.translatedText,
    required this.sourceLang,
    required this.targetLang,
    required this.engineId,
    this.glossaryTermsApplied = const <String>[],
    this.preservedRefsCount = 0,
  });

  final String sourceText;
  final String translatedText;
  final String sourceLang;
  final String targetLang;
  final String engineId;
  final List<String> glossaryTermsApplied;
  final int preservedRefsCount;
}

/// Contract for patent text and document translation engines.
abstract interface class Translator {
  String get engineId;

  Future<List<LanguagePair>> getInstalledPacks();

  Future<TranslationResult> translate(TranslationRequest request);

  Future<Patent> translatePatentFields(
    Patent patent, {
    required String targetLang,
    bool includeClaims = true,
  });
}
