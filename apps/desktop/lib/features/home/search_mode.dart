import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Available search modes presented below the main search input.
enum SearchMode {
  standard,
  advanced,
  patentability,
  copyright,
  byNumber;

  /// Whether this search mode is currently enabled and selectable.
  bool get isEnabled => true;

  /// Stable key persisted in [SearchHistoryItem.mode].
  String get storageKey => name;

  /// Icon displayed inside [ModeChip].
  IconData get icon => switch (this) {
        SearchMode.standard => Icons.search_rounded,
        SearchMode.advanced => Icons.tune_rounded,
        SearchMode.patentability => Icons.verified_outlined,
        SearchMode.copyright => Icons.copyright_rounded,
        SearchMode.byNumber => Icons.tag_rounded,
      };

  /// Localized display label for this mode.
  String label(AppLocalizations l10n) => switch (this) {
        SearchMode.standard => l10n.searchModeStandard,
        SearchMode.advanced => l10n.searchModeAdvanced,
        SearchMode.patentability => l10n.searchModePatentability,
        SearchMode.copyright => l10n.searchModeCopyright,
        SearchMode.byNumber => l10n.searchModeByNumber,
      };

  /// Resolves a stored mode string into a [SearchMode], defaulting to [standard].
  static SearchMode fromStorageKey(String key) {
    for (final mode in values) {
      if (mode.storageKey == key) {
        return mode;
      }
    }
    return SearchMode.standard;
  }
}
