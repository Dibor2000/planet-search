import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import 'database_provider.dart';

/// Persisted UI appearance and localization preferences.
@immutable
class ThemeSettingsState {
  const ThemeSettingsState({
    this.themeMode = ThemeMode.system,
    this.locale = const Locale('ru'),
  });

  final ThemeMode themeMode;
  final Locale locale;

  ThemeSettingsState copyWith({
    ThemeMode? themeMode,
    Locale? locale,
  }) {
    return ThemeSettingsState(
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
    );
  }
}

/// Manages reading and persisting `theme_mode` and `locale` via [SettingsRepository].
class ThemeController extends AsyncNotifier<ThemeSettingsState> {
  static const String themeModeKey = 'theme_mode';
  static const String localeKey = 'locale';

  @override
  Future<ThemeSettingsState> build() async {
    final repo = ref.watch(settingsRepositoryProvider);
    final savedTheme = await repo.getSetting(themeModeKey);
    final savedLocale = await repo.getSetting(localeKey);

    return ThemeSettingsState(
      themeMode: _decodeThemeMode(savedTheme),
      locale: _decodeLocale(savedLocale),
    );
  }

  /// Updates the active [ThemeMode] and persists it to [SettingsRepository].
  Future<void> setThemeMode(ThemeMode mode) async {
    final current = state.valueOrNull ?? const ThemeSettingsState();
    state = AsyncData(current.copyWith(themeMode: mode));
    final repo = ref.read(settingsRepositoryProvider);
    await repo.setSetting(themeModeKey, _encodeThemeMode(mode));
  }

  /// Updates the active [Locale] (`ru` or `en`) and persists it to [SettingsRepository].
  Future<void> setLocale(Locale locale) async {
    final normalized = locale.languageCode == 'en'
        ? const Locale('en')
        : const Locale('ru');
    final current = state.valueOrNull ?? const ThemeSettingsState();
    state = AsyncData(current.copyWith(locale: normalized));
    final repo = ref.read(settingsRepositoryProvider);
    await repo.setSetting(localeKey, normalized.languageCode);
  }

  static ThemeMode _decodeThemeMode(String? value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static String _encodeThemeMode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  static Locale _decodeLocale(String? value) {
    return switch (value) {
      'en' => const Locale('en'),
      _ => const Locale('ru'),
    };
  }
}

/// Global provider for theme mode and language preferences.
final themeControllerProvider =
    AsyncNotifierProvider<ThemeController, ThemeSettingsState>(
  ThemeController.new,
);
