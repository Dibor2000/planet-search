import '../../domain/models/patent.dart';
import 'text_normalizer.dart';

/// Deduplicates patent hits across multiple providers by `familyId` or
/// normalized publication `number`, merging complementary fields to keep the
/// richest composite [Patent] record for each patent family/document.
class FamilyDeduplicator {
  const FamilyDeduplicator();

  /// Merges duplicate patents in [patents], preserving relative priority order
  /// of first occurrence while enriching each surviving record with the best
  /// available fields from all merged duplicates.
  List<Patent> deduplicate(List<Patent> patents) {
    if (patents.length <= 1) {
      return List<Patent>.unmodifiable(patents);
    }

    final clusters = <List<Patent>>[];
    final keyToCluster = <String, int>{};

    for (final patent in patents) {
      final keys = _extractKeys(patent);
      final matchedIndices = <int>{};
      for (final key in keys) {
        final idx = keyToCluster[key];
        if (idx != null) {
          matchedIndices.add(idx);
        }
      }

      if (matchedIndices.isEmpty) {
        final newIdx = clusters.length;
        clusters.add(<Patent>[patent]);
        for (final key in keys) {
          keyToCluster[key] = newIdx;
        }
      } else {
        final sorted = matchedIndices.toList()..sort();
        final primaryIdx = sorted.first;
        clusters[primaryIdx].add(patent);

        // Merge any secondary clusters linked transitively via shared family/number.
        for (var i = 1; i < sorted.length; i++) {
          final secondaryIdx = sorted[i];
          if (clusters[secondaryIdx].isEmpty) continue;
          clusters[primaryIdx].addAll(clusters[secondaryIdx]);
          for (final moved in clusters[secondaryIdx]) {
            for (final k in _extractKeys(moved)) {
              keyToCluster[k] = primaryIdx;
            }
          }
          clusters[secondaryIdx].clear();
        }

        for (final key in keys) {
          keyToCluster[key] = primaryIdx;
        }
      }
    }

    final merged = <Patent>[];
    for (final cluster in clusters) {
      if (cluster.isEmpty) continue;
      merged.add(mergeGroup(cluster));
    }
    return List<Patent>.unmodifiable(merged);
  }

