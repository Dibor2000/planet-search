import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import 'theme_controller.dart';

/// Compact single-icon theme toggle button (Light <-> Dark).
///
/// Language selection and the 3-way Light/Dark/System selector live in Settings.
class AppearanceControls extends ConsumerWidget {
  const AppearanceControls({
    this.toggleButtonKey = const Key('theme_toggle_button'),
    super.key,
  });

  final Key toggleButtonKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final colors = context.colors;
    final settingsAsync = ref.watch(themeControllerProvider);
    final settings = settingsAsync.valueOrNull ?? const ThemeSettingsState();
    final controller = ref.read(themeControllerProvider.notifier);

    final effectiveBrightness = switch (settings.themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => Theme.of(context).brightness,
    };
    final isDark = effectiveBrightness == Brightness.dark;
    final nextMode = isDark ? ThemeMode.light : ThemeMode.dark;
    final tooltip = isDark ? l10n.themeToggleToLight : l10n.themeToggleToDark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return AppTooltip(
      message: tooltip,
      child: IconButton(
        key: toggleButtonKey,
        tooltip: tooltip,
        onPressed: () => controller.setThemeMode(nextMode),
        icon: AnimatedSwitcher(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 200),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: Icon(
            isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            key: ValueKey<bool>(isDark),
            size: 20,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
