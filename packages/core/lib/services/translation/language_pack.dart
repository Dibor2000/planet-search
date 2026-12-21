import 'package:meta/meta.dart';

import '../../domain/interfaces/translator.dart';

/// Lifecycle status of an offline translation language pack.
enum LanguagePackStatus {
  notInstalled,
  downloading,
  verifying,
  extracting,
  installed,
  corrupted,
  error,
  cancelled,
}

/// Per-file integrity metadata inside an extracted language pack `manifest.json`.
@immutable
class LanguagePackFileEntry {
  const LanguagePackFileEntry({
    required this.path,
    required this.sizeBytes,
    required this.sha256,
  });

  factory LanguagePackFileEntry.fromJson(Map<String, dynamic> json) {
    return LanguagePackFileEntry(
      path: json['path'] as String,
      sizeBytes: (json['sizeBytes'] as num).toInt(),
      sha256: json['sha256'] as String,
    );
  }

  final String path;
  final int sizeBytes;
  final String sha256;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'path': path,
      'sizeBytes': sizeBytes,
      'sha256': sha256,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LanguagePackFileEntry &&
        other.path == path &&
        other.sizeBytes == sizeBytes &&
        other.sha256.toLowerCase() == sha256.toLowerCase();
  }

  @override
  int get hashCode => Object.hash(path, sizeBytes, sha256.toLowerCase());
}

/// Versioned metadata describing an offline CTranslate2 language pack.
@immutable
class LanguagePackManifest {
  const LanguagePackManifest({
    required this.packId,
    required this.srcLang,
    required this.tgtLang,
    required this.version,
    required this.baseModel,
    required this.license,
    this.schemaVersion = 1,
    this.commercialAllowed = true,
    this.quantization = 'int8',
    this.totalUncompressedBytes = 0,
    this.files = const <LanguagePackFileEntry>[],
    this.beamSize = 4,
    this.maxDecodingLength = 256,
    this.downloadUrl,
    this.archiveSizeBytes = 0,
    this.archiveSha256,
    this.displayName,
    this.description,
    this.createdAt,
  });

  factory LanguagePackManifest.fromJson(Map<String, dynamic> json) {
    final runtime = json['runtime'] as Map<String, dynamic>?;
    final archive = json['archive'] as Map<String, dynamic>?;
    final rawFiles = json['files'] as List<dynamic>? ?? const <dynamic>[];

    return LanguagePackManifest(
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
      packId: json['packId'] as String,
      srcLang: (json['srcLang'] as String).trim().toLowerCase(),
      tgtLang: (json['tgtLang'] as String).trim().toLowerCase(),
      version: json['version'] as String,
      baseModel: json['baseModel'] as String? ?? 'Helsinki-NLP/opus-mt',
      license: json['license'] as String? ?? 'CC-BY-4.0',
      commercialAllowed: json['commercialAllowed'] as bool? ?? true,
      quantization: json['quantization'] as String? ?? 'int8',
      totalUncompressedBytes:
          (json['totalUncompressedBytes'] as num?)?.toInt() ?? 0,
      files: List<LanguagePackFileEntry>.unmodifiable(
        rawFiles.map(
          (e) => LanguagePackFileEntry.fromJson(e as Map<String, dynamic>),
        ),
      ),
      beamSize: (runtime?['beamSize'] as num?)?.toInt() ??
          (json['beamSize'] as num?)?.toInt() ??
          4,
      maxDecodingLength: (runtime?['maxDecodingLength'] as num?)?.toInt() ??
          (json['maxDecodingLength'] as num?)?.toInt() ??
          256,
      downloadUrl: json['downloadUrl'] as String? ?? archive?['url'] as String?,
      archiveSizeBytes: (archive?['sizeBytes'] as num?)?.toInt() ??
          (json['archiveSizeBytes'] as num?)?.toInt() ??
          0,
      archiveSha256: archive?['sha256'] as String? ??
          json['archiveSha256'] as String?,
      displayName: json['displayName'] as String?,
      description: json['description'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String)?.toUtc()
          : null,
    );
  }

  final int schemaVersion;
  final String packId;
  final String srcLang;
  final String tgtLang;
  final String version;
  final String baseModel;
  final String license;
  final bool commercialAllowed;
  final String quantization;
  final int totalUncompressedBytes;
  final List<LanguagePackFileEntry> files;
  final int beamSize;
  final int maxDecodingLength;
  final String? downloadUrl;
  final int archiveSizeBytes;
  final String? archiveSha256;
  final String? displayName;
  final String? description;
  final DateTime? createdAt;

  String get pairKey => '${srcLang.toLowerCase()}->${tgtLang.toLowerCase()}';

