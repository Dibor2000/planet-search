import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import 'stemmer.dart';
import 'text_normalizer.dart';

/// Bilingual RU<->EN patent glossary entry loaded from `patent_glossary_ru_en.json`.
@immutable
class GlossaryEntry {
  const GlossaryEntry({
    required this.id,
    required this.en,
    required this.ru,
    required this.domain,
    required this.pos,
    this.enVariants = const <String>[],
    this.ruVariants = const <String>[],
    this.notes,
    this.ipcHints = const <String>[],
  });

  factory GlossaryEntry.fromJson(Map<String, dynamic> json) {
    return GlossaryEntry(
      id: json['id'] as String,
      en: json['en'] as String,
      ru: json['ru'] as String,
      domain: json['domain'] as String? ?? 'general',
      pos: json['pos'] as String? ?? 'noun',
      enVariants: _readStringList(json['enVariants']),
      ruVariants: _readStringList(json['ruVariants']),
      notes: json['notes'] as String?,
      ipcHints: _readStringList(json['ipcHints']),
    );
  }

  final String id;
  final String en;
  final String ru;
  final String domain;
  final String pos;
  final List<String> enVariants;
  final List<String> ruVariants;
  final String? notes;
  final List<String> ipcHints;
}

/// Monolingual synonym group loaded from `synonyms_en.json` or `synonyms_ru.json`.
@immutable
class SynonymGroup {
  const SynonymGroup({
    required this.id,
    required this.language,
    required this.canonical,
    required this.domain,
    required this.terms,
    this.weight = 1.0,
  });

  factory SynonymGroup.fromJson(
    Map<String, dynamic> json, {
    String? language,
  }) {
    return SynonymGroup(
      id: json['id'] as String,
      language: (json['language'] as String?) ?? language ?? 'en',
      canonical: json['canonical'] as String,
      domain: json['domain'] as String? ?? 'general',
      terms: _readStringList(json['terms']),
      weight: (json['weight'] as num?)?.toDouble() ?? 1.0,
    );
  }

  final String id;
  final String language;
  final String canonical;
  final String domain;
  final List<String> terms;
  final double weight;
}

/// IPC/CPC classification entry loaded from `ipc_cpc_index.json`.
@immutable
class IpcCpcEntry {
  const IpcCpcEntry({
    required this.id,
    required this.code,
    required this.level,
    required this.section,
    required this.system,
    required this.titleEn,
    required this.titleRu,
    this.parentCode,
    this.keywordsEn = const <String>[],
    this.keywordsRu = const <String>[],
  });

  factory IpcCpcEntry.fromJson(Map<String, dynamic> json) {
    return IpcCpcEntry(
      id: json['id'] as String,
      code: json['code'] as String,
      level: json['level'] as String,
      section: json['section'] as String,
      parentCode: json['parentCode'] as String?,
      system: json['system'] as String? ?? 'IPC/CPC',
      titleEn: json['titleEn'] as String,
      titleRu: json['titleRu'] as String,
      keywordsEn: _readStringList(json['keywordsEn']),
      keywordsRu: _readStringList(json['keywordsRu']),
    );
  }

  final String id;
  final String code;
  final String level;
  final String section;
  final String? parentCode;
  final String system;
  final String titleEn;
  final String titleRu;
  final List<String> keywordsEn;
  final List<String> keywordsRu;
}

/// In-memory indexed store of bilingual patent glossary entries, RU/EN synonym
/// groups, and IPC/CPC classification metadata.
class PatentDictionary {
  PatentDictionary({
    List<GlossaryEntry> glossaryEntries = const <GlossaryEntry>[],
    List<SynonymGroup> synonymGroupsEn = const <SynonymGroup>[],
    List<SynonymGroup> synonymGroupsRu = const <SynonymGroup>[],
    List<IpcCpcEntry> ipcCpcEntries = const <IpcCpcEntry>[],
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer lemmatizer = const RuEnLemmatizer(),
  })  : glossaryEntries = List<GlossaryEntry>.unmodifiable(glossaryEntries),
        synonymGroupsEn = List<SynonymGroup>.unmodifiable(synonymGroupsEn),
        synonymGroupsRu = List<SynonymGroup>.unmodifiable(synonymGroupsRu),
        ipcCpcEntries = List<IpcCpcEntry>.unmodifiable(ipcCpcEntries),
        _normalizer = normalizer,
        _lemmatizer = lemmatizer {
    _buildIndices();
  }

