import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import '../features/gallery/component_gallery_screen.dart';
import '../features/home/home_screen.dart';
import '../features/library/library_screen.dart';
import '../features/patent_detail/patent_detail_controller.dart';
import '../features/patent_detail/patent_detail_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/transfer/transfer_wizard_screen.dart';
import '../features/welcome/welcome_screen.dart';
import 'auth_controller.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

/// Builds a safe `/patent/:number` GoRouter location for any patent number
/// (including numbers with `/`, `%`, spaces, Unicode, or empty strings).
String buildPatentDetailLocation(String patentNumber, {String? fallbackId}) {
  final trimmedNumber = patentNumber.trim();
  final trimmedFallback = fallbackId?.trim() ?? '';
  final raw = trimmedNumber.isNotEmpty
      ? trimmedNumber
      : (trimmedFallback.isNotEmpty ? trimmedFallback : 'item');
  return '/patent/${Uri.encodeComponent(raw)}';
}

CustomTransitionPage<T> _buildSlidePage<T>({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  final duration =
      disableAnimations ? Duration.zero : const Duration(milliseconds: 260);
  return CustomTransitionPage<T>(
    key: state.pageKey,
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Provides the application's [GoRouter] configuration with onboarding redirect.
final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AsyncValue<AuthState>>(authControllerProvider, (_, __) {
    refreshNotifier.refresh();
  });

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider).valueOrNull;
      if (authState == null) {
        return null;
      }

      final onWelcome = state.matchedLocation == '/welcome';
      if (!authState.isSessionEntered) {
        return onWelcome ? null : '/welcome';
      }
      if (onWelcome) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (context, state) => _buildSlidePage<void>(
          context: context,
          state: state,
          child: const HomeScreen(),
        ),
      ),
      GoRoute(
        path: '/welcome',
        pageBuilder: (context, state) => _buildSlidePage<void>(
          context: context,
          state: state,
          child: const WelcomeScreen(),
        ),
      ),
      GoRoute(
        path: '/gallery',
        pageBuilder: (context, state) => _buildSlidePage<void>(
          context: context,
          state: state,
          child: const ComponentGalleryScreen(),
        ),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (context, state) => _buildSlidePage<void>(
          context: context,
          state: state,
          child: const SettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/library',
        pageBuilder: (context, state) => _buildSlidePage<void>(
          context: context,
          state: state,
          child: const LibraryScreen(),
        ),
      ),
      GoRoute(
        path: '/transfer',
        pageBuilder: (context, state) {
          final tab = state.uri.queryParameters['tab'];
          final initialTabIndex = tab == 'import' ? 1 : 0;
          return _buildSlidePage<void>(
            context: context,
            state: state,
            child: TransferWizardScreen(initialTabIndex: initialTabIndex),
          );
        },
      ),
      GoRoute(
        path: '/patent/:number',
        pageBuilder: (context, state) {
          // GoRouter already percent-decodes `pathParameters`; calling
          // `Uri.decodeComponent` again throws `Illegal percent encoding in URI`
          // whenever the patent number contains `%`.
          final number = state.pathParameters['number'] ?? '';
          final extra = state.extra;
          final args = switch (extra) {
            PatentDetailRouteArgs() => extra,
            Patent() => PatentDetailRouteArgs(patent: extra),
            _ => PatentDetailRouteArgs(
                patent: Patent(
                  id: number,
                  source: '',
                  number: number,
                  country: '',
                  title: number,
                  language: 'unknown',
                ),
              ),
          };
          return _buildSlidePage<void>(
            context: context,
            state: state,
            child: PatentDetailScreen(args: args),
          );
        },
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });
  return router;
});
