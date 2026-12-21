import 'dart:convert';

import 'package:meta/meta.dart';

import '../search/patent_dictionary.dart';

/// Represents a single protected span replaced by an NMT-safe ASCII placeholder.
@immutable
class Placeholder {
  const Placeholder({
    required this.token,
    required this.original,
    required this.category,
    required this.start,
    required this.end,
  });

  final String token;
  final String original;
  final String category;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Placeholder &&
        other.token == token &&
        other.original == original &&
        other.category == category &&
        other.start == start &&
        other.end == end;
  }

  @override
  int get hashCode => Object.hash(token, original, category, start, end);

  @override
  String toString() =>
      'Placeholder(token: $token, original: $original, category: $category)';
}

/// Result of protecting patent-sensitive tokens in a source string.
@immutable
class ProtectedText {
  const ProtectedText({
    required this.text,
    required this.originalText,
    this.placeholders = const <Placeholder>[],
  });

  final String text;
  final String originalText;
  final List<Placeholder> placeholders;

  /// Returns a `token -> original` dictionary for restoration.
  Map<String, String> mapping() {
    return <String, String>{
      for (final p in placeholders) p.token: p.original,
    };
  }
}

/// Verification report checking placeholder survival after MT inference.
@immutable
class PlaceholderReport {
  const PlaceholderReport({
    required this.expected,
    required this.restored,
    this.missing = const <String>[],
    this.extra = const <String>[],
  });

  final int expected;
  final int restored;
  final List<String> missing;
  final List<String> extra;

  bool get isValid => missing.isEmpty && extra.isEmpty;
}

/// Curated patent terminology rule for post-translation enforcement.
@immutable
class GlossaryRule {
  const GlossaryRule({
    required this.source,
    required this.target,
    this.aliases = const <String>[],
    this.domain = 'general',
    this.caseSensitive = false,
  });

  final String source;
  final String target;
  final List<String> aliases;
  final String domain;
  final bool caseSensitive;
}

/// Audit event produced during [PatentTextProtector.enforceGlossary].
@immutable
class GlossaryEnforcementAudit {
  const GlossaryEnforcementAudit({
    required this.source,
    required this.target,
    required this.status,
    this.replacedAlias,
  });

  final String source;
  final String target;
  final String status;
  final String? replacedAlias;
}

/// Result of post-translation glossary enforcement.
@immutable
class GlossaryEnforcementResult {
  const GlossaryEnforcementResult({
    required this.text,
    this.appliedTerms = const <String>[],
    this.auditEvents = const <GlossaryEnforcementAudit>[],
  });

  final String text;
  final List<String> appliedTerms;
  final List<GlossaryEnforcementAudit> auditEvents;
}

/// Deterministic sentence segmentation, placeholder protection, restoration,
/// and post-translation glossary enforcement matching `tools/translator/src/text_protection.py`.
class PatentTextProtector {
  const PatentTextProtector();

  static const String placeholderPrefix = '[[PT';
  static const String placeholderSuffix = ']]';

  static final RegExp _placeholderTokenRe = RegExp(
    r'\[\s*\[\s*PT\s*(\d{4})\s*\]\s*\]',
    caseSensitive: false,
  );

  static const Set<String> _abbreviations = <String>{
    'fig',
    'figs',
    'no',
    'nos',
    'al',
    'approx',
    'wt',
    'vol',
    'mol',
    'pat',
    'appl',
    'pub',
    'ref',
    'refs',
    'sec',
    'eq',
    'eqs',
    'e.g',
    'i.e',
    'u.s',
    'dr',
    'mr',
    'vs',
    'etc',
    'рис',
    'фиг',
    'п',
    'пп',
    'т.е',
    'т.д',
    'т.п',
    'напр',
    'см',
    'гл',
    'ст',
    'др',
    'проф',
    'акад',
  };

  static final RegExp _sentSplitRe = RegExp(
    r'(?<punct>[.!?]+|[。！？]+)\s+(?=(?:["\x27(\[«„]?[A-ZА-ЯЁ0-9\u4e00-\u9fff\u3040-\u30ff\uac00-\ud7af]))',
    unicode: true,
  );

