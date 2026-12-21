import 'package:meta/meta.dart';

import 'sync_metadata.dart';

/// Normalized legal status of a patent document.
enum PatentStatus {
  active,
  expired,
  pending,
  revoked,
  unknown;

  static PatentStatus fromString(String? value) {
    if (value == null || value.isEmpty) {
      return PatentStatus.unknown;
    }
    final normalized = value.trim().toLowerCase();
    for (final status in PatentStatus.values) {
      if (status.name == normalized) {
        return status;
      }
    }
    return PatentStatus.unknown;
  }
}

/// Link or local path to a patent drawing or facsimile page.
@immutable
class PatentImage {
  const PatentImage({
    required this.url,
    this.localPath,
    this.pageNumber,
    this.description,
    this.mimeType,
  });

  factory PatentImage.fromJson(Map<String, dynamic> json) {
    return PatentImage(
      url: json['url'] as String,
      localPath: json['localPath'] as String?,
      pageNumber: (json['pageNumber'] as num?)?.toInt(),
      description: json['description'] as String?,
      mimeType: json['mimeType'] as String?,
    );
  }

  final String url;
  final String? localPath;
  final int? pageNumber;
  final String? description;
  final String? mimeType;

  PatentImage copyWith({
    String? url,
    String? localPath,
    int? pageNumber,
    String? description,
    String? mimeType,
  }) {
    return PatentImage(
      url: url ?? this.url,
      localPath: localPath ?? this.localPath,
      pageNumber: pageNumber ?? this.pageNumber,
      description: description ?? this.description,
      mimeType: mimeType ?? this.mimeType,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'url': url,
      'localPath': localPath,
      'pageNumber': pageNumber,
      'description': description,
      'mimeType': mimeType,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PatentImage &&
        other.url == url &&
        other.localPath == localPath &&
        other.pageNumber == pageNumber &&
        other.description == description &&
        other.mimeType == mimeType;
  }

  @override
  int get hashCode =>
      Object.hash(url, localPath, pageNumber, description, mimeType);
}

/// Patent or non-patent literature (NPL) citation entry.
@immutable
class PatentCitation {
  const PatentCitation({
    this.number,
    this.title,
    this.category,
    this.isNpl = false,
    this.rawText,
  });

  factory PatentCitation.fromJson(Map<String, dynamic> json) {
    return PatentCitation(
      number: json['number'] as String?,
      title: json['title'] as String?,
      category: json['category'] as String?,
      isNpl: json['isNpl'] as bool? ?? false,
      rawText: json['rawText'] as String?,
    );
  }

  final String? number;
  final String? title;
  final String? category;
  final bool isNpl;
  final String? rawText;

  PatentCitation copyWith({
    String? number,
    String? title,
    String? category,
    bool? isNpl,
    String? rawText,
  }) {
    return PatentCitation(
      number: number ?? this.number,
      title: title ?? this.title,
      category: category ?? this.category,
      isNpl: isNpl ?? this.isNpl,
      rawText: rawText ?? this.rawText,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'number': number,
      'title': title,
      'category': category,
      'isNpl': isNpl,
      'rawText': rawText,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PatentCitation &&
        other.number == number &&
        other.title == title &&
        other.category == category &&
        other.isNpl == isNpl &&
        other.rawText == rawText;
  }

  @override
  int get hashCode => Object.hash(number, title, category, isNpl, rawText);
}

/// Transparent breakdown of local relevance scoring for a search hit.
@immutable
class ScoreExplanation {
  const ScoreExplanation({
    required this.totalScore,
    this.fieldMatches = const <String, double>{},
    this.classificationBonus = 0.0,
    this.synonymMatches = const <String>[],
    this.semanticContribution = 0.0,
    this.summary,
  });

  factory ScoreExplanation.fromJson(Map<String, dynamic> json) {
    final rawFieldMatches = json['fieldMatches'] as Map<String, dynamic>?;
    final fieldMatches = rawFieldMatches == null
        ? const <String, double>{}
        : rawFieldMatches.map(
            (key, value) => MapEntry(key, (value as num).toDouble()),
          );
    final rawSynonyms = json['synonymMatches'] as List<dynamic>?;
    return ScoreExplanation(
      totalScore: (json['totalScore'] as num).toDouble(),
      fieldMatches: Map<String, double>.unmodifiable(fieldMatches),
      classificationBonus:
          (json['classificationBonus'] as num?)?.toDouble() ?? 0.0,
      synonymMatches: rawSynonyms == null
          ? const <String>[]
          : List<String>.unmodifiable(rawSynonyms.cast<String>()),
      semanticContribution:
          (json['semanticContribution'] as num?)?.toDouble() ?? 0.0,
      summary: json['summary'] as String?,
    );
  }

  final double totalScore;
  final Map<String, double> fieldMatches;
  final double classificationBonus;
  final List<String> synonymMatches;
  final double semanticContribution;
  final String? summary;