  factory PatentDictionary.empty() => PatentDictionary();

  /// Loads dictionary bundles from raw JSON strings.
  factory PatentDictionary.fromJsonStrings({
    String? glossaryJson,
    String? synonymsEnJson,
    String? synonymsRuJson,
    String? ipcCpcJson,
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer lemmatizer = const RuEnLemmatizer(),
  }) {
    final glossary = <GlossaryEntry>[];
    if (glossaryJson != null && glossaryJson.trim().isNotEmpty) {
      final decoded = jsonDecode(glossaryJson) as Map<String, dynamic>;
      final entries = decoded['entries'] as List<dynamic>? ?? const <dynamic>[];
      for (final raw in entries) {
        glossary.add(GlossaryEntry.fromJson(raw as Map<String, dynamic>));
      }
    }

    final synEn = <SynonymGroup>[];
    if (synonymsEnJson != null && synonymsEnJson.trim().isNotEmpty) {
      final decoded = jsonDecode(synonymsEnJson) as Map<String, dynamic>;
      final lang = decoded['language'] as String? ?? 'en';
      final groups = decoded['groups'] as List<dynamic>? ?? const <dynamic>[];
      for (final raw in groups) {
        synEn.add(
          SynonymGroup.fromJson(raw as Map<String, dynamic>, language: lang),
        );
      }
    }

    final synRu = <SynonymGroup>[];
    if (synonymsRuJson != null && synonymsRuJson.trim().isNotEmpty) {
      final decoded = jsonDecode(synonymsRuJson) as Map<String, dynamic>;
      final lang = decoded['language'] as String? ?? 'ru';
      final groups = decoded['groups'] as List<dynamic>? ?? const <dynamic>[];
      for (final raw in groups) {
        synRu.add(
          SynonymGroup.fromJson(raw as Map<String, dynamic>, language: lang),
        );
      }
    }

    final ipc = <IpcCpcEntry>[];
    if (ipcCpcJson != null && ipcCpcJson.trim().isNotEmpty) {
      final decoded = jsonDecode(ipcCpcJson) as Map<String, dynamic>;
      final entries = decoded['entries'] as List<dynamic>? ?? const <dynamic>[];
      for (final raw in entries) {
        ipc.add(IpcCpcEntry.fromJson(raw as Map<String, dynamic>));
      }
    }

    return PatentDictionary(
      glossaryEntries: glossary,
      synonymGroupsEn: synEn,
      synonymGroupsRu: synRu,
      ipcCpcEntries: ipc,
      normalizer: normalizer,
      lemmatizer: lemmatizer,
    );
  }

  /// Loads all four dictionary JSON files from [directory].
  static Future<PatentDictionary> fromDirectory(
    Directory directory, {
    TextNormalizer normalizer = const TextNormalizer(),
    RuEnLemmatizer lemmatizer = const RuEnLemmatizer(),
  }) async {
    Future<String?> readOptional(String fileName) async {
      final sep = Platform.pathSeparator;
      final path = directory.path.endsWith(sep)
          ? '${directory.path}$fileName'
          : '${directory.path}$sep$fileName';
      final file = File(path);
      if (!await file.exists()) {
        return null;
      }
      return file.readAsString();
    }

    final results = await Future.wait(<Future<String?>>[
      readOptional('patent_glossary_ru_en.json'),
      readOptional('synonyms_en.json'),
      readOptional('synonyms_ru.json'),
      readOptional('ipc_cpc_index.json'),
    ]);

    return PatentDictionary.fromJsonStrings(
      glossaryJson: results[0],
      synonymsEnJson: results[1],
      synonymsRuJson: results[2],
      ipcCpcJson: results[3],
      normalizer: normalizer,
      lemmatizer: lemmatizer,
    );
  }

  final List<GlossaryEntry> glossaryEntries;
  final List<SynonymGroup> synonymGroupsEn;
  final List<SynonymGroup> synonymGroupsRu;
  final List<IpcCpcEntry> ipcCpcEntries;
  final TextNormalizer _normalizer;
  final RuEnLemmatizer _lemmatizer;