  static final RegExp _leadingClaimNumRe = RegExp(r'(?:^|\n)\s*\d{1,3}$');

  static final RegExp _abbrevTailRe = RegExp(
    r'([A-Za-zА-Яа-яЁё]+(?:\.[A-Za-zА-Яа-яЁё]+)?)$',
  );

  static final RegExp _singleAlphaRe = RegExp(r'^[A-Za-zА-Яа-яЁё]$');
  static final RegExp _digitCharRe = RegExp(r'^\d$');

  static const Set<String> _elements = <String>{
    'H', 'He', 'Li', 'Be', 'B', 'C', 'N', 'O', 'F', 'Ne',
    'Na', 'Mg', 'Al', 'Si', 'P', 'S', 'Cl', 'Ar', 'K', 'Ca',
    'Sc', 'Ti', 'V', 'Cr', 'Mn', 'Fe', 'Co', 'Ni', 'Cu', 'Zn',
    'Ga', 'Ge', 'As', 'Se', 'Br', 'Kr', 'Rb', 'Sr', 'Y', 'Zr',
    'Nb', 'Mo', 'Tc', 'Ru', 'Rh', 'Pd', 'Ag', 'Cd', 'In', 'Sn',
    'Sb', 'Te', 'I', 'Xe', 'Cs', 'Ba', 'La', 'Ce', 'Pr', 'Nd',
    'Pm', 'Sm', 'Eu', 'Gd', 'Tb', 'Dy', 'Ho', 'Er', 'Tm', 'Yb',
    'Lu', 'Hf', 'Ta', 'W', 'Re', 'Os', 'Ir', 'Pt', 'Au', 'Hg',
    'Tl', 'Pb', 'Bi', 'Po', 'At', 'Rn', 'Fr', 'Ra', 'Ac', 'Th',
    'Pa', 'U', 'Np', 'Pu', 'Am', 'Cm', 'Bk', 'Cf', 'Es', 'Fm',
  };

  static const Set<String> _commonNoDigitFormulas = <String>{
    'NaCl', 'KCl', 'HCl', 'HBr', 'HF', 'HI', 'NaOH', 'KOH', 'LiOH',
    'SiC', 'GaAs', 'GaN', 'InP', 'BN', 'TiN', 'AlN', 'ZnO', 'CuO',
    'MgO', 'FeO', 'CaO', 'BaO', 'LiF', 'NaF', 'KF', 'AgCl', 'AgBr',
    'CO', 'NO', 'SO', 'CN',
  };

  // 1. Math / LaTeX / Equations / Physical measurement expressions
  static final RegExp _latexRe = RegExp(r'\$\$[^$]+\$\$|\$[^$\n]+\$');

