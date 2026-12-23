/// Account data used by the UI. Passwords and tokens never enter DemoStore.
class TripMateUser {
  const TripMateUser({
    required this.id,
    required this.email,
    required this.name,
    this.avatar = 'initials',
  });

  final String id;
  final String email;
  final String name;
  final String avatar;
}

class AuthSnapshot {
  const AuthSnapshot({
    this.user,
    this.expired = false,
    this.recovery = false,
    this.sessionId,
  });

  final TripMateUser? user;
  final bool expired;

  /// Routing state from a verified recovery session, never from a URL marker.
  final bool recovery;

  /// A non-credential identifier used to reject late work from another session.
  final String? sessionId;
}

enum RegistrationOutcome { signedIn, confirmationRequired }

/// A safe, human-readable error. Never display raw server responses or tokens.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// This small boundary lets widget tests use a fake without contacting Supabase.
abstract interface class AuthRepository {
  AuthSnapshot get current;
  Stream<AuthSnapshot> get changes;

  Future<void> signIn({required String email, required String password});
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  });
  Future<void> resendConfirmation({required String email});
  Future<void> requestPasswordReset({required String email});
  Future<void> updatePassword({required String password});
  Future<void> refreshSession();
  Future<void> signOut();
  Future<void> updateProfile({required String name, required String avatar});
}

/// Optional capability keeps offline previews and auth test doubles isolated.
abstract interface class GoogleSignInRepository {
  Future<void> signInWithGoogle();
}
