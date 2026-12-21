import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import 'error_boundary.dart';
import 'router.dart';
import 'theme_controller.dart';

/// Root application widget wiring routing, theming, and localization.
class PatentSearchApp extends ConsumerWidget {
  const PatentSearchApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settingsAsync = ref.watch(themeControllerProvider);
    final settings = settingsAsync.valueOrNull ?? const ThemeSettingsState();

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: settings.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (context, child) {
        return AppErrorBoundary(
          onBackToHome: () => router.go('/'),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
