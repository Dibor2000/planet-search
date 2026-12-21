import '../models/user_profile.dart';

/// Supported authentication providers (remote providers are planned for v2).
enum AuthProviderType {
  guest,
  yandex,
  email,
}

/// Persistence and authentication contract for local-first user profiles.
abstract interface class AuthRepository {
  Future<UserProfile?> getCurrentProfile();

  Stream<UserProfile?> watchCurrentProfile();

  Future<UserProfile> continueAsGuest({
    String displayName = 'Guest',
    String deviceId = 'local',
  });

  Future<bool> isFirstRunCompleted();

  Future<void> markFirstRunCompleted({
    String deviceId = 'local',
  });

  Future<void> signOut({
    String deviceId = 'local',
  });

  Future<UserProfile> signInWithProvider(AuthProviderType provider);
}
