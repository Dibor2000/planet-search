import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patent_search_core/patent_search_core.dart';

import 'database_provider.dart';

/// Current authentication and onboarding state for the desktop app.
@immutable
class AuthState {
  const AuthState({
    this.isFirstRunCompleted = false,
    this.isSessionEntered = false,
    this.profile,
  });

  final bool isFirstRunCompleted;
  final bool isSessionEntered;
  final UserProfile? profile;

  AuthState copyWith({
    bool? isFirstRunCompleted,
    bool? isSessionEntered,
    UserProfile? profile,
    bool clearProfile = false,
  }) {
    return AuthState(
      isFirstRunCompleted: isFirstRunCompleted ?? this.isFirstRunCompleted,
      isSessionEntered: isSessionEntered ?? this.isSessionEntered,
      profile: clearProfile ? null : (profile ?? this.profile),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthState &&
        other.isFirstRunCompleted == isFirstRunCompleted &&
        other.isSessionEntered == isSessionEntered &&
        other.profile == profile;
  }

  @override
  int get hashCode =>
      Object.hash(isFirstRunCompleted, isSessionEntered, profile);
}

/// Manages onboarding completion and the active local [UserProfile].
class AuthController extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    final repo = ref.watch(authRepositoryProvider);
    final isFirstRunCompleted = await repo.isFirstRunCompleted();
    final profile = await repo.getCurrentProfile();
    return AuthState(
      isFirstRunCompleted: isFirstRunCompleted,
      isSessionEntered: profile != null && !profile.isGuest,
      profile: profile,
    );
  }

  /// Reuses the existing guest profile if present or creates a new local guest
  /// profile, marks onboarding complete, and enters the current session.
  Future<UserProfile> continueAsGuest({String? displayName}) async {
    final repo = ref.read(authRepositoryProvider);
    final existing = await repo.getCurrentProfile();
    final trimmed = displayName?.trim();
    final UserProfile profile;
    if (existing != null &&
        existing.isGuest &&
        (trimmed == null || trimmed.isEmpty)) {
      profile = existing;
    } else {
      profile = await repo.continueAsGuest(
        displayName:
            (trimmed != null && trimmed.isNotEmpty) ? trimmed : 'Guest',
      );
    }
    await repo.markFirstRunCompleted();
    state = AsyncData(
      AuthState(
        isFirstRunCompleted: true,
        isSessionEntered: true,
        profile: profile,
      ),
    );
    return profile;
  }
}

/// Global provider for onboarding and local user profile state.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