  int get effectiveSizeBytes =>
      archiveSizeBytes > 0 ? archiveSizeBytes : totalUncompressedBytes;

  LanguagePackManifest copyWith({
    int? schemaVersion,
    String? packId,
    String? srcLang,
    String? tgtLang,
    String? version,
    String? baseModel,
    String? license,
    bool? commercialAllowed,
    String? quantization,
    int? totalUncompressedBytes,
    List<LanguagePackFileEntry>? files,
    int? beamSize,
    int? maxDecodingLength,
    String? downloadUrl,
    int? archiveSizeBytes,
    String? archiveSha256,
    String? displayName,
    String? description,
    DateTime? createdAt,
  }) {
    return LanguagePackManifest(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      packId: packId ?? this.packId,
      srcLang: srcLang ?? this.srcLang,
      tgtLang: tgtLang ?? this.tgtLang,
      version: version ?? this.version,
      baseModel: baseModel ?? this.baseModel,
      license: license ?? this.license,
      commercialAllowed: commercialAllowed ?? this.commercialAllowed,
      quantization: quantization ?? this.quantization,
      totalUncompressedBytes:
          totalUncompressedBytes ?? this.totalUncompressedBytes,
      files: files ?? this.files,
      beamSize: beamSize ?? this.beamSize,
      maxDecodingLength: maxDecodingLength ?? this.maxDecodingLength,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      archiveSizeBytes: archiveSizeBytes ?? this.archiveSizeBytes,
      archiveSha256: archiveSha256 ?? this.archiveSha256,
      displayName: displayName ?? this.displayName,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'packId': packId,
      'srcLang': srcLang,
      'tgtLang': tgtLang,
      'version': version,
      'baseModel': baseModel,
      'license': license,
      'commercialAllowed': commercialAllowed,
      'quantization': quantization,
      'totalUncompressedBytes': totalUncompressedBytes,
      'files': files.map((f) => f.toJson()).toList(growable: false),
      'runtime': <String, dynamic>{
        'engine': 'ctranslate2',
        'beamSize': beamSize,
        'maxDecodingLength': maxDecodingLength,
        'placeholderFormat': '[[PT0001]]',
      },
      if (downloadUrl != null) 'downloadUrl': downloadUrl,
      if (archiveSizeBytes > 0 || archiveSha256 != null)
        'archive': <String, dynamic>{
          if (archiveSizeBytes > 0) 'sizeBytes': archiveSizeBytes,
          if (archiveSha256 != null) 'sha256': archiveSha256,
          if (downloadUrl != null) 'url': downloadUrl,
        },
      if (displayName != null) 'displayName': displayName,
      if (description != null) 'description': description,
      if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LanguagePackManifest &&
        other.schemaVersion == schemaVersion &&
        other.packId == packId &&
        other.srcLang == srcLang &&
        other.tgtLang == tgtLang &&
        other.version == version &&
        other.baseModel == baseModel &&
        other.license == license &&
        other.commercialAllowed == commercialAllowed &&
        other.quantization == quantization &&
        other.totalUncompressedBytes == totalUncompressedBytes &&
        other.beamSize == beamSize &&
        other.maxDecodingLength == maxDecodingLength &&
        other.downloadUrl == downloadUrl &&
        other.archiveSizeBytes == archiveSizeBytes &&
        other.archiveSha256 == archiveSha256;
  }

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        packId,
        srcLang,
        tgtLang,
        version,
        baseModel,
        license,
        commercialAllowed,
        quantization,
        totalUncompressedBytes,
        beamSize,
        maxDecodingLength,
        downloadUrl,
        archiveSizeBytes,
        archiveSha256,
      );
}

/// Metadata for a verified language pack installed on local disk.
@immutable
class InstalledLanguagePack {
  const InstalledLanguagePack({
    required this.manifest,
    required this.directoryPath,
    required this.installedAt,
    this.status = LanguagePackStatus.installed,
  });

  final LanguagePackManifest manifest;
  final String directoryPath;
  final DateTime installedAt;
  final LanguagePackStatus status;

  LanguagePair toLanguagePair() {
    return LanguagePair(
      sourceLang: manifest.srcLang,
      targetLang: manifest.tgtLang,
      version: manifest.version,
    );
  }
}

/// Combined catalog and local installation status entry returned by
/// `LanguagePackManager.listPacks`.
@immutable
class LanguagePackInfo {
  const LanguagePackInfo({
    required this.manifest,
    required this.status,
    this.installedPack,
  });

  final LanguagePackManifest manifest;
  final LanguagePackStatus status;
  final InstalledLanguagePack? installedPack;

  bool get isInstalled =>
      status == LanguagePackStatus.installed && installedPack != null;
}