  final Map<String, List<GlossaryEntry>> _enExactIndex =
      <String, List<GlossaryEntry>>{};
  final Map<String, List<GlossaryEntry>> _enStemIndex =
      <String, List<GlossaryEntry>>{};
  final Map<String, List<GlossaryEntry>> _ruExactIndex =
      <String, List<GlossaryEntry>>{};
  final Map<String, List<GlossaryEntry>> _ruStemIndex =
      <String, List<GlossaryEntry>>{};

  final Map<String, List<SynonymGroup>> _synEnExactIndex =
      <String, List<SynonymGroup>>{};
  final Map<String, List<SynonymGroup>> _synEnStemIndex =
      <String, List<SynonymGroup>>{};
  final Map<String, List<SynonymGroup>> _synRuExactIndex =
      <String, List<SynonymGroup>>{};
  final Map<String, List<SynonymGroup>> _synRuStemIndex =
      <String, List<SynonymGroup>>{};

  final Map<String, IpcCpcEntry> _ipcByCode = <String, IpcCpcEntry>{};

  void _buildIndices() {
    for (final entry in glossaryEntries) {
      for (final phrase in <String>[entry.en, ...entry.enVariants]) {
        _addGlossaryPhrase(_enExactIndex, _enStemIndex, phrase, entry, 'en');
      }
      for (final phrase in <String>[entry.ru, ...entry.ruVariants]) {
        _addGlossaryPhrase(_ruExactIndex, _ruStemIndex, phrase, entry, 'ru');
      }
    }

    for (final group in synonymGroupsEn) {
      for (final term in <String>[group.canonical, ...group.terms]) {
        _addSynonymTerm(_synEnExactIndex, _synEnStemIndex, term, group, 'en');
      }
    }

    for (final group in synonymGroupsRu) {
      for (final term in <String>[group.canonical, ...group.terms]) {
        _addSynonymTerm(_synRuExactIndex, _synRuStemIndex, term, group, 'ru');
      }
    }

    for (final entry in ipcCpcEntries) {
      _ipcByCode[entry.code.toUpperCase()] = entry;
    }
  }

  void _addGlossaryPhrase(
    Map<String, List<GlossaryEntry>> exactIndex,
    Map<String, List<GlossaryEntry>> stemIndex,
    String phrase,
    GlossaryEntry entry,
    String lang,
  ) {
    final norm = _normalizer.normalize(phrase, removeStopWords: false);
    if (norm.cleaned.isEmpty) return;
    exactIndex.putIfAbsent(norm.cleaned, () => <GlossaryEntry>[]).add(entry);

    final stemKey = _lemmatizer
        .lemmatizeTokens(norm.tokens, languageHint: lang)
        .join(' ');
    if (stemKey.isNotEmpty) {
      stemIndex.putIfAbsent(stemKey, () => <GlossaryEntry>[]).add(entry);
    }
  }

  void _addSynonymTerm(
    Map<String, List<SynonymGroup>> exactIndex,
    Map<String, List<SynonymGroup>> stemIndex,
    String term,
    SynonymGroup group,
    String lang,
  ) {
    final norm = _normalizer.normalize(term, removeStopWords: false);
    if (norm.cleaned.isEmpty) return;
    exactIndex.putIfAbsent(norm.cleaned, () => <SynonymGroup>[]).add(group);

    final stemKey = _lemmatizer
        .lemmatizeTokens(norm.tokens, languageHint: lang)
        .join(' ');
    if (stemKey.isNotEmpty) {
      stemIndex.putIfAbsent(stemKey, () => <SynonymGroup>[]).add(group);
    }
  }

  /// Looks up English glossary entries matching [termOrPhrase] (exact then stemmed).
  List<GlossaryEntry> lookupEn(String termOrPhrase) {
    return _lookupGlossary(
      termOrPhrase,
      exactIndex: _enExactIndex,
      stemIndex: _enStemIndex,
      lang: 'en',
    );
  }

