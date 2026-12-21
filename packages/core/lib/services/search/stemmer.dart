import 'language_detector.dart';

/// Pure-Dart Russian and English stemmer/lemmatizer combining the Snowball
/// Russian algorithm, a Porter-style English stemmer, and irregular patent
/// vocabulary normalization.
class RuEnLemmatizer {
  const RuEnLemmatizer({
    LanguageDetector languageDetector = const LanguageDetector(),
  }) : _languageDetector = languageDetector;

  final LanguageDetector _languageDetector;

  static const Map<String, String> _enIrregulars = <String, String>{
    'analyses': 'analysi',
    'analysis': 'analysi',
    'antennas': 'antenna',
    'antennae': 'antenna',
    'axes': 'axi',
    'batteries': 'batteri',
    'battery': 'batteri',
    'children': 'child',
    'matrices': 'matrix',
    'matrix': 'matrix',
    'indices': 'index',
    'index': 'index',
    'vertices': 'vertex',
    'vertex': 'vertex',
    'spectra': 'spectrum',
    'spectrum': 'spectrum',
    'media': 'medium',
    'data': 'data',
    'criteria': 'criterion',
    'phenomena': 'phenomenon',
    'mice': 'mouse',
    'teeth': 'tooth',
    'feet': 'foot',
    'geese': 'goose',
    'men': 'man',
    'women': 'woman',
  };

  static const Map<String, String> _ruIrregulars = <String, String>{
    'дети': 'ребен',
    'люди': 'человек',
    'сетей': 'сет',
    'сети': 'сет',
    'сеть': 'сет',
    'сетью': 'сет',
    'сетями': 'сет',
    'сетям': 'сет',
    'сетях': 'сет',
  };

  static final RegExp _ruVowel = RegExp(r'[аеиоуыэюя]');
  static final RegExp _ruNonVowelAfterVowel = RegExp(r'[аеиоуыэюя][^аеиоуыэюя]');

  // Snowball Russian endings (ordered longest-first within each group).
  static const List<String> _ruPerfectiveGerund1 = <String>[
    'вшись',
    'вши',
    'в',
  ];
  static const List<String> _ruPerfectiveGerund2 = <String>[
    'ившись',
    'ывшись',
    'ивши',
    'ывши',
    'ив',
    'ыв',
  ];
  static const List<String> _ruAdjective = <String>[
    'ими',
    'ыми',
    'его',
    'ого',
    'ему',
    'ому',
    'ее',
    'ие',
    'ое',
    'ые',
    'ей',
    'ий',
    'ой',
    'ый',
    'ем',
    'им',
    'ом',
    'ым',
    'их',
    'ых',
    'ую',
    'юю',
    'ая',
    'яя',
    'ою',
    'ею',
  ];
  static const List<String> _ruParticiple1 = <String>[
    'ем',
    'нн',
    'вш',
    'ющ',
    'щ',
  ];
  static const List<String> _ruParticiple2 = <String>[
    'ивш',
    'ывш',
    'ующ',
  ];
  static const List<String> _ruReflexive = <String>['ся', 'сь'];
  static const List<String> _ruVerb1 = <String>[
    'анна',
    'анно',
    'анны',
    'анн',
    'ете',
    'ите',
    'йте',
    'ешь',
    'нно',
    'ла',
    'на',
    'ли',
    'ем',
    'ло',
    'но',
    'ет',
    'ют',
    'ны',
    'ть',
    'й',
    'л',
    'н',
  ];
  static const List<String> _ruVerb2 = <String>[
    'ейте',
    'уйте',
    'ила',
    'ыла',
    'ена',
    'ите',
    'или',
    'ыли',
    'ило',
    'ыло',
    'ено',
    'ует',
    'уют',
    'ены',
    'ить',
    'ыть',
    'ишь',
    'ей',
    'уй',
    'ил',
    'ыл',
    'им',
    'ым',
    'ен',
    'ят',
    'ит',
    'ыт',
    'ю',
  ];
  static const List<String> _ruNoun = <String>[
    'иями',
    'ями',
    'ами',
    'ией',
    'иям',
    'ием',
    'иях',
    'ев',
    'ов',
    'ие',
    'ье',
    'еи',
    'ии',
    'ей',
    'ой',
    'ий',
    'ям',
    'ем',
    'ам',
    'ом',
    'ах',
    'ях',
    'ию',
    'ью',
    'ия',
    'ья',
    'а',
    'е',
    'и',
    'о',
    'у',
    'ы',
    'ь',
    'ю',
    'я',
  ];
  static const List<String> _ruSuperlative = <String>['ейше', 'ейш'];
  static const List<String> _ruDerivational = <String>['ость', 'ост'];

