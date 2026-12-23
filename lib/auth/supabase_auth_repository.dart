import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';
import 'auth_repository.dart';
import 'password_recovery_state.dart';

/// Uses the stable supabase_flutter 2.x API. No database tables are needed yet.
class SupabaseAuthRepository implements AuthRepository, GoogleSignInRepository {
  SupabaseAuthRepository(
    this.client, {
    String? emailRedirectTo,
    PasswordRecoveryState? recoveryState,
    this.googleAvailability,
  }) : emailRedirectTo = emailRedirectTo ?? SupabaseConfig.emailRedirect,
       recoveryState = recoveryState ?? PasswordRecoveryState();

  final SupabaseClient client;
  final String emailRedirectTo;
  final PasswordRecoveryState recoveryState;
  final Future<bool?> Function()? googleAvailability;
  static const requestTimeout = Duration(seconds: 25);
  bool _mutationPending = false;

  @override
  AuthSnapshot get current {
    recoveryState.reconcile(client.auth.currentSession);
    return _snapshot(client.auth.currentSession);
  }

  @override
  Stream<AuthSnapshot> get changes => client.auth.onAuthStateChange
      .map((state) {
        recoveryState.observe(state);
        return _snapshot(state.session);
      })
      .transform(
        StreamTransformer<AuthSnapshot, AuthSnapshot>.fromHandlers(
          handleError: (error, stack, sink) =>
              sink.addError(authFailure(error), stack),
        ),
      );

  AuthSnapshot _snapshot(Session? session) {
    if (session == null) return const AuthSnapshot();
    final user = session.user;
    final metadata = user.userMetadata ?? <String, dynamic>{};
    final email = user.email ?? '';
    final fullName = metadata['full_name'];
    final fallback = email.split('@').first;
    final displayName = fullName is String && fullName.trim().isNotEmpty
        ? fullName.trim()
        : fallback.isNotEmpty
        ? fallback
        : 'Traveller';
    final avatar = metadata['tripmate_avatar'];
    return AuthSnapshot(
      user: TripMateUser(
        id: user.id,
        email: email,
        name: displayName.length > 40
            ? displayName.substring(0, 40)
            : displayName,
        avatar:
            const {'initials', 'mountain', 'forest', 'compass'}.contains(avatar)
            ? avatar as String
            : 'initials',
      ),
      expired: session.isExpired,
      recovery: recoveryState.matches(session),
      sessionId: PasswordRecoveryState.sessionIdFor(session),
    );
  }

  Future<T> _request<T>(
    Future<T> Function() operation, {
    bool mutation = false,
  }) async {
    if (mutation && _mutationPending) {
      throw const AuthFailure(
        'Your previous account request is still finishing. Please wait before trying again.',
        code: 'request_pending',
      );
    }
    if (mutation) _mutationPending = true;
    // A timeout does not cancel HTTP. Retain the lock until the actual SDK
    // operation finishes, so a late login cannot replace a second account.
    final request = Future<T>.sync(operation).whenComplete(() {
      if (mutation) _mutationPending = false;
    });
    try {
      return await request.timeout(requestTimeout);
    } on TimeoutException {
      throw AuthFailure(
        mutation
            ? 'This is taking longer than expected and may still complete. '
                  'Keep this page open and wait before trying again.'
            : 'The connection is taking too long. Check your internet and try again.',
        code: 'network_error',
      );
    } catch (error) {
      throw authFailure(error);
    }
  }