/// Progress event emitted while downloading, verifying, and extracting a pack.
@immutable
class PackDownloadProgress {
  const PackDownloadProgress({
    required this.packId,
    required this.status,
    this.bytesReceived = 0,
    this.totalBytes = 0,
    this.progress = 0.0,
    this.message,
    this.errorMessage,
    this.installedPack,
  });

  final String packId;
  final LanguagePackStatus status;
  final int bytesReceived;
  final int totalBytes;
  final double progress;
  final String? message;
  final String? errorMessage;
  final InstalledLanguagePack? installedPack;
}

/// Default commercially-permissive OPUS-MT (`CC-BY-4.0`) CTranslate2 `int8`
/// offline language pack catalog backed by Argos Translate `.argosmodel` archives.
List<LanguagePackManifest> defaultLanguagePackCatalog({
  String baseDownloadUrl = 'https://argos-net.com/v1',
}) {
  final normalizedBase = baseDownloadUrl.endsWith('/')
      ? baseDownloadUrl.substring(0, baseDownloadUrl.length - 1)
      : baseDownloadUrl;

  return List<LanguagePackManifest>.unmodifiable(<LanguagePackManifest>[
    LanguagePackManifest(
      packId: 'patent-translator-en-ru',
      srcLang: 'en',
      tgtLang: 'ru',
      version: '1.9',
      baseModel: 'Helsinki-NLP/opus-mt-en-ru',
      license: 'CC-BY-4.0',
      commercialAllowed: true,
      quantization: 'int8',
      archiveSizeBytes: 195746693,
      totalUncompressedBytes: 195746693,
      archiveSha256: '',
      downloadUrl: '$normalizedBase/translate-en_ru-1_9.argosmodel',
      displayName: 'EN -> RU (OPUS-MT Patent int8)',
      description:
          'English to Russian offline patent NMT model (CTranslate2 int8, CC-BY-4.0).',
    ),
    LanguagePackManifest(
      packId: 'patent-translator-ru-en',
      srcLang: 'ru',
      tgtLang: 'en',
      version: '1.9',
      baseModel: 'Helsinki-NLP/opus-mt-ru-en',
      license: 'CC-BY-4.0',
      commercialAllowed: true,
      quantization: 'int8',
      archiveSizeBytes: 156239112,
      totalUncompressedBytes: 156239112,
      archiveSha256: '',
      downloadUrl: '$normalizedBase/translate-ru_en-1_9.argosmodel',
      displayName: 'RU -> EN (OPUS-MT Patent int8)',
      description:
          'Russian to English offline patent NMT model (CTranslate2 int8, CC-BY-4.0).',
    ),
    LanguagePackManifest(
      packId: 'patent-translator-de-en',
      srcLang: 'de',
      tgtLang: 'en',
      version: '1.3',
      baseModel: 'Helsinki-NLP/opus-mt-de-en',
      license: 'CC-BY-4.0',
      commercialAllowed: true,
      quantization: 'int8',
      archiveSizeBytes: 150512831,
      totalUncompressedBytes: 150512831,
      archiveSha256: '',
      downloadUrl: '$normalizedBase/translate-de_en-1_3.argosmodel',
      displayName: 'DE -> EN (OPUS-MT Patent int8)',
      description:
          'German to English offline patent NMT model (CTranslate2 int8, CC-BY-4.0).',
    ),
    LanguagePackManifest(
      packId: 'patent-translator-zh-en',
      srcLang: 'zh',
      tgtLang: 'en',
      version: '1.9',
      baseModel: 'Helsinki-NLP/opus-mt-zh-en',
      license: 'CC-BY-4.0',
      commercialAllowed: true,
      quantization: 'int8',
      archiveSizeBytes: 160000000,
      totalUncompressedBytes: 160000000,
      archiveSha256: '',
      downloadUrl: '$normalizedBase/translate-zh_en-1_9.argosmodel',
      displayName: 'ZH -> EN (OPUS-MT Patent int8)',
      description:
          'Chinese to English offline patent NMT model (CTranslate2 int8, CC-BY-4.0).',
    ),
    LanguagePackManifest(
      packId: 'patent-translator-ja-en',
      srcLang: 'ja',
      tgtLang: 'en',
      version: '1.1',
      baseModel: 'Helsinki-NLP/opus-mt-ja-en',
      license: 'CC-BY-4.0',
      commercialAllowed: true,
      quantization: 'int8',
      archiveSizeBytes: 117155716,
      totalUncompressedBytes: 117155716,
      archiveSha256: '',
      downloadUrl: '$normalizedBase/translate-ja_en-1_1.argosmodel',
      displayName: 'JA -> EN (OPUS-MT Patent int8)',
      description:
          'Japanese to English offline patent NMT model (CTranslate2 int8, CC-BY-4.0).',
    ),
  ]);
}