  /// Lemmatizes/stems a single [token] using [languageHint] (`'ru'` or `'en'`)
  /// or automatic script detection when omitted.
  String lemmatizeToken(String token, {String? languageHint}) {
    final lower = token.trim().toLowerCase().replaceAll('ё', 'е');
    if (lower.length <= 2) {
      return lower;
    }

    final lang = languageHint == 'ru' || languageHint == 'en'
        ? languageHint!
        : (_languageDetector.containsCyrillic(lower) ? 'ru' : 'en');

    if (lang == 'ru') {
      return stemRu(lower);
    }
    return stemEn(lower);
  }

  /// Lemmatizes a sequence of [tokens] into stems, preserving order.
  List<String> lemmatizeTokens(
    Iterable<String> tokens, {
    String? languageHint,
  }) {
    return List<String>.unmodifiable(
      tokens.map((t) => lemmatizeToken(t, languageHint: languageHint)),
    );
  }

  /// Lemmatizes and returns unique stems in order.
  List<String> uniqueLemmas(
    Iterable<String> tokens, {
    String? languageHint,
  }) {
    final seen = <String>{};
    final result = <String>[];
    for (final token in tokens) {
      final lemma = lemmatizeToken(token, languageHint: languageHint);
      if (lemma.isNotEmpty && seen.add(lemma)) {
        result.add(lemma);
      }
    }
    return List<String>.unmodifiable(result);
  }

