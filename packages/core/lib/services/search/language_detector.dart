import 'package:meta/meta.dart';

/// Character script breakdown produced by [LanguageDetector.analyze].
@immutable
class LanguageStats {
  const LanguageStats({
    required this.cyrillicCount,
    required this.latinCount,
    required this.digitCount,
    required this.language,
  });

  final int cyrillicCount;
  final int latinCount;
  final int digitCount;

  /// Detected language code: `'ru'`, `'en'`, `'mixed'`, or `'unknown'`.
  final String language;

  int get totalLetters => cyrillicCount + latinCount;

  double get cyrillicRatio =>
      totalLetters == 0 ? 0.0 : cyrillicCount / totalLetters;

  double get latinRatio => totalLetters == 0 ? 0.0 : latinCount / totalLetters;
}

/// Lightweight script-based language detector for Russian (`'ru'`),
/// English (`'en'`), and mixed queries (`'mixed'`).
class LanguageDetector {
  const LanguageDetector();

  static final RegExp _cyrillicChar = RegExp(r'[\u0400-\u04FF]');
  static final RegExp _latinChar = RegExp(r'[A-Za-z]');
  static final RegExp _digitChar = RegExp(r'[0-9]');

  /// Returns `'ru'`, `'en'`, `'mixed'`, or `'unknown'` for [text].
  String detect(String text) => analyze(text).language;

  /// Returns the primary two-letter language code (`'ru'` or `'en'`),
  /// defaulting to [fallback] when no letters are present.
  String detectPrimary(String text, {String fallback = 'en'}) {
    final stats = analyze(text);
    if (stats.totalLetters == 0) {
      return fallback;
    }
    return stats.cyrillicCount >= stats.latinCount ? 'ru' : 'en';
  }

  /// Counts Cyrillic, Latin, and digit characters in [text] and classifies
  /// the script mix.
  LanguageStats analyze(String text) {
    var cyrillic = 0;
    var latin = 0;
    var digits = 0;

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (_cyrillicChar.hasMatch(ch)) {
        cyrillic++;
      } else if (_latinChar.hasMatch(ch)) {
        latin++;
      } else if (_digitChar.hasMatch(ch)) {
        digits++;
      }
    }

    final total = cyrillic + latin;
    final String language;
    if (total == 0) {
      language = 'unknown';
    } else if (cyrillic > 0 && latin > 0) {
      final minor = cyrillic < latin ? cyrillic : latin;
      final minorRatio = minor / total;
      if (minor >= 2 && minorRatio >= 0.15) {
        language = 'mixed';
      } else {
        language = cyrillic > latin ? 'ru' : 'en';
      }
    } else if (cyrillic > 0) {
      language = 'ru';
    } else {
      language = 'en';
    }

    return LanguageStats(
      cyrillicCount: cyrillic,
      latinCount: latin,
      digitCount: digits,
      language: language,
    );
  }

  /// Returns `true` if [text] contains any Cyrillic characters.
  bool containsCyrillic(String text) => _cyrillicChar.hasMatch(text);

  /// Returns `true` if [text] contains any Latin characters.
  bool containsLatin(String text) => _latinChar.hasMatch(text);
}
