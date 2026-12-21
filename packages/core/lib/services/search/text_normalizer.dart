import 'package:meta/meta.dart';

/// Output of [TextNormalizer.normalize], including cleaned text, filtered tokens,
/// and any extracted patent publication number or IPC/CPC codes.
@immutable
class NormalizedText {
  const NormalizedText({
    required this.original,
    required this.cleaned,
    required this.tokens,
    this.extractedPatentNumber,
    this.extractedIpcCodes = const <String>[],
    this.isExactPhrase = false,
  });

  final String original;
  final String cleaned;
  final List<String> tokens;
  final String? extractedPatentNumber;
  final List<String> extractedIpcCodes;
  final bool isExactPhrase;
}

/// Normalizes patent queries and document text: Unicode `ё->е` folding,
/// punctuation cleanup, stop-word removal, IPC/CPC detection, and patent
/// publication number extraction.
class TextNormalizer {
  const TextNormalizer();

  static const Set<String> _enStopWords = <String>{
    'a',
    'an',
    'and',
    'are',
    'as',
    'at',
    'be',
    'by',
    'for',
    'from',
    'has',
    'have',
    'in',
    'into',
    'is',
    'it',
    'its',
    'of',
    'on',
    'or',
    'such',
    'that',
    'the',
    'their',
    'then',
    'there',
    'these',
    'this',
    'to',
    'was',
    'were',
    'which',
    'with',
  };

  static const Set<String> _ruStopWords = <String>{
    'а',
    'без',
    'более',
    'бы',
    'был',
    'была',
    'были',
    'было',
    'быть',
    'в',
    'во',
    'где',
    'да',
    'для',
    'до',
    'его',
    'ее',
    'если',
    'же',
    'за',
    'и',
    'из',
    'или',
    'им',
    'их',
    'к',
    'как',
    'ко',
    'когда',
    'который',
    'ли',
    'либо',
    'между',
    'на',
    'над',
    'не',
    'него',
    'нее',
    'нет',
    'но',
    'о',
    'об',
    'от',
    'по',
    'под',
    'при',
    'про',
    'с',
    'со',
    'так',
    'также',
    'те',
    'тем',
    'то',
    'того',
    'той',
    'только',
    'том',
    'у',
    'что',
    'чтобы',
    'это',
    'этот',
  };

  static final RegExp _patentNumberPattern = RegExp(
    r'\b(EP|US|WO|RU|CN|JP|KR|DE|FR|GB|EA|SU|CA|AU|BR|IN)[\s.\-/]*(\d{1,4}(?:[\s.,\-/]*\d+)+|\d{4,12})(?:[\s.\-/]*([A-Z]\d?))?\b',
    caseSensitive: false,
  );

  static final RegExp _ipcPattern = RegExp(
    r'\b([A-H]\d{2}[A-Z](?:\s*\d+/\d+)?)\b',
    caseSensitive: false,
  );

  static final RegExp _nonWordChars = RegExp(r'[^\p{L}\p{N}\s]+', unicode: true);
  static final RegExp _whitespace = RegExp(r'\s+');

  /// Normalizes a raw publication number into compact uppercase form
  /// (e.g. `'EP 3.910.531 A1'` -> `'EP3910531A1'`).
  static String normalizePatentNumber(String raw) {
    return raw.trim().toUpperCase().replaceAll(RegExp(r'[\s.,\-_/]+'), '');
  }

  /// Extracts a normalized patent publication number from [input], or `null`
  /// if none is found.
  static String? extractPatentNumber(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;

    final match = _patentNumberPattern.firstMatch(trimmed);
    if (match == null) return null;

    final country = match.group(1)!.toUpperCase();
    final digits = match.group(2)!.replaceAll(RegExp(r'[\s.,\-/]+'), '');
    if (digits.length < 4 || digits.length > 12) {
      return null;
    }
    final kind = match.group(3)?.toUpperCase() ?? '';
    return '$country$digits$kind';
  }

  /// Extracts normalized IPC/CPC codes (e.g. `'H01M10/052'` or `'G06N'`) from [input].
  static List<String> extractIpcCodes(String input) {
    final seen = <String>{};
    final codes = <String>[];
    for (final match in _ipcPattern.allMatches(input)) {
      final raw = match.group(1)!.toUpperCase().replaceAll(RegExp(r'\s+'), '');
      if (seen.add(raw)) {
        codes.add(raw);
      }
    }
    return List<String>.unmodifiable(codes);
  }

  /// Cleans and tokenizes [input].
  ///
  /// When [removeStopWords] is `true`, common RU/EN stop words are removed
  /// unless all tokens in the query are stop words.
  NormalizedText normalize(
    String input, {
    bool removeStopWords = true,
  }) {
    final trimmed = input.trim();
    final isExactPhrase = trimmed.length >= 2 &&
        ((trimmed.startsWith('"') && trimmed.endsWith('"')) ||
            (trimmed.startsWith('«') && trimmed.endsWith('»')));

    final extractedNumber = extractPatentNumber(trimmed);
    final extractedIpcs = extractIpcCodes(trimmed);

    final folded = trimmed
        .replaceAll('ё', 'е')
        .replaceAll('Ё', 'Е')
        .toLowerCase();

    final cleaned = folded
        .replaceAll(_nonWordChars, ' ')
        .replaceAll(_whitespace, ' ')
        .trim();

    if (cleaned.isEmpty) {
      return NormalizedText(
        original: input,
        cleaned: '',
        tokens: const <String>[],
        extractedPatentNumber: extractedNumber,
        extractedIpcCodes: extractedIpcs,
        isExactPhrase: isExactPhrase,
      );
    }

    final rawTokens = cleaned.split(' ').where((t) => t.isNotEmpty).toList();
    final filtered = removeStopWords
        ? rawTokens
            .where((t) => !_enStopWords.contains(t) && !_ruStopWords.contains(t))
            .toList(growable: false)
        : rawTokens;

    final effectiveTokens = filtered.isNotEmpty ? filtered : rawTokens;

    return NormalizedText(
      original: input,
      cleaned: cleaned,
      tokens: List<String>.unmodifiable(effectiveTokens),
      extractedPatentNumber: extractedNumber,
      extractedIpcCodes: extractedIpcs,
      isExactPhrase: isExactPhrase,
    );
  }

  /// Convenience helper returning normalized tokens for a text string.
  List<String> tokenize(String input, {bool removeStopWords = true}) {
    return normalize(input, removeStopWords: removeStopWords).tokens;
  }
}