  /// Russian Snowball stemmer.
  String stemRu(String input) {
    final word = input.trim().toLowerCase().replaceAll('ё', 'е');
    if (word.length <= 2) return word;

    final irregular = _ruIrregulars[word];
    if (irregular != null) return irregular;

    final firstVowel = _ruVowel.firstMatch(word);
    if (firstVowel == null) return word;
    final rvStart = firstVowel.end;
    if (rvStart >= word.length) return word;

    var r1Start = word.length;
    final r1Match = _ruNonVowelAfterVowel.firstMatch(word);
    if (r1Match != null) {
      r1Start = r1Match.end;
    }

    var r2Start = word.length;
    if (r1Start < word.length) {
      final r2Match =
          _ruNonVowelAfterVowel.firstMatch(word.substring(r1Start));
      if (r2Match != null) {
        r2Start = r1Start + r2Match.end;
      }
    }

    var rv = word.substring(rvStart);
    final prefix = word.substring(0, rvStart);

    // Step 1: Perfective gerund, reflexive, adjective/participle, verb, or noun.
    var removedGerund = false;
    for (final suffix in _ruPerfectiveGerund2) {
      if (rv.endsWith(suffix)) {
        rv = rv.substring(0, rv.length - suffix.length);
        removedGerund = true;
        break;
      }
    }
    if (!removedGerund) {
      for (final suffix in _ruPerfectiveGerund1) {
        if (rv.endsWith(suffix) && rv.length > suffix.length) {
          final before = rv[rv.length - suffix.length - 1];
          if (before == 'а' || before == 'я') {
            rv = rv.substring(0, rv.length - suffix.length);
            removedGerund = true;
            break;
          }
        }
      }
    }

    if (!removedGerund) {
      for (final suffix in _ruReflexive) {
        if (rv.endsWith(suffix)) {
          rv = rv.substring(0, rv.length - suffix.length);
          break;
        }
      }

      var adjRemoved = false;
      for (final suffix in _ruAdjective) {
        if (rv.endsWith(suffix)) {
          rv = rv.substring(0, rv.length - suffix.length);
          adjRemoved = true;
          break;
        }
      }

      if (adjRemoved) {
        var partRemoved = false;
        for (final suffix in _ruParticiple2) {
          if (rv.endsWith(suffix)) {
            rv = rv.substring(0, rv.length - suffix.length);
            partRemoved = true;
            break;
          }
        }
        if (!partRemoved) {
          for (final suffix in _ruParticiple1) {
            if (rv.endsWith(suffix) && rv.length > suffix.length) {
              final before = rv[rv.length - suffix.length - 1];
              if (before == 'а' || before == 'я') {
                rv = rv.substring(0, rv.length - suffix.length);
                break;
              }
            }
          }
        }
      } else {
        var verbRemoved = false;
        for (final suffix in _ruVerb2) {
          if (rv.endsWith(suffix)) {
            rv = rv.substring(0, rv.length - suffix.length);
            verbRemoved = true;
            break;
          }
        }
        if (!verbRemoved) {
          for (final suffix in _ruVerb1) {
            if (rv.endsWith(suffix) && rv.length > suffix.length) {
              final before = rv[rv.length - suffix.length - 1];
              if (before == 'а' || before == 'я') {
                rv = rv.substring(0, rv.length - suffix.length);
                verbRemoved = true;
                break;
              }
            }
          }
        }

        if (!verbRemoved) {
          for (final suffix in _ruNoun) {
            if (rv.endsWith(suffix)) {
              rv = rv.substring(0, rv.length - suffix.length);
              break;
            }
          }
        }
      }
    }

    // Step 2: trailing 'и'
    if (rv.endsWith('и')) {
      rv = rv.substring(0, rv.length - 1);
    }

    // Step 3: derivational in R2
    var stem = '$prefix$rv';
    if (stem.length > r2Start) {
      final r2Part = stem.substring(r2Start);
      for (final suffix in _ruDerivational) {
        if (r2Part.endsWith(suffix)) {
          stem = stem.substring(0, stem.length - suffix.length);
          break;
        }
      }
    }

    // Step 4: superlative / undouble 'н' / trailing 'ь'
    if (stem.length > rvStart) {
      var tail = stem.substring(rvStart);
      var superlativeRemoved = false;
      for (final suffix in _ruSuperlative) {
        if (tail.endsWith(suffix)) {
          tail = tail.substring(0, tail.length - suffix.length);
          superlativeRemoved = true;
          break;
        }
      }
      if (tail.endsWith('нн')) {
        tail = tail.substring(0, tail.length - 1);
      } else if (!superlativeRemoved && tail.endsWith('ь')) {
        tail = tail.substring(0, tail.length - 1);
      }
      stem = '${stem.substring(0, rvStart)}$tail';
    }

    return stem.isEmpty ? word : stem;
  }

