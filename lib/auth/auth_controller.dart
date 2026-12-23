import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth_repository.dart';

export 'auth_repository.dart';

/// Coordinates the auth gate; it does not own trips or store passwords.
class AuthController extends ChangeNotifier {
  AuthController(
    this.repository, {
    String? initialNotice,
    bool initialRecoveryLinkFailure = false,
  }) : _snapshot = repository.current,
       _callbackNotice = initialNotice,
       _recoveryLinkFailed = initialRecoveryLinkFailure {
    _subscription = repository.changes.listen(
      _accept,
      onError: (Object error, StackTrace stackTrace) {
        if (_disposed) return;
        _snapshot = repository.current;
        _sessionError = _message(error);
        _restoring = false;
        notifyListeners();
      },
    );
    if (requiresRefresh) {
      // The Flutter SDK restores stored sessions before refreshing expired JWTs.
      scheduleMicrotask(retrySession);
    }
  }

  final AuthRepository repository;
  late final StreamSubscription<AuthSnapshot> _subscription;
  AuthSnapshot _snapshot;
  bool _disposed = false;
  bool _restoring = false;
  bool _refreshRequest = false;
  String? _sessionError;
  String? _callbackNotice;
  String? _signOutNotice;
  bool _completingRecovery = false;
  bool _recoveryLinkFailed;

  TripMateUser? get user => _snapshot.user;
  bool get requiresRefresh => _snapshot.user != null && _snapshot.expired;
  bool get isAuthenticated =>
      user != null && !requiresRefresh && !isPasswordRecovery;
  bool get isPasswordRecovery => user != null && _snapshot.recovery;
  bool get recoveryLinkFailed => _recoveryLinkFailed;
  bool get restoring => _restoring;
  String? get sessionError => _sessionError ?? _callbackNotice;
  String? get signOutNotice => _signOutNotice;

  static String _message(Object error) => error is AuthFailure
      ? error.message
      : 'We could not connect to your account. Check your connection and try again.';

  void _accept(AuthSnapshot value) {
    if (_disposed) return;
    _snapshot = value;
    if (value.recovery && !value.expired && value.user != null) {
      _recoveryLinkFailed = false;
    }
    if (!value.expired) {
      _sessionError = null;
      _restoring = false;
    }
    if (value.user != null) {
      _signOutNotice = null;
      _callbackNotice = null;
    }
    notifyListeners();
    if (requiresRefresh && !_refreshRequest) {
      scheduleMicrotask(retrySession);
    }
  }

  bool get canSignInWithGoogle => repository is GoogleSignInRepository;
  Future<void> signInWithGoogle() async {
    final capability = repository;
    if (capability is! GoogleSignInRepository) {
      throw const AuthFailure(
        'Google sign-in is not available in this preview.',
      );
    }
    _callbackNotice = null;
    _recoveryLinkFailed = false;
    await (capability as GoogleSignInRepository).signInWithGoogle();
    // The verified OAuth callback, rather than opening the browser, signs in.
  }

  Future<void> signIn({required String email, required String password}) async {
    _callbackNotice = null;
    _recoveryLinkFailed = false;
    await repository.signIn(email: email.trim(), password: password);
    _accept(repository.current);
    if (!isAuthenticated) {
      throw const AuthFailure('Sign in did not finish. Please try again.');
    }
  }

  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    _callbackNotice = null;
    final outcome = await repository.signUp(
      name: name.trim(),
      email: email.trim(),
      password: password,
    );
    _accept(repository.current);
    return outcome;
  }

  Future<void> resendConfirmation({required String email}) =>
      repository.resendConfirmation(email: email.trim());

  Future<void> requestPasswordReset({required String email}) =>
      repository.requestPasswordReset(email: email.trim());

  void dismissRecoveryLinkFailure() {
    _recoveryLinkFailed = false;
    notifyListeners();
  }

  Future<void> completePasswordRecovery({required String password}) async {
    if (_completingRecovery) return;
    final account = repository.current;
    if (!account.recovery || account.user == null || account.expired) {
      throw const AuthFailure(
        'Open a fresh reset link in the browser where you requested it.',
        code: 'recovery_session_required',
      );
    }
    _completingRecovery = true;
    try {
      await repository.updatePassword(password: password);
      if (_disposed) return;
      final after = repository.current;
      // Never sign out a different account/session after a slow password save.
      if (after.user?.id != account.user!.id ||
          after.sessionId != account.sessionId ||
          !after.recovery) {
        throw const AuthFailure(
          'The account session changed. Please sign in with your new password.',
          code: 'session_changed',
        );
      }
      await signOut();
      _callbackNotice = 'Password updated. Sign in with your new password.';
      if (!_disposed) notifyListeners();
    } finally {
      _completingRecovery = false;
    }
  }

  Future<void> retrySession() async {
    if (_disposed || _refreshRequest || !requiresRefresh) return;
    _refreshRequest = true;
    _restoring = true;
    _sessionError = null;
    notifyListeners();
    try {
      await repository.refreshSession();
      if (_disposed) return;
      _snapshot = repository.current;
      if (requiresRefresh) {
        _sessionError =
            'Your session could not be refreshed. Try again or sign out.';
      }
    } catch (error) {
      if (_disposed) return;
      _snapshot = repository.current;
      _sessionError = _message(error);
    } finally {
      _refreshRequest = false;
      if (!_disposed) {
        _restoring = false;
        notifyListeners();
      }
    }
  }

  Future<void> signOut() async {
    try {
      await repository.signOut();
    } catch (error) {
      // gotrue clears its local session before attempting server revocation.
      // A network failure after that must never re-open the old account.
      if (repository.current.user != null) {
        if (error is AuthFailure) rethrow;
        throw AuthFailure(_message(error));
      }
      _signOutNotice =
          'Signed out on this device. The server could not be '
          'reached to finish revoking this session.';
    } finally {
      _accept(repository.current);
    }
  }

  Future<void> updateProfile({
    required String name,
    required String avatar,
  }) async {
    if (!isAuthenticated) {
      throw const AuthFailure(
        'Please sign in again before changing your profile.',
      );
    }
    await repository.updateProfile(name: name.trim(), avatar: avatar);
    _accept(repository.current);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