  @override
  Future<void> signInWithGoogle() => _request(() async {
    if (await googleAvailability?.call() == false) {
      throw const AuthFailure(
        'Google sign-in has not been set up for this app yet. Please sign in with email.',
        code: 'provider_disabled',
      );
    }
    final launched = await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: emailRedirectTo,
      authScreenLaunchMode: kIsWeb
          ? LaunchMode.platformDefault
          : LaunchMode.externalApplication,
      queryParams: const {'prompt': 'select_account'},
    );
    if (!launched) {
      throw const AuthFailure(
        'The Google sign-in window could not open. Please try again.',
      );
    }
  }, mutation: true);

  @override
  Future<void> signIn({required String email, required String password}) =>
      _request(() async {
        final response = await client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        );
        if (response.session == null) {
          throw const AuthFailure('Sign in did not finish. Please try again.');
        }
        recoveryState.clear();
      }, mutation: true);

  @override
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) => _request(() async {
    final response = await client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: emailRedirectTo,
      data: {'full_name': name.trim(), 'tripmate_avatar': 'initials'},
    );
    // Confirm-email projects return a user without an authenticated session.
    return response.session == null
        ? RegistrationOutcome.confirmationRequired
        : RegistrationOutcome.signedIn;
  }, mutation: true);

  @override
  Future<void> resendConfirmation({required String email}) =>
      _request(() async {
        await client.auth.resend(
          type: OtpType.signup,
          email: email.trim(),
          emailRedirectTo: emailRedirectTo,
        );
      }, mutation: true);

  @override
  Future<void> requestPasswordReset({required String email}) =>
      _request(() async {
        final redirect = Uri.parse(emailRedirectTo);
        await client.auth.resetPasswordForEmail(
          email.trim(),
          redirectTo: redirect
              .replace(
                queryParameters: {
                  ...redirect.queryParameters,
                  'flow': 'recovery',
                },
              )
              .removeFragment()
              .toString(),
        );
      }, mutation: true);

  @override
  Future<void> updatePassword({required String password}) => _request(() async {
    final before = client.auth.currentSession;
    if (before == null || before.isExpired || !recoveryState.matches(before)) {
      throw const AuthFailure(
        'Open a fresh reset link in the browser where you requested it.',
        code: 'recovery_session_required',
      );
    }
    final sessionId = PasswordRecoveryState.sessionIdFor(before);
    final response = await client.auth.updateUser(
      UserAttributes(password: password),
    );
    final after = client.auth.currentSession;
    if (response.user?.id != before.user.id ||
        after == null ||
        after.user.id != before.user.id ||
        PasswordRecoveryState.sessionIdFor(after) != sessionId ||
        (sessionId == null && after.accessToken != before.accessToken)) {
      throw const AuthFailure(
        'The account session changed. Please sign in with your new password.',
        code: 'session_changed',
      );
    }
  }, mutation: true);

  @override
  Future<void> refreshSession() => _request(() async {
    await client.auth.refreshSession();
  });

  @override
  Future<void> signOut() => _request(() async {
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } finally {
      if (client.auth.currentSession == null) {
        recoveryState.clear();
        await recoveryState.settled;
      }
    }
  });

  @override
  Future<void> updateProfile({required String name, required String avatar}) =>
      _request(() async {
        await client.auth.updateUser(
          UserAttributes(
            data: {'full_name': name.trim(), 'tripmate_avatar': avatar},
          ),
        );
      }, mutation: true);
}

/// Translates stable GoTrue codes, rather than exposing raw response bodies.
AuthFailure authFailure(Object error) {
  if (error is AuthFailure) return error;
  if (error is TimeoutException || error is AuthRetryableFetchException) {
    return const AuthFailure(
      'The connection is taking too long. Check your internet and try again.',
      code: 'network_error',
    );
  }
  if (error is AuthPKCEGrantCodeExchangeError) {
    return const AuthFailure(
      'This email link could not finish in this browser. Open it in the '
      'browser where you requested it, or request a new link.',
      code: 'confirmation_link_error',
    );
  }
  if (error is AuthException) {
    final message = switch (error.code) {
      'invalid_credentials' => 'The email or password is incorrect.',
      'email_not_confirmed' => 'Confirm your email before signing in.',
      'email_address_not_authorized' =>
        'Email delivery is restricted for this project. For this development '
            'test, use the Supabase project owner email. Other addresses need '
            'the project email service to be configured.',
      'over_email_send_rate_limit' => 'The project email limit has been reached. Please wait before requesting another email.',
      'over_request_rate_limit' || 'over_sms_send_rate_limit' =>
        'Too many attempts. Please wait and try again.',
      'weak_password' => 'Use at least 8 characters, including uppercase, lowercase and a number.',
      'same_password' =>
        'Choose a new password that is different from your current password.',
      'reauthentication_needed' || 'reauthentication_not_valid' =>
        'Please request a fresh reset link before changing your password.',
      'user_already_exists' || 'email_exists' =>
        'An account may already use this email. Try signing in.',
      'email_address_invalid' || 'validation_failed' =>
        'Check your email address and the details in the form.',
      'signup_disabled' || 'email_provider_disabled' => 'Email registration is unavailable. Check the project email sign-up settings.',
      'user_banned' =>
        'This account cannot sign in. Please contact the project owner.',
      'session_not_found' ||
      'refresh_token_not_found' ||
      'refresh_token_already_used' =>
        'Your session has ended. Please sign in again.',
      'otp_expired' ||
      'flow_state_not_found' ||
      'flow_state_expired' ||
      'bad_code_verifier' =>
        'This link has expired or was opened in another browser. Try signing '
            'in, or request a new email link.',
      _ =>
        error.statusCode == '429'
            ? 'Too many attempts. Please wait and try again.'
            : 'The account request could not be completed. Please try again.',
    };
    return AuthFailure(message, code: error.code);
  }
  return const AuthFailure(
    'We could not connect to your account. Check your internet and try again.',
    code: 'network_error',
  );
}
