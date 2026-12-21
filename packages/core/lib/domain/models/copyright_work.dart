import 'package:meta/meta.dart';

/// Normalized category of a copyrighted or registered non-patent work.
enum CopyrightWorkType {
  article,
  book,
  software,
  database,
  creativeWork,
  unknown;

  static CopyrightWorkType fromString(String? value) {
    if (value == null || value.trim().isEmpty) {
      return CopyrightWorkType.unknown;
    }
    final normalized = value.trim().toLowerCase();
    for (final type in CopyrightWorkType.values) {
      if (type.name.toLowerCase() == normalized) {
        return type;
      }
    }
    if (normalized.contains('article') ||
        normalized.contains('journal') ||
        normalized.contains('proceedings') ||
        normalized.contains('paper')) {
      return CopyrightWorkType.article;
    }
    if (normalized.contains('book') ||
        normalized.contains('monograph') ||
        normalized.contains('книга')) {
      return CopyrightWorkType.book;
    }
    if (normalized.contains('software') ||
        normalized.contains('program') ||
        normalized.contains('программ') ||
        normalized.contains('эвм')) {
      return CopyrightWorkType.software;
    }
    if (normalized.contains('database') ||
        normalized.contains('dataset') ||
        normalized.contains('база данных') ||
        normalized.contains('базы данных') ||
        normalized == 'бд') {
      return CopyrightWorkType.database;
    }
    if (normalized.contains('creative') || normalized.contains('work')) {
      return CopyrightWorkType.creativeWork;
    }
    return CopyrightWorkType.unknown;
  }
}

/// Unified, immutable domain model for copyrighted works, publications,
/// books, computer programs, and databases across copyright providers.
@immutable
class CopyrightWork {
  const CopyrightWork({
    required this.id,
    required this.source,
    required this.title,
    this.authors = const <String>[],
    this.publisher,
    this.publishedDate,
    this.registrationNumber,
    this.doi,
    this.isbn,
    this.type = CopyrightWorkType.unknown,
    this.abstractText,
    this.url,
    this.country,
    this.license,
  });

  factory CopyrightWork.fromJson(Map<String, dynamic> json) {
    final rawAuthors = json['authors'] as List<dynamic>?;
    final rawDate = json['publishedDate'] as String?;
    return CopyrightWork(
      id: json['id'] as String,
      source: json['source'] as String,
      title: json['title'] as String,
      authors: rawAuthors == null
          ? const <String>[]
          : List<String>.unmodifiable(rawAuthors.cast<String>()),
      publisher: json['publisher'] as String?,
      publishedDate: rawDate == null ? null : DateTime.tryParse(rawDate),
      registrationNumber: json['registrationNumber'] as String?,
      doi: json['doi'] as String?,
      isbn: json['isbn'] as String?,
      type: CopyrightWorkType.fromString(json['type'] as String?),
      abstractText: json['abstractText'] as String?,
      url: json['url'] as String?,
      country: json['country'] as String?,
      license: json['license'] as String?,
    );
  }

  final String id;
  final String source;
  final String title;
  final List<String> authors;
  final String? publisher;
  final DateTime? publishedDate;
  final String? registrationNumber;
  final String? doi;
  final String? isbn;
  final CopyrightWorkType type;
  final String? abstractText;
  final String? url;
  final String? country;
  final String? license;

  CopyrightWork copyWith({
    String? id,
    String? source,
    String? title,
    List<String>? authors,
    String? publisher,
    DateTime? publishedDate,
    String? registrationNumber,
    String? doi,
    String? isbn,
    CopyrightWorkType? type,
    String? abstractText,
    String? url,
    String? country,
    String? license,
  }) {
    return CopyrightWork(
      id: id ?? this.id,
      source: source ?? this.source,
      title: title ?? this.title,
      authors: authors ?? this.authors,
      publisher: publisher ?? this.publisher,
      publishedDate: publishedDate ?? this.publishedDate,
      registrationNumber: registrationNumber ?? this.registrationNumber,
      doi: doi ?? this.doi,
      isbn: isbn ?? this.isbn,
      type: type ?? this.type,
      abstractText: abstractText ?? this.abstractText,
      url: url ?? this.url,
      country: country ?? this.country,
      license: license ?? this.license,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'source': source,
      'title': title,
      'authors': authors,
      'publisher': publisher,
      'publishedDate': publishedDate?.toUtc().toIso8601String(),
      'registrationNumber': registrationNumber,
      'doi': doi,
      'isbn': isbn,
      'type': type.name,
      'abstractText': abstractText,
      'url': url,
      'country': country,
      'license': license,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CopyrightWork &&
        other.id == id &&
        other.source == source &&
        other.title == title &&
        _listEquals(other.authors, authors) &&
        other.publisher == publisher &&
        other.publishedDate == publishedDate &&
        other.registrationNumber == registrationNumber &&
        other.doi == doi &&
        other.isbn == isbn &&
        other.type == type &&
        other.abstractText == abstractText &&
        other.url == url &&
        other.country == country &&
        other.license == license;
  }

  @override
  int get hashCode => Object.hash(
        id,
        source,
        title,
        Object.hashAll(authors),
        publisher,
        publishedDate,
        registrationNumber,
        doi,
        isbn,
        type,
        abstractText,
        url,
        country,
        license,
      );
}

bool _listEquals(List<String> a, List<String> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
