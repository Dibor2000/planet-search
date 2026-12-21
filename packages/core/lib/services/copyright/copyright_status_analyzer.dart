import 'package:meta/meta.dart';

import '../../domain/models/copyright_work.dart';

/// Aggregated or per-work copyright protection status.
enum CopyrightProtectionStatus {
  protected,
  publicDomain,
  openLicense,
  noCopyrightFound,
  mixed,
}

/// Summary of copyright protection status across a list of [CopyrightWork]s.
@immutable
class CopyrightStatusSummary {
  const CopyrightStatusSummary({
    required this.overallStatus,
    required this.totalWorks,
    required this.protectedCount,
    required this.publicDomainCount,
    required this.openLicenseCount,
    required this.perWorkStatus,
  });

  final CopyrightProtectionStatus overallStatus;
  final int totalWorks;
  final int protectedCount;
  final int publicDomainCount;
  final int openLicenseCount;
  final Map<String, CopyrightProtectionStatus> perWorkStatus;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CopyrightStatusSummary &&
        other.overallStatus == overallStatus &&
        other.totalWorks == totalWorks &&
        other.protectedCount == protectedCount &&
        other.publicDomainCount == publicDomainCount &&
        other.openLicenseCount == openLicenseCount &&
        _mapEquals(other.perWorkStatus, perWorkStatus);
  }

  @override
  int get hashCode => Object.hash(
        overallStatus,
        totalWorks,
        protectedCount,
        publicDomainCount,
        openLicenseCount,
        Object.hashAll(
          perWorkStatus.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Deterministic analyzer that classifies [CopyrightWork] entries into
/// public domain, open license, or copyright-protected categories.
class CopyrightStatusAnalyzer {
  const CopyrightStatusAnalyzer._();

  static final RegExp _pdmWordPattern = RegExp(r'\bpdm\b');
  static final RegExp _mitWordPattern = RegExp(r'\bmit\b');
  static final RegExp _gplWordPattern = RegExp(r'\b(?:[al]?gpl)');
  static final RegExp _bsdWordPattern = RegExp(r'\bbsd');

  /// Classifies a single [work] using its license metadata and publication age.
  static CopyrightProtectionStatus classifyWork(
    CopyrightWork work, {
    DateTime? now,
  }) {
    final referenceDate = (now ?? DateTime.now().toUtc()).toUtc();
    final license = work.license?.trim().toLowerCase() ?? '';

    if (_isPublicDomainLicense(license) ||
        _isOlderThanSeventyYears(work.publishedDate, referenceDate)) {
      return CopyrightProtectionStatus.publicDomain;
    }

    if (_isOpenLicense(license)) {
      return CopyrightProtectionStatus.openLicense;
    }

    return CopyrightProtectionStatus.protected;
  }

  /// Analyzes all [works] and returns a [CopyrightStatusSummary].
  static CopyrightStatusSummary analyze(
    List<CopyrightWork> works, {
    DateTime? now,
  }) {
    if (works.isEmpty) {
      return const CopyrightStatusSummary(
        overallStatus: CopyrightProtectionStatus.noCopyrightFound,
        totalWorks: 0,
        protectedCount: 0,
        publicDomainCount: 0,
        openLicenseCount: 0,
        perWorkStatus: <String, CopyrightProtectionStatus>{},
      );
    }

    final referenceDate = (now ?? DateTime.now().toUtc()).toUtc();
    var protectedCount = 0;
    var publicDomainCount = 0;
    var openLicenseCount = 0;
    final perWorkStatus = <String, CopyrightProtectionStatus>{};

    for (final work in works) {
      final status = classifyWork(work, now: referenceDate);
      perWorkStatus[work.id] = status;
      switch (status) {
        case CopyrightProtectionStatus.publicDomain:
          publicDomainCount++;
        case CopyrightProtectionStatus.openLicense:
          openLicenseCount++;
        case CopyrightProtectionStatus.protected:
          protectedCount++;
        case CopyrightProtectionStatus.noCopyrightFound:
        case CopyrightProtectionStatus.mixed:
          break;
      }
    }

    final presentCategories = <CopyrightProtectionStatus>[
      if (protectedCount > 0) CopyrightProtectionStatus.protected,
      if (publicDomainCount > 0) CopyrightProtectionStatus.publicDomain,
      if (openLicenseCount > 0) CopyrightProtectionStatus.openLicense,
    ];

    final overallStatus = presentCategories.length > 1
        ? CopyrightProtectionStatus.mixed
        : presentCategories.first;

    return CopyrightStatusSummary(
      overallStatus: overallStatus,
      totalWorks: works.length,
      protectedCount: protectedCount,
      publicDomainCount: publicDomainCount,
      openLicenseCount: openLicenseCount,
      perWorkStatus:
          Map<String, CopyrightProtectionStatus>.unmodifiable(perWorkStatus),
    );
  }

  static bool _isPublicDomainLicense(String license) {
    if (license.isEmpty) return false;
    return license.contains('cc0') ||
        license.contains('cc-0') ||
        license.contains('public domain') ||
        license.contains('publicdomain') ||
        license.contains('public-domain') ||
        _pdmWordPattern.hasMatch(license);
  }

  static bool _isOpenLicense(String license) {
    if (license.isEmpty) return false;
    return license.contains('cc-by') ||
        license.contains('cc by') ||
        license.contains('creativecommons.org/licenses') ||
        license.contains('creative commons') ||
        _mitWordPattern.hasMatch(license) ||
        license.contains('apache') ||
        _gplWordPattern.hasMatch(license) ||
        _bsdWordPattern.hasMatch(license);
  }

  static bool _isOlderThanSeventyYears(
    DateTime? publishedDate,
    DateTime referenceDate,
  ) {
    if (publishedDate == null) return false;
    final pubUtc = publishedDate.toUtc();
    final cutoff = DateTime.utc(
      referenceDate.year - 70,
      referenceDate.month,
      referenceDate.day,
      referenceDate.hour,
      referenceDate.minute,
      referenceDate.second,
      referenceDate.millisecond,
      referenceDate.microsecond,
    );
    return pubUtc.isBefore(cutoff);
  }
}

bool _mapEquals<K, V>(Map<K, V> a, Map<K, V> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || b[key] != a[key]) return false;
  }
  return true;
}