  /// Merges a non-empty [group] of duplicate [Patent] records into the single
  /// richest [Patent].
  Patent mergeGroup(List<Patent> group) {
    if (group.length == 1) {
      return group.first;
    }

    // Select the richest record as base (ties broken by earlier appearance).
    var base = group.first;
    var bestRichness = _richnessScore(base);
    for (var i = 1; i < group.length; i++) {
      final candidate = group[i];
      final score = _richnessScore(candidate);
      if (score > bestRichness) {
        bestRichness = score;
        base = candidate;
      }
    }

    var bestTitle = base.title;
    String? bestAbstract = base.abstract;
    String? bestClaims = base.claims;
    String? bestDescription = base.description;
    String? bestKind = base.kind;
    var bestStatus = base.status;
    String? bestStatusRaw = base.statusRaw;
    DateTime? bestFilingDate = base.filingDate;
    DateTime? bestPubDate = base.pubDate;
    DateTime? bestPriorityDate = base.priorityDate;
    String? bestPdfUrl = base.pdfUrl;
    String? bestSourceUrl = base.sourceUrl;
    String? bestFamilyId = base.familyId;
    double? bestScore = base.score;
    ScoreExplanation? bestExplanation = base.scoreExplanation;

    final applicants = <String>[];
    final applicantSeen = <String>{};
    final inventors = <String>[];
    final inventorSeen = <String>{};
    final ipc = <String>[];
    final ipcSeen = <String>{};
    final cpc = <String>[];
    final cpcSeen = <String>{};
    final images = <PatentImage>[];
    final imageUrls = <String>{};
    final citations = <PatentCitation>[];
    final citationKeys = <String>{};

    void addUniqueStrings(
      List<String> target,
      Set<String> seen,
      List<String> items,
    ) {
      for (final item in items) {
        final trimmed = item.trim();
        if (trimmed.isNotEmpty && seen.add(trimmed.toUpperCase())) {
          target.add(trimmed);
        }
      }
    }

    // Seed lists with base first, then fold in complementary records.
    final ordered = <Patent>[
      base,
      ...group.where((p) => !identical(p, base)),
    ];

    for (final p in ordered) {
      if (p.title.trim().length > bestTitle.trim().length &&
          bestTitle.trim().isEmpty) {
        bestTitle = p.title;
      }
      if (_isLonger(p.abstract, bestAbstract)) {
        bestAbstract = p.abstract;
      }
      if (_isLonger(p.claims, bestClaims)) {
        bestClaims = p.claims;
      }
      if (_isLonger(p.description, bestDescription)) {
        bestDescription = p.description;
      }
      if (_isEmpty(bestKind) && !_isEmpty(p.kind)) {
        bestKind = p.kind;
      }
      if (bestStatus == PatentStatus.unknown &&
          p.status != PatentStatus.unknown) {
        bestStatus = p.status;
      }
      if (_isEmpty(bestStatusRaw) && !_isEmpty(p.statusRaw)) {
        bestStatusRaw = p.statusRaw;
      }
      bestFilingDate ??= p.filingDate;
      bestPubDate ??= p.pubDate;
      bestPriorityDate ??= p.priorityDate;
      if (_isEmpty(bestPdfUrl) && !_isEmpty(p.pdfUrl)) {
        bestPdfUrl = p.pdfUrl;
      }
      if (_isEmpty(bestSourceUrl) && !_isEmpty(p.sourceUrl)) {
        bestSourceUrl = p.sourceUrl;
      }
      if (_isEmpty(bestFamilyId) && !_isEmpty(p.familyId)) {
        bestFamilyId = p.familyId;
      }
      if (p.score != null && (bestScore == null || p.score! > bestScore)) {
        bestScore = p.score;
        bestExplanation = p.scoreExplanation ?? bestExplanation;
      }

      addUniqueStrings(applicants, applicantSeen, p.applicants);
      addUniqueStrings(inventors, inventorSeen, p.inventors);
      addUniqueStrings(ipc, ipcSeen, p.ipc);
      addUniqueStrings(cpc, cpcSeen, p.cpc);

      for (final img in p.images) {
        if (imageUrls.add(img.url)) {
          images.add(img);
        }
      }

      for (final cit in p.citations) {
        final citKey =
            (cit.number ?? cit.rawText ?? cit.title ?? '').trim().toUpperCase();
        if (citKey.isEmpty || citationKeys.add(citKey)) {
          citations.add(cit);
        }
      }
    }

    return base.copyWith(
      title: bestTitle,
      abstract: bestAbstract,
      claims: bestClaims,
      description: bestDescription,
      kind: bestKind,
      status: bestStatus,
      statusRaw: bestStatusRaw,
      filingDate: bestFilingDate,
      pubDate: bestPubDate,
      priorityDate: bestPriorityDate,
      applicants: List<String>.unmodifiable(applicants),
      inventors: List<String>.unmodifiable(inventors),
      ipc: List<String>.unmodifiable(ipc),
      cpc: List<String>.unmodifiable(cpc),
      images: List<PatentImage>.unmodifiable(images),
      pdfUrl: bestPdfUrl,
      sourceUrl: bestSourceUrl,
      familyId: bestFamilyId,
      citations: List<PatentCitation>.unmodifiable(citations),
      score: bestScore,
      scoreExplanation: bestExplanation,
    );
  }

  static List<String> _extractKeys(Patent patent) {
    final keys = <String>[];
    final normNum = TextNormalizer.normalizePatentNumber(patent.number);
    if (normNum.isNotEmpty) {
      keys.add('num:$normNum');
    }
    final fam = patent.familyId?.trim().toUpperCase();
    if (fam != null && fam.isNotEmpty) {
      keys.add('fam:$fam');
    }
    if (keys.isEmpty) {
      keys.add('id:${patent.id}');
    }
    return keys;
  }

  static int _richnessScore(Patent p) {
    var score = 0;
    if (p.title.trim().isNotEmpty) score += 2;
    if (!_isEmpty(p.abstract)) score += 4 + (p.abstract!.length > 100 ? 1 : 0);
    if (!_isEmpty(p.claims)) score += 5;
    if (!_isEmpty(p.description)) score += 3;
    if (p.status != PatentStatus.unknown) score += 2;
    if (!_isEmpty(p.pdfUrl)) score += 2;
    if (!_isEmpty(p.sourceUrl)) score += 1;
    if (!_isEmpty(p.familyId)) score += 2;
    if (p.filingDate != null) score += 1;
    if (p.pubDate != null) score += 1;
    score += p.ipc.length;
    score += p.cpc.length;
    score += p.applicants.length;
    score += p.inventors.length;
    score += p.images.length;
    score += p.citations.length;
    return score;
  }

  static bool _isEmpty(String? value) => value == null || value.trim().isEmpty;

  static bool _isLonger(String? candidate, String? current) {
    if (_isEmpty(candidate)) return false;
    if (_isEmpty(current)) return true;
    return candidate!.trim().length > current!.trim().length;
  }
}