  static final RegExp _equationRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9])'
    r'(?:[A-Za-zα-ωΑ-Ω][A-Za-z0-9_]*\([^)\n]{1,24}\)|[A-Za-zα-ωΑ-Ω](?:_[A-Za-z0-9]+)?)'
    r'\s*(?:=|<=|>=|!=|≤|≥|≈|±)\s*'
    r'[^\s,;.)\]]+(?:\s*[+\-*/^]\s*[^\s,;.)\]]+)*',
  );

  static final RegExp _rangeOrUnitRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9_])'
    r'(?:\d+(?:[.,]\d+)?\s*(?:[-–—~±]|to|до)\s*\d+(?:[.,]\d+)?\s*(?:°C|°F|K|%|wt\.?%|mol\.?%|nm|µm|μm|mm|cm|m|km|mg|g|kg|ml|L|Hz|kHz|MHz|GHz|V|kV|mV|A|mA|W|kW|MW|Pa|kPa|MPa|GPa|bar|rpm|h|min|s|ms))'
    r'|'
    r'(?:\d+(?:[.,]\d+)?\s*(?:°C|°F|wt\.?%|mol\.?%|µm|μm|MHz|GHz|MPa|GPa|kV|mA|kW|MW))',
  );

  // 2. Chemical formulas
  static final RegExp _chemCandidateRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9])'
    r'(?:[A-Z][a-z]?\d*|\([A-Za-z0-9]+\)\d*){2,}'
    r'(?:[+-]|\^\d*[+-])?'
    r'(?![A-Za-zА-Яа-яЁё0-9])',
  );

  static final RegExp _singleElementSubscriptRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9])(?:H2|O2|N2|Cl2|Br2|F2|I2|S8|O3|D2|T2)(?![A-Za-zА-Яа-яЁё0-9])',
  );

  // 3. Figure references: "fig. 2", "Fig. 1A", "FIGS. 3-5", "фиг. 1", "рис. 2а"
  static final RegExp _figureRefRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё])'
    r'(?:figs?\.?|figures?|фиг\.?|рис\.?)'
    r'\s*\d+[A-Za-zА-Яа-яЁё]?(?:[\x27′]|\s*[-–—,/иand]+\s*\d+[A-Za-zА-Яа-яЁё]?[\x27′]?)*',
    caseSensitive: false,
  );

  // 4. Leading claim numbers ("1. A method...", "12. Способ...")
  static final RegExp _leadingClaimRe = RegExp(
    r'(?:(?<=^)|(?<=\n))(?<num>\d{1,3}\.)(?=\s+[A-ZА-ЯЁ])',
  );

  // 5. Claim reference numerals inside "claim 1", "claims 1 to 3", "п. 1", "пп. 1-3"
  static final RegExp _claimNumRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё])'
    r'(?:claims?|пункт(?:у|а|е|ом|ов|ами|ах)?|пп?\.?)'
    r'\s+'
    r'(?<num>\d+(?:\s*(?:[-–—,/]|to|and|or|и|или|до)\s*\d+)*)',
    caseSensitive: false,
  );

  // 6. Patent reference numerals
  static final RegExp _parenRefNumRe = RegExp(
    r'\(\s*\d{1,4}[A-Za-zА-Яа-яЁё]?(?:[\x27′])?(?:\s*[,;]\s*\d{1,4}[A-Za-zА-Яа-яЁё]?(?:[\x27′])?)*\s*\)',
  );

  static final RegExp _alphanumRefRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9\-])\d{1,4}[a-zа-яё][\x27′]?(?![A-Za-zА-Яа-яЁё0-9])',
  );

  static final RegExp _contextRefNumRe = RegExp(
    r'(?<![A-Za-zА-Яа-яЁё0-9])'
    r'(?:[A-Za-zА-Яа-яЁё]{3,})'
    r'\s+'
    r'(?<num>\d{1,4}(?:[\x27′])?(?:\s*,\s*\d{1,4}(?:[\x27′])?)*)'
    r'(?!(?:\s*(?:°C|°F|%|wt|mol|nm|µm|μm|mm|cm|m|km|mg|g|kg|ml|L|Hz|kHz|MHz|GHz|V|kV|mV|A|mA|W|kW|MW|Pa|kPa|MPa|GPa|bar|rpm|h|min|s|ms|years?|months?|days?|лет|год|г\.))(?![A-Za-zА-Яа-яЁё0-9_]))'
    r'(?![.\d])',
  );

  static final RegExp _bareNumeralRe = RegExp(
    r'^\s*(?<num>\d{1,4}[A-Za-zА-Яа-яЁё]?[\x27′]?)\s*$',
  );

  static bool _endsWithAbbreviation(String prefix) {
    final tailMatch = _abbrevTailRe.firstMatch(prefix);
    if (tailMatch == null) return false;
    final token = tailMatch.group(1)!.toLowerCase();
    if (_abbreviations.contains(token)) return true;
    if (token.length == 1 && _singleAlphaRe.hasMatch(token)) return true;
    return false;
  }

  /// Splits patent text into sentences while respecting abbreviations and claim numbers.
  List<String> segmentSentences(String text, {String lang = 'en'}) {
    if (text.trim().isEmpty) return const <String>[];

    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final paragraphs = normalized
        .split(RegExp(r'\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList(growable: false);

    final sentences = <String>[];
    final lowerLang = lang.trim().toLowerCase();

    for (final para in paragraphs) {
      if (lowerLang == 'zh' || lowerLang == 'ja') {
        final parts = para.split(RegExp(r'(?<=[。！？])\s*'));
        for (final part in parts) {
          final trimmed = part.trim();
          if (trimmed.isNotEmpty) {
            sentences.add(trimmed);
          }
        }
        continue;
      }

      var lastIdx = 0;
      for (final match in _sentSplitRe.allMatches(para)) {
        final punct = match.namedGroup('punct')!;
        final punctStart = match.start;
        final punctEnd = punctStart + punct.length;
        final prefix = para.substring(lastIdx, punctStart);
        final fullPrefix = para.substring(0, punctStart);

        if (punct == '.') {
          final afterChar =
              punctEnd < para.length ? para.substring(punctEnd, punctEnd + 1) : '';
          if (prefix.isNotEmpty &&
              _digitCharRe.hasMatch(prefix[prefix.length - 1]) &&
              afterChar.isNotEmpty &&
              _digitCharRe.hasMatch(afterChar)) {
            continue;
          }
          if (_leadingClaimNumRe.hasMatch(fullPrefix)) {
            continue;
          }
          if (_endsWithAbbreviation(prefix)) {
            continue;
          }
        }

        final segment = para.substring(lastIdx, punctEnd).trim();
        if (segment.isNotEmpty) {
          sentences.add(segment);
        }
        lastIdx = match.end;
      }

      final tail = para.substring(lastIdx).trim();
      if (tail.isNotEmpty) {
        sentences.add(tail);
      }
    }

    return List<String>.unmodifiable(sentences);
  }

  static bool _isValidChemicalFormula(String token) {
    if (_commonNoDigitFormulas.contains(token)) return true;
    final hasDigit = RegExp(r'\d').hasMatch(token);
    final hasCharge = token.endsWith('+') || token.endsWith('-');
    final hasParen = token.contains('(') && token.contains(')');
    if (!hasDigit && !hasCharge && !hasParen) {
      return false;
    }

    final stripped = token.replaceAll(RegExp(r'[\d()+\-^]'), '');
    if (stripped.isEmpty) return false;
    final parts = RegExp(r'[A-Z][a-z]?')
        .allMatches(stripped)
        .map((m) => m.group(0)!)
        .toList(growable: false);
    if (parts.join() != stripped) return false;
    return parts.every(_elements.contains);
  }

  static bool _overlaps(int start, int end, List<(int, int)> occupied) {
    for (final (os, oe) in occupied) {
      if (start < oe && end > os) return true;
    }
    return false;
  }

  /// Replaces patent-sensitive tokens with deterministic ASCII placeholders
  /// (`[[PT0001]]`, `[[PT0002]]`, ...) for safe NMT translation.
  ProtectedText protectText(
    String text, {
    bool protectClaims = true,
    bool protectFigures = true,
    bool protectNumerals = true,
    bool protectChemicals = true,
    bool protectMath = true,
  }) {
    if (text.isEmpty) {
      return ProtectedText(text: '', originalText: text);
    }

    final candidates = <(int, int, String)>[];
    final occupied = <(int, int)>[];

    void addSpan(int start, int end, String category) {
      if (start >= end) return;
      if (_overlaps(start, end, occupied)) return;
      occupied.add((start, end));
      candidates.add((start, end, category));
    }

    if (protectMath) {
      for (final m in _latexRe.allMatches(text)) {
        addSpan(m.start, m.end, 'math_expr');
      }
      for (final m in _equationRe.allMatches(text)) {
        addSpan(m.start, m.end, 'math_expr');
      }
      for (final m in _rangeOrUnitRe.allMatches(text)) {
        addSpan(m.start, m.end, 'math_expr');
      }
    }

    if (protectChemicals) {
      for (final m in _chemCandidateRe.allMatches(text)) {
        if (_isValidChemicalFormula(m.group(0)!)) {
          addSpan(m.start, m.end, 'chemical_formula');
        }
      }
      for (final m in _singleElementSubscriptRe.allMatches(text)) {
        addSpan(m.start, m.end, 'chemical_formula');
      }
    }

    if (protectFigures) {
      for (final m in _figureRefRe.allMatches(text)) {
        addSpan(m.start, m.end, 'figure_ref');
      }
    }

    if (protectClaims) {
      for (final m in _leadingClaimRe.allMatches(text)) {
        final numText = m.namedGroup('num');
        if (numText != null) {
          addSpan(m.start, m.start + numText.length, 'claim_number');
        }
      }
      for (final m in _claimNumRe.allMatches(text)) {
        final numText = m.namedGroup('num');
        if (numText != null) {
          final numStart = m.end - numText.length;
          addSpan(numStart, m.end, 'claim_number');
        }
      }
    }

    if (protectNumerals) {
      for (final m in _parenRefNumRe.allMatches(text)) {
        addSpan(m.start, m.end, 'ref_numeral');
      }
      for (final m in _alphanumRefRe.allMatches(text)) {
        addSpan(m.start, m.end, 'ref_numeral');
      }
      for (final m in _contextRefNumRe.allMatches(text)) {
        final numText = m.namedGroup('num');
        if (numText == null) continue;
        final trimmed = numText.trim();
        final yearVal = int.tryParse(trimmed);
        if (yearVal != null &&
            RegExp(r'^\d+$').hasMatch(trimmed) &&
            yearVal >= 1900 &&
            yearVal <= 2100) {
          continue;
        }
        final numStart = m.end - numText.length;
        addSpan(numStart, m.end, 'ref_numeral');
      }
      if (candidates.isEmpty) {
        final bare = _bareNumeralRe.firstMatch(text);
        if (bare != null) {
          final numText = bare.namedGroup('num')!;
          final numStart = text.indexOf(numText);
          if (numStart >= 0) {
            addSpan(numStart, numStart + numText.length, 'ref_numeral');
          }
        }
      }
    }

    candidates.sort((a, b) => a.$1.compareTo(b.$1));

    final buffer = StringBuffer();
    final placeholders = <Placeholder>[];
    var cursor = 0;

    for (var idx = 0; idx < candidates.length; idx++) {
      final (start, end, category) = candidates[idx];
      buffer.write(text.substring(cursor, start));
      final padded = (idx + 1).toString().padLeft(4, '0');
      final token = '$placeholderPrefix$padded$placeholderSuffix';
      final original = text.substring(start, end);
      buffer.write(token);
      placeholders.add(
        Placeholder(
          token: token,
          original: original,
          category: category,
          start: start,
          end: end,
        ),
      );
      cursor = end;
    }
    buffer.write(text.substring(cursor));

    return ProtectedText(
      text: buffer.toString(),
      originalText: text,
      placeholders: List<Placeholder>.unmodifiable(placeholders),
    );
  }

  /// Restores placeholder tokens in [translatedText] back to original strings,
  /// tolerating whitespace or casing drift (e.g. `[ [ pt0001 ] ]`).
  String restoreText(String translatedText, ProtectedText protected) {
    return restoreFromMapping(translatedText, protected.mapping());
  }

  /// Restores placeholder tokens from an explicit `token -> original` map.
  String restoreFromMapping(
    String translatedText,
    Map<String, String> mapping,
  ) {
    if (translatedText.isEmpty || mapping.isEmpty) {
      return translatedText;
    }

    var restored = translatedText.replaceAllMapped(_placeholderTokenRe, (m) {
      final canonical = '$placeholderPrefix${m.group(1)}$placeholderSuffix';
      return mapping[canonical] ?? m.group(0)!;
    });

    mapping.forEach((token, original) {
      if (restored.contains(token)) {
        restored = restored.replaceAll(token, original);
      }
    });

    return restored;
  }

  /// Inspects whether all expected placeholders survived translation intact.
  PlaceholderReport verifyPlaceholders(
    String translatedText,
    ProtectedText protected,
  ) {
    final expectedTokens = protected.mapping().keys.toSet();
    final foundTokens = <String>{
      for (final m in _placeholderTokenRe.allMatches(translatedText))
        '$placeholderPrefix${m.group(1)}$placeholderSuffix',
    };

    final missing = expectedTokens.difference(foundTokens).toList()..sort();
    final extra = foundTokens.difference(expectedTokens).toList()..sort();
    final restored = expectedTokens.intersection(foundTokens).length;

    return PlaceholderReport(
      expected: expectedTokens.length,
      restored: restored,
      missing: List<String>.unmodifiable(missing),
      extra: List<String>.unmodifiable(extra),
    );
  }

  /// Parses glossary entries from a JSON string (supporting both list and dict schemas).
  List<GlossaryRule> parseGlossaryJson(
    String jsonString, {
    String sourceLang = 'en',
    String targetLang = 'ru',
  }) {
    if (jsonString.trim().isEmpty) return const <GlossaryRule>[];
    final decoded = jsonDecode(jsonString);
    final List<dynamic> rawEntries;
    if (decoded is Map<String, dynamic>) {
      rawEntries = (decoded['entries'] as List<dynamic>?) ??
          (decoded['terms'] as List<dynamic>?) ??
          const <dynamic>[];
    } else if (decoded is List<dynamic>) {
      rawEntries = decoded;
    } else {
      throw const FormatException('Unsupported glossary JSON structure.');
    }

    final srcKey = sourceLang.trim().toLowerCase();
    final tgtKey = targetLang.trim().toLowerCase();
    final rules = <GlossaryRule>[];

    for (final item in rawEntries) {
      if (item is! Map<String, dynamic>) continue;
      String? source;
      String? target;
      List<String> aliases = const <String>[];

      if (item.containsKey('source') && item.containsKey('target')) {
        source = item['source']?.toString().trim();
        target = item['target']?.toString().trim();
        final rawAliases = item['aliases'] as List<dynamic>? ?? const <dynamic>[];
        aliases = rawAliases
            .map((a) => a.toString().trim())
            .where((a) => a.isNotEmpty)
            .toList(growable: false);
      } else if (item.containsKey(srcKey) && item.containsKey(tgtKey)) {
        source = item[srcKey]?.toString().trim();
        target = item[tgtKey]?.toString().trim();
        final rawAliases = (item['${tgtKey}Variants'] as List<dynamic>?) ??
            (item['${tgtKey}_aliases'] as List<dynamic>?) ??
            (item['${tgtKey}_synonyms'] as List<dynamic>?) ??
            const <dynamic>[];
        aliases = rawAliases
            .map((a) => a.toString().trim())
            .where((a) => a.isNotEmpty)
            .toList(growable: false);
      }

      if (source == null ||
          source.isEmpty ||
          target == null ||
          target.isEmpty) {
        continue;
      }

      rules.add(
        GlossaryRule(
          source: source,
          target: target,
          aliases: aliases,
          domain: item['domain']?.toString() ?? 'general',
          caseSensitive: item['case_sensitive'] == true ||
              item['caseSensitive'] == true,
        ),
      );
    }

    return List<GlossaryRule>.unmodifiable(rules);
  }

  /// Converts [PatentDictionary] bilingual entries into [GlossaryRule]s.
  List<GlossaryRule> rulesFromDictionary(
    PatentDictionary dictionary, {
    required String sourceLang,
    required String targetLang,
  }) {
    final src = sourceLang.trim().toLowerCase();
    final tgt = targetLang.trim().toLowerCase();
    if (!((src == 'en' && tgt == 'ru') || (src == 'ru' && tgt == 'en'))) {
      return const <GlossaryRule>[];
    }

    final rules = <GlossaryRule>[];
    for (final entry in dictionary.glossaryEntries) {
      final source = src == 'en' ? entry.en : entry.ru;
      final target = src == 'en' ? entry.ru : entry.en;
      final aliases = src == 'en' ? entry.ruVariants : entry.enVariants;
      if (source.trim().isEmpty || target.trim().isEmpty) continue;
      rules.add(
        GlossaryRule(
          source: source,
          target: target,
          aliases: aliases,
          domain: entry.domain,
        ),
      );
    }
    return List<GlossaryRule>.unmodifiable(rules);
  }

  static RegExp _wordBoundaryPattern(String term, bool caseSensitive) {
    final escaped = RegExp.escape(term);
    return RegExp(
      '(?<![\\p{L}\\p{N}_])$escaped(?![\\p{L}\\p{N}_])',
      unicode: true,
      caseSensitive: caseSensitive,
    );
  }

  static String _matchCase(String replacement, String matched) {
    if (matched.length > 1 && matched == matched.toUpperCase() && matched != matched.toLowerCase()) {
      return replacement.toUpperCase();
    }
    if (matched.isNotEmpty && replacement.isNotEmpty) {
      final firstMatched = matched[0];
      final firstRepl = replacement[0];
      if (firstMatched == firstMatched.toUpperCase() &&
          firstMatched != firstMatched.toLowerCase() &&
          firstRepl == firstRepl.toLowerCase() &&
          firstRepl != firstRepl.toUpperCase()) {
        return firstRepl.toUpperCase() + replacement.substring(1);
      }
      if (firstMatched == firstMatched.toLowerCase() &&
          firstMatched != firstMatched.toUpperCase() &&
          firstRepl == firstRepl.toUpperCase() &&
          firstRepl != firstRepl.toLowerCase()) {
        return firstRepl.toLowerCase() + replacement.substring(1);
      }
    }
    return replacement;
  }

  /// Enforces preferred target patent terminology when source terms are present,
  /// replacing known non-preferred aliases while preserving capitalization and
  /// leaving `[[PT...]]` placeholders untouched.
  GlossaryEnforcementResult enforceGlossary(
    String sourceText,
    String translatedText,
    List<GlossaryRule> entries,
  ) {
    if (sourceText.isEmpty || translatedText.isEmpty || entries.isEmpty) {
      return GlossaryEnforcementResult(text: translatedText);
    }

    final ordered = List<GlossaryRule>.from(entries)
      ..sort((a, b) => b.source.length.compareTo(a.source.length));

    var updated = translatedText;
    final events = <GlossaryEnforcementAudit>[];
    final appliedTerms = <String>[];

    for (final entry in ordered) {
      final srcRe = _wordBoundaryPattern(entry.source, entry.caseSensitive);
      if (!srcRe.hasMatch(sourceText)) {
        continue;
      }

      final tgtRe = _wordBoundaryPattern(entry.target, entry.caseSensitive);
      if (tgtRe.hasMatch(updated)) {
        events.add(
          GlossaryEnforcementAudit(
            source: entry.source,
            target: entry.target,
            status: 'present',
          ),
        );
        appliedTerms.add('${entry.source} -> ${entry.target}');
        continue;
      }

      var replaced = false;
      final sortedAliases = List<String>.from(entry.aliases)
        ..sort((a, b) => b.length.compareTo(a.length));

      for (final alias in sortedAliases) {
        if (alias.toLowerCase() == entry.target.toLowerCase()) {
          continue;
        }
        final aliasRe = _wordBoundaryPattern(alias, entry.caseSensitive);
        if (!aliasRe.hasMatch(updated)) {
          continue;
        }

        // Replace outside [[PT...]] placeholders.
        final rebuilt = StringBuffer();
        var cursor = 0;
        for (final ptMatch in _placeholderTokenRe.allMatches(updated)) {
          final segment = updated.substring(cursor, ptMatch.start);
          final segmentNew = segment.replaceAllMapped(
            aliasRe,
            (m) => _matchCase(entry.target, m.group(0)!),
          );
          if (segmentNew != segment) {
            replaced = true;
          }
          rebuilt.write(segmentNew);
          rebuilt.write('$placeholderPrefix${ptMatch.group(1)}$placeholderSuffix');
          cursor = ptMatch.end;
        }
        final tail = updated.substring(cursor);
        final tailNew = tail.replaceAllMapped(
          aliasRe,
          (m) => _matchCase(entry.target, m.group(0)!),
        );
        if (tailNew != tail) {
          replaced = true;
        }
        rebuilt.write(tailNew);
        updated = rebuilt.toString();

        if (replaced) {
          events.add(
            GlossaryEnforcementAudit(
              source: entry.source,
              target: entry.target,
              status: 'enforced',
              replacedAlias: alias,
            ),
          );
          appliedTerms.add('${entry.source} -> ${entry.target}');
          break;
        }
      }

      if (!replaced) {
        events.add(
          GlossaryEnforcementAudit(
            source: entry.source,
            target: entry.target,
            status: 'missing_in_target',
          ),
        );
      }
    }

    return GlossaryEnforcementResult(
      text: updated,
      appliedTerms: List<String>.unmodifiable(appliedTerms),
      auditEvents: List<GlossaryEnforcementAudit>.unmodifiable(events),
    );
  }
}