  /// English Porter stemmer with patent-domain irregular handling.
  String stemEn(String input) {
    var w = input.trim().toLowerCase();
    if (w.length <= 2) return w;

    final irregular = _enIrregulars[w];
    if (irregular != null) return irregular;

    // Only stem pure ASCII alphabetic words.
    if (!RegExp(r'^[a-z]+$').hasMatch(w)) {
      return w;
    }

    // Step 1a
    if (w.endsWith('sses')) {
      w = w.substring(0, w.length - 2);
    } else if (w.endsWith('ies')) {
      w = w.substring(0, w.length - 2);
    } else if (!w.endsWith('ss') && w.endsWith('s')) {
      w = w.substring(0, w.length - 1);
    }

    // Step 1b
    var step1bExtra = false;
    if (w.endsWith('eed')) {
      final base = w.substring(0, w.length - 3);
      if (_enMeasure(base) > 0) {
        w = w.substring(0, w.length - 1);
      }
    } else if (w.endsWith('ed')) {
      final base = w.substring(0, w.length - 2);
      if (_enContainsVowel(base)) {
        w = base;
        step1bExtra = true;
      }
    } else if (w.endsWith('ing')) {
      final base = w.substring(0, w.length - 3);
      if (_enContainsVowel(base)) {
        w = base;
        step1bExtra = true;
      }
    }

    if (step1bExtra) {
      if (w.endsWith('at') || w.endsWith('bl') || w.endsWith('iz')) {
        w = '${w}e';
      } else if (_enEndsWithDoubleConsonant(w) &&
          !w.endsWith('l') &&
          !w.endsWith('s') &&
          !w.endsWith('z')) {
        w = w.substring(0, w.length - 1);
      } else if (_enMeasure(w) == 1 && _enEndsCvc(w)) {
        w = '${w}e';
      }
    }

    // Step 1c
    if (w.endsWith('y')) {
      final base = w.substring(0, w.length - 1);
      if (_enContainsVowel(base)) {
        w = '${base}i';
      }
    }

    // Step 2
    const step2Map = <String, String>{
      'ational': 'ate',
      'tional': 'tion',
      'enci': 'ence',
      'anci': 'ance',
      'izer': 'ize',
      'bli': 'ble',
      'alli': 'al',
      'entli': 'ent',
      'eli': 'e',
      'ousli': 'ous',
      'ization': 'ize',
      'ation': 'ate',
      'ator': 'ate',
      'alism': 'al',
      'iveness': 'ive',
      'fulness': 'ful',
      'ousness': 'ous',
      'aliti': 'al',
      'iviti': 'ive',
      'biliti': 'ble',
      'logi': 'log',
    };
    for (final entry in step2Map.entries) {
      if (w.endsWith(entry.key)) {
        final base = w.substring(0, w.length - entry.key.length);
        if (_enMeasure(base) > 0) {
          w = '$base${entry.value}';
        }
        break;
      }
    }

    // Step 3
    const step3Map = <String, String>{
      'icate': 'ic',
      'ative': '',
      'alize': 'al',
      'iciti': 'ic',
      'ical': 'ic',
      'ful': '',
      'ness': '',
    };
    for (final entry in step3Map.entries) {
      if (w.endsWith(entry.key)) {
        final base = w.substring(0, w.length - entry.key.length);
        if (_enMeasure(base) > 0) {
          w = '$base${entry.value}';
        }
        break;
      }
    }

    // Step 4
    const step4Suffixes = <String>[
      'ement',
      'ance',
      'ence',
      'able',
      'ible',
      'ment',
      'ant',
      'ent',
      'ism',
      'ate',
      'iti',
      'ous',
      'ive',
      'ize',
      'ion',
      'al',
      'er',
      'ic',
    ];
    for (final suffix in step4Suffixes) {
      if (w.endsWith(suffix)) {
        final base = w.substring(0, w.length - suffix.length);
        if (_enMeasure(base) > 1) {
          if (suffix != 'ion' ||
              base.endsWith('s') ||
              base.endsWith('t')) {
            w = base;
          }
        }
        break;
      }
    }

    // Step 5a
    if (w.endsWith('e')) {
      final base = w.substring(0, w.length - 1);
      final m = _enMeasure(base);
      if (m > 1 || (m == 1 && !_enEndsCvc(base))) {
        w = base;
      }
    }

    // Step 5b
    if (_enMeasure(w) > 1 &&
        _enEndsWithDoubleConsonant(w) &&
        w.endsWith('l')) {
      w = w.substring(0, w.length - 1);
    }

    return w;
  }

  static bool _isEnConsonant(String word, int index) {
    final ch = word[index];
    if (ch == 'a' || ch == 'e' || ch == 'i' || ch == 'o' || ch == 'u') {
      return false;
    }
    if (ch == 'y') {
      return index == 0 ? true : !_isEnConsonant(word, index - 1);
    }
    return true;
  }

  static int _enMeasure(String word) {
    var m = 0;
    var i = 0;
    final n = word.length;
    while (i < n && _isEnConsonant(word, i)) {
      i++;
    }
    while (i < n) {
      while (i < n && !_isEnConsonant(word, i)) {
        i++;
      }
      if (i >= n) break;
      m++;
      while (i < n && _isEnConsonant(word, i)) {
        i++;
      }
    }
    return m;
  }

  static bool _enContainsVowel(String word) {
    for (var i = 0; i < word.length; i++) {
      if (!_isEnConsonant(word, i)) return true;
    }
    return false;
  }

  static bool _enEndsWithDoubleConsonant(String word) {
    if (word.length < 2) return false;
    final last = word.length - 1;
    return word[last] == word[last - 1] && _isEnConsonant(word, last);
  }

  static bool _enEndsCvc(String word) {
    final len = word.length;
    if (len < 3) return false;
    if (!_isEnConsonant(word, len - 1) ||
        _isEnConsonant(word, len - 2) ||
        !_isEnConsonant(word, len - 3)) {
      return false;
    }
    final last = word[len - 1];
    return last != 'w' && last != 'x' && last != 'y';
  }
}
