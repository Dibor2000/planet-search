import '../../domain/models/patent.dart';

/// Normalizes provider-specific status strings and legal event codes into [PatentStatus].
class PatentStatusNormalizer {
  PatentStatusNormalizer._();

  static const Set<String> _epoRevokedCodes = <String>{
    '26',
    'rev',
    'reva',
    'revo',
    'rf',
    'wd',
    '18d',
    '18w',
    'rej',
  };

  static const Set<String> _epoExpiredCodes = <String>{
    'plfp',
    'pg12',
    'exp',
    'expt',
    'laps',
    'lapse',
    'ceas',
    'dead',
  };

  static const Set<String> _epoActiveCodes = <String>{
    'pg25',
    'pgfp',
    'fg4a',
    'ak',
    'gb',
    'gr',
    'reg',
    'rein',
  };

  static const Set<String> _epoPendingCodes = <String>{
    '17p',
    '17q',
    'publ',
    'exam',
    'appl',
  };

  /// Maps raw EPO legal codes, USPTO status descriptions, and FIPS statuses.
  static PatentStatus normalize(String? raw) {
    if (raw == null) {
      return PatentStatus.unknown;
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return PatentStatus.unknown;
    }

    final lower = trimmed.toLowerCase();

    // Direct enum name match first when exact.
    for (final status in PatentStatus.values) {
      if (status.name == lower) {
        return status;
      }
    }

    // Exact code matches (EPO INPADOC / OPS legal event codes).
    final compact = lower.replaceAll(RegExp(r'\s+'), '');
    if (_epoRevokedCodes.contains(compact)) {
      return PatentStatus.revoked;
    }
    if (_epoExpiredCodes.contains(compact)) {
      return PatentStatus.expired;
    }
    if (_epoActiveCodes.contains(compact)) {
      return PatentStatus.active;
    }
    if (_epoPendingCodes.contains(compact)) {
      return PatentStatus.pending;
    }

    // Revoked / abandoned / withdrawn / invalidated checks before active checks.
    if (_containsAny(lower, const <String>[
      'revok',
      'annul',
      'invalidat',
      'abandon',
      'withdrawn',
      'withdraw',
      'refus',
      'reject',
      'void',
      'оспариван',
      'аннулир',
      'признан недействительн',
      'недействител',
      'отозван',
      'отказ',
      'отклонен',
      'досрочно прекращен',
      'прекращен досрочно',
    ])) {
      return PatentStatus.revoked;
    }

    // Expired / lapsed / ceased checks before active checks.
    if (_containsAny(lower, const <String>[
      'expir',
      'laps',
      'ceas',
      'not in force',
      'nonpayment',
      'non-payment',
      'max term',
      'dead',
      'истек',
      'истёк',
      'прекратил действие',
      'прекращено действие',
      'действие прекращено',
      'не действует',
      'утратил силу',
    ])) {
      return PatentStatus.expired;
    }

    // Pending / examination / allowance checks.
    if (_containsAny(lower, const <String>[
      'pending',
      'docketed',
      'examination',
      'office action',
      'non-final',
      'final action',
      'response to',
      'awaiting',
      'notice of allowance',
      'allowed',
      'filed',
      'pre-exam',
      'application',
      'published',
      'на рассмотрении',
      'экспертиз',
      'заявка',
      'делопроизводств',
      'ожидает',
    ])) {
      return PatentStatus.pending;
    }

    // Active / granted / in-force checks.
    if (_containsAny(lower, const <String>[
      'patented case',
      'patented',
      'granted',
      'in force',
      'active',
      'valid',
      'reinstated',
      'registered',
      'fee payment',
      'maintenance fee paid',
      'действует',
      'действующ',
      'поддержан в силе',
      'в силе',
      'продлен',
      'продлён',
      'выдан',
    ])) {
      return PatentStatus.active;
    }

    return PatentStatus.unknown;
  }

  static bool _containsAny(String haystack, List<String> needles) {
    for (final needle in needles) {
      if (haystack.contains(needle)) {
        return true;
      }
    }
    return false;
  }
}