  ScoreExplanation copyWith({
    double? totalScore,
    Map<String, double>? fieldMatches,
    double? classificationBonus,
    List<String>? synonymMatches,
    double? semanticContribution,
    String? summary,
  }) {
    return ScoreExplanation(
      totalScore: totalScore ?? this.totalScore,
      fieldMatches: fieldMatches ?? this.fieldMatches,
      classificationBonus: classificationBonus ?? this.classificationBonus,
      synonymMatches: synonymMatches ?? this.synonymMatches,
      semanticContribution: semanticContribution ?? this.semanticContribution,
      summary: summary ?? this.summary,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'totalScore': totalScore,
      'fieldMatches': fieldMatches,
      'classificationBonus': classificationBonus,
      'synonymMatches': synonymMatches,
      'semanticContribution': semanticContribution,
      'summary': summary,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ScoreExplanation &&
        other.totalScore == totalScore &&
        _mapEquals(other.fieldMatches, fieldMatches) &&
        other.classificationBonus == classificationBonus &&
        _listEquals(other.synonymMatches, synonymMatches) &&
        other.semanticContribution == semanticContribution &&
        other.summary == summary;
  }

  @override
  int get hashCode => Object.hash(
        totalScore,
        Object.hashAll(
          fieldMatches.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        classificationBonus,
        Object.hashAll(synonymMatches),
        semanticContribution,
        summary,
      );
}

/// Unified, immutable domain model for normalized patent documents across all providers.
@immutable
class Patent {
  const Patent({
    required this.id,
    required this.source,
    required this.number,
    required this.country,
    required this.title,
    required this.language,
    this.kind,
    this.abstract,
    this.claims,
    this.description,
    this.status = PatentStatus.unknown,
    this.statusRaw,
    this.filingDate,
    this.pubDate,
    this.priorityDate,
    this.applicants = const <String>[],
    this.inventors = const <String>[],
    this.ipc = const <String>[],
    this.cpc = const <String>[],
    this.images = const <PatentImage>[],
    this.pdfUrl,
    this.sourceUrl,
    this.familyId,
    this.citations = const <PatentCitation>[],
    this.score,
    this.scoreExplanation,
    this.syncMetadata,
  });

  factory Patent.fromJson(Map<String, dynamic> json) {
    return Patent(
      id: json['id'] as String,
      source: json['source'] as String,
      number: json['number'] as String,
      country: json['country'] as String,
      kind: json['kind'] as String?,
      title: json['title'] as String,
      abstract: json['abstract'] as String?,
      claims: json['claims'] as String?,
      description: json['description'] as String?,
      language: json['language'] as String,
      status: PatentStatus.fromString(json['status'] as String?),
      statusRaw: json['statusRaw'] as String?,
      filingDate: _parseDateTime(json['filingDate']),
      pubDate: _parseDateTime(json['pubDate']),
      priorityDate: _parseDateTime(json['priorityDate']),
      applicants: _readStringList(json['applicants']),
      inventors: _readStringList(json['inventors']),
      ipc: _readStringList(json['ipc']),
      cpc: _readStringList(json['cpc']),
      images: (json['images'] as List<dynamic>?)
              ?.map((e) => PatentImage.fromJson(e as Map<String, dynamic>))
              .toList(growable: false) ??
          const <PatentImage>[],
      pdfUrl: json['pdfUrl'] as String?,
      sourceUrl: json['sourceUrl'] as String?,
      familyId: json['familyId'] as String?,
      citations: (json['citations'] as List<dynamic>?)
              ?.map((e) => PatentCitation.fromJson(e as Map<String, dynamic>))
              .toList(growable: false) ??
          const <PatentCitation>[],
      score: (json['score'] as num?)?.toDouble(),
      scoreExplanation: json['scoreExplanation'] == null
          ? null
          : ScoreExplanation.fromJson(
              json['scoreExplanation'] as Map<String, dynamic>,
            ),
      syncMetadata: json['syncMetadata'] == null
          ? null
          : SyncMetadata.fromJson(
              json['syncMetadata'] as Map<String, dynamic>,
            ),
    );
  }

  final String id;
  final String source;
  final String number;
  final String country;
  final String? kind;
  final String title;
  final String? abstract;
  final String? claims;
  final String? description;
  final String language;
  final PatentStatus status;
  final String? statusRaw;
  final DateTime? filingDate;
  final DateTime? pubDate;
  final DateTime? priorityDate;
  final List<String> applicants;
  final List<String> inventors;
  final List<String> ipc;
  final List<String> cpc;
  final List<PatentImage> images;
  final String? pdfUrl;
  final String? sourceUrl;
  final String? familyId;
  final List<PatentCitation> citations;
  final double? score;
  final ScoreExplanation? scoreExplanation;
  final SyncMetadata? syncMetadata;

  Patent copyWith({
    String? id,
    String? source,
    String? number,
    String? country,
    String? kind,
    String? title,
    String? abstract,
    String? claims,
    String? description,
    String? language,
    PatentStatus? status,
    String? statusRaw,
    DateTime? filingDate,
    DateTime? pubDate,
    DateTime? priorityDate,
    List<String>? applicants,
    List<String>? inventors,
    List<String>? ipc,
    List<String>? cpc,
    List<PatentImage>? images,
    String? pdfUrl,
    String? sourceUrl,
    String? familyId,
    List<PatentCitation>? citations,
    double? score,
    ScoreExplanation? scoreExplanation,
    SyncMetadata? syncMetadata,
  }) {
    return Patent(
      id: id ?? this.id,
      source: source ?? this.source,
      number: number ?? this.number,
      country: country ?? this.country,
      kind: kind ?? this.kind,
      title: title ?? this.title,
      abstract: abstract ?? this.abstract,
      claims: claims ?? this.claims,
      description: description ?? this.description,
      language: language ?? this.language,
      status: status ?? this.status,
      statusRaw: statusRaw ?? this.statusRaw,
      filingDate: filingDate ?? this.filingDate,
      pubDate: pubDate ?? this.pubDate,
      priorityDate: priorityDate ?? this.priorityDate,
      applicants: applicants ?? this.applicants,
      inventors: inventors ?? this.inventors,
      ipc: ipc ?? this.ipc,
      cpc: cpc ?? this.cpc,
      images: images ?? this.images,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      familyId: familyId ?? this.familyId,
      citations: citations ?? this.citations,
      score: score ?? this.score,
      scoreExplanation: scoreExplanation ?? this.scoreExplanation,
      syncMetadata: syncMetadata ?? this.syncMetadata,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'source': source,
      'number': number,
      'country': country,
      'kind': kind,
      'title': title,
      'abstract': abstract,
      'claims': claims,
      'description': description,
      'language': language,
      'status': status.name,
      'statusRaw': statusRaw,
      'filingDate': filingDate?.toUtc().toIso8601String(),
      'pubDate': pubDate?.toUtc().toIso8601String(),
      'priorityDate': priorityDate?.toUtc().toIso8601String(),
      'applicants': applicants,
      'inventors': inventors,
      'ipc': ipc,
      'cpc': cpc,
      'images': images.map((e) => e.toJson()).toList(growable: false),
      'pdfUrl': pdfUrl,
      'sourceUrl': sourceUrl,
      'familyId': familyId,
      'citations': citations.map((e) => e.toJson()).toList(growable: false),
      'score': score,
      'scoreExplanation': scoreExplanation?.toJson(),
      'syncMetadata': syncMetadata?.toJson(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Patent &&
        other.id == id &&
        other.source == source &&
        other.number == number &&
        other.country == country &&
        other.kind == kind &&
        other.title == title &&
        other.abstract == abstract &&
        other.claims == claims &&
        other.description == description &&
        other.language == language &&
        other.status == status &&
        other.statusRaw == statusRaw &&
        other.filingDate?.toUtc() == filingDate?.toUtc() &&
        other.pubDate?.toUtc() == pubDate?.toUtc() &&
        other.priorityDate?.toUtc() == priorityDate?.toUtc() &&
        _listEquals(other.applicants, applicants) &&
        _listEquals(other.inventors, inventors) &&
        _listEquals(other.ipc, ipc) &&
        _listEquals(other.cpc, cpc) &&
        _listEquals(other.images, images) &&
        other.pdfUrl == pdfUrl &&
        other.sourceUrl == sourceUrl &&
        other.familyId == familyId &&
        _listEquals(other.citations, citations) &&
        other.score == score &&
        other.scoreExplanation == scoreExplanation &&
        other.syncMetadata == syncMetadata;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
        id,
        source,
        number,
        country,
        kind,
        title,
        abstract,
        claims,
        description,
        language,
        status,
        statusRaw,
        filingDate?.toUtc(),
        pubDate?.toUtc(),
        priorityDate?.toUtc(),
        Object.hashAll(applicants),
        Object.hashAll(inventors),
        Object.hashAll(ipc),
        Object.hashAll(cpc),
        Object.hashAll(images),
        pdfUrl,
        sourceUrl,
        familyId,
        Object.hashAll(citations),
        score,
        scoreExplanation,
        syncMetadata,
      ]);

  static DateTime? _parseDateTime(Object? raw) {
    if (raw == null) return null;
    return DateTime.parse(raw as String).toUtc();
  }

  static List<String> _readStringList(Object? raw) {
    if (raw == null) return const <String>[];
    return List<String>.unmodifiable((raw as List<dynamic>).cast<String>());
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || b[key] != a[key]) return false;
  }
  return true;
}