  /// Looks up Russian glossary entries matching [termOrPhrase] (exact then stemmed).
  List<GlossaryEntry> lookupRu(String termOrPhrase) {
    return _lookupGlossary(
      termOrPhrase,
      exactIndex: _ruExactIndex,
      stemIndex: _ruStemIndex,
      lang: 'ru',
    );
  }

  List<GlossaryEntry> _lookupGlossary(
    String termOrPhrase, {
    required Map<String, List<GlossaryEntry>> exactIndex,
    required Map<String, List<GlossaryEntry>> stemIndex,
    required String lang,
  }) {
    final norm = _normalizer.normalize(termOrPhrase, removeStopWords: false);
    if (norm.cleaned.isEmpty) return const <GlossaryEntry>[];

    final exact = exactIndex[norm.cleaned];
    if (exact != null && exact.isNotEmpty) {
      return List<GlossaryEntry>.unmodifiable(exact);
    }

    final stemKey = _lemmatizer
        .lemmatizeTokens(norm.tokens, languageHint: lang)
        .join(' ');
    final stemmed = stemIndex[stemKey];
    if (stemmed != null && stemmed.isNotEmpty) {
      return List<GlossaryEntry>.unmodifiable(stemmed);
    }
    return const <GlossaryEntry>[];
  }

  /// Returns synonym terms for [term] in [language] (`'en'` or `'ru'`),
  /// excluding the exact input term itself, capped at [maxSynonyms].
  List<String> getSynonyms(
    String term, {
    String? language,
    int maxSynonyms = 6,
  }) {
    final norm = _normalizer.normalize(term, removeStopWords: false);
    if (norm.cleaned.isEmpty) return const <String>[];

    final lang = language ??
        (RegExp(r'[\u0400-\u04FF]').hasMatch(norm.cleaned) ? 'ru' : 'en');
    final exactIndex = lang == 'ru' ? _synRuExactIndex : _synEnExactIndex;
    final stemIndex = lang == 'ru' ? _synRuStemIndex : _synEnStemIndex;

    final matchedGroups = <SynonymGroup>[
      ...?exactIndex[norm.cleaned],
    ];
    if (matchedGroups.isEmpty) {
      final stemKey = _lemmatizer
          .lemmatizeTokens(norm.tokens, languageHint: lang)
          .join(' ');
      matchedGroups.addAll(stemIndex[stemKey] ?? const <SynonymGroup>[]);
    }

    final seen = <String>{norm.cleaned};
    final result = <String>[];

    final sortedGroups = List<SynonymGroup>.from(matchedGroups)
      ..sort((a, b) => b.weight.compareTo(a.weight));

    for (final group in sortedGroups) {
      for (final candidate in <String>[group.canonical, ...group.terms]) {
        final candNorm = _normalizer.normalize(candidate, removeStopWords: false);
        if (candNorm.cleaned.isNotEmpty && seen.add(candNorm.cleaned)) {
          result.add(candidate);
          if (result.length >= maxSynonyms) {
            return List<String>.unmodifiable(result);
          }
        }
      }
    }

    // Fall back to glossary variants if synonym groups had fewer than maxSynonyms.
    final glossaryMatches =
        lang == 'ru' ? lookupRu(norm.cleaned) : lookupEn(norm.cleaned);
    for (final entry in glossaryMatches) {
      final variants = lang == 'ru'
          ? <String>[entry.ru, ...entry.ruVariants]
          : <String>[entry.en, ...entry.enVariants];
      for (final candidate in variants) {
        final candNorm = _normalizer.normalize(candidate, removeStopWords: false);
        if (candNorm.cleaned.isNotEmpty && seen.add(candNorm.cleaned)) {
          result.add(candidate);
          if (result.length >= maxSynonyms) {
            return List<String>.unmodifiable(result);
          }
        }
      }
    }

    return List<String>.unmodifiable(result);
  }

  /// Finds an [IpcCpcEntry] by exact [code] (case-insensitive).
  IpcCpcEntry? findIpcByCode(String code) {
    return _ipcByCode[code.trim().toUpperCase().replaceAll(' ', '')];
  }
}

List<String> _readStringList(Object? raw) {
  if (raw == null) return const <String>[];
  return List<String>.unmodifiable(
    (raw as List<dynamic>).map((e) => e.toString()),
  );
}
