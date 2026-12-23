import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tripmate/auth/auth_repository.dart';
import 'package:tripmate/auth/supabase_auth_repository.dart';

// These fakes implement the stable SDK interfaces. They construct no real
// Supabase/HTTP client and can never send a request or confirmation email.
class AdapterClient implements SupabaseClient {
  AdapterClient(this.auth);

  @override
  final GoTrueClient auth;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unused SDK member: ${invocation.memberName}');
}

class AdapterAuth implements GoTrueClient {
  final events = StreamController<AuthState>.broadcast();
  Session? session;
  AuthResponse? signUpResponse;
  AuthResponse? signInResponse;
  Object? signInError;
  Completer<AuthResponse>? pendingSignIn;
  int signInCalls = 0;
  int signUpCalls = 0;
  String? lastEmail;
  String? lastPassword;
  String? lastRedirect;
  Map<String, dynamic>? lastData;
  OtpType? lastResendType;
  SignOutScope? lastSignOutScope;
  UserAttributes? lastAttributes;
  int resetCalls = 0;
  int updateCalls = 0;
  Completer<void>? pendingUpdate;

  @override
  Session? get currentSession => session;

  @override
  Stream<AuthState> get onAuthStateChange => events.stream;

  @override
  Future<AuthResponse> signUp({
    String? email,
    String? phone,
    required String password,
    String? emailRedirectTo,
    Map<String, dynamic>? data,
    String? captchaToken,
    OtpChannel channel = OtpChannel.sms,
  }) async {
    signUpCalls++;
    lastEmail = email;
    lastPassword = password;
    lastRedirect = emailRedirectTo;
    lastData = data;
    final response = signUpResponse ?? AuthResponse(user: sdkUser('pending'));
    session = response.session;
    return response;
  }

  @override
  Future<AuthResponse> signInWithPassword({
    String? email,
    String? phone,
    required String password,
    String? captchaToken,
  }) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signInError != null) throw signInError!;
    final response = pendingSignIn != null
        ? await pendingSignIn!.future
        : signInResponse ?? AuthResponse(session: sdkSession('account'));
    session = response.session;
    return response;
  }

  @override
  Future<ResendResponse> resend({
    String? email,
    String? phone,
    required OtpType type,
    String? emailRedirectTo,
    String? captchaToken,
  }) async {
    lastEmail = email;
    lastRedirect = emailRedirectTo;
    lastResendType = type;
    return ResendResponse();
  }

  @override
  Future<UserResponse> updateUser(
    UserAttributes attributes, {
    String? emailRedirectTo,
  }) async {
    updateCalls++;
    final originalUser = session?.user ?? sdkUser('account');
    lastAttributes = attributes;
    if (pendingUpdate != null) await pendingUpdate!.future;
    return UserResponse.fromJson(originalUser.toJson());
  }

  @override
  Future<void> resetPasswordForEmail(
    String email, {
    String? redirectTo,
    String? captchaToken,
  }) async {
    resetCalls++;
    lastEmail = email;
    lastRedirect = redirectTo;
  }

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async =>
      AuthResponse(session: session);

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    lastSignOutScope = scope;
    session = null;
    events.add(const AuthState(AuthChangeEvent.signedOut, null));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unused SDK member: ${invocation.memberName}');
}

User sdkUser(String id, {Map<String, dynamic>? metadata}) => User(
  id: id,
  appMetadata: const {},
  userMetadata: metadata ?? const {'full_name': '  Test Traveller  '},
  aud: 'authenticated',
  email: '$id@example.com',
  createdAt: '2026-12-12T00:00:00Z',
);

Session sdkSession(
  String id, {
  bool expired = false,
  Map<String, dynamic>? metadata,
}) =>
    Session(
        accessToken: 'local-test-placeholder',
        refreshToken: 'local-test-placeholder',
        tokenType: 'bearer',
        user: sdkUser(id, metadata: metadata),
      )
      ..expiresAt =
          DateTime.now()
              .add(Duration(hours: expired ? -1 : 1))
              .millisecondsSinceEpoch ~/
          1000;

void main() {
  late AdapterAuth sdk;
  late SupabaseAuthRepository repository;

  setUp(() {
    sdk = AdapterAuth();
    repository = SupabaseAuthRepository(
      AdapterClient(sdk),
      emailRedirectTo: 'http://localhost:8080/',
    );
  });

  tearDown(() => sdk.events.close());

  test('Reset request uses recovery redirect and never signs in', () async {
    await repository.requestPasswordReset(email: '  traveller@example.com  ');
    expect(sdk.resetCalls, 1);
    expect(sdk.lastEmail, 'traveller@example.com');
    expect(sdk.lastRedirect, 'http://localhost:8080/?flow=recovery');
    expect(sdk.signInCalls, 0);
    expect(repository.current.user, isNull);
  });

  test(
    'SDK password save requires recovery and changes only the password',
    () async {
      sdk.session = sdkSession('account');
      await expectLater(
        repository.updatePassword(password: ' NewPass123! '),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.code,
            'code',
            'recovery_session_required',
          ),
        ),
      );
      expect(sdk.updateCalls, 0);
      repository.recoveryState.observe(
        AuthState(AuthChangeEvent.passwordRecovery, sdk.session),
      );
      expect(repository.current.recovery, isTrue);
      await repository.updatePassword(password: ' NewPass123! ');
      expect(sdk.lastAttributes?.password, ' NewPass123! ');
      expect(sdk.lastAttributes?.email, isNull);
      expect(sdk.lastAttributes?.data, isNull);
      await repository.signOut();
      expect(repository.current.recovery, isFalse);
    },
  );

  test(
    'Password response for an old session is rejected after account switch',
    () async {
      sdk.session = sdkSession('account');
      repository.recoveryState.observe(
        AuthState(AuthChangeEvent.passwordRecovery, sdk.session),
      );
      sdk.pendingUpdate = Completer<void>();
      final pending = repository.updatePassword(password: 'NewPass123!');
      final rejected = expectLater(
        pending,
        throwsA(
          isA<AuthFailure>().having((e) => e.code, 'code', 'session_changed'),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      sdk.session = sdkSession('other');
      sdk.pendingUpdate!.complete();
      await rejected;
      expect(repository.current.user?.id, 'other');
      expect(repository.current.recovery, isFalse);
    },
  );

  test('SDK signup with only a user requires email confirmation', () async {
    final outcome = await repository.signUp(
      name: '  Test Traveller  ',
      email: '  traveller@example.com  ',
      password: ' Travel123! ',
    );
    expect(outcome, RegistrationOutcome.confirmationRequired);
    expect(repository.current.user, isNull);
    expect(sdk.lastEmail, 'traveller@example.com');
    expect(sdk.lastPassword, ' Travel123! ');
    expect(sdk.lastRedirect, 'http://localhost:8080/');
    expect(sdk.lastData, {
      'full_name': 'Test Traveller',
      'tripmate_avatar': 'initials',
    });
    sdk.signUpResponse = AuthResponse(session: sdkSession('confirmed'));
    expect(
      await repository.signUp(
        name: 'Traveller',
        email: 'confirmed@example.com',
        password: 'Travel123!',
      ),
      RegistrationOutcome.signedIn,
    );
    expect(repository.current.user?.id, 'confirmed');
  });

  test(
    'SDK sign-in must return a session and preserves password whitespace',
    () async {
      sdk.signInResponse = AuthResponse(user: sdkUser('unconfirmed'));
      await expectLater(
        repository.signIn(
          email: '  account@example.com  ',
          password: ' Password1 ',
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(repository.current.user, isNull);
      expect(sdk.lastEmail, 'account@example.com');
      expect(sdk.lastPassword, ' Password1 ');
      // A failed request releases the single-flight lock.
      sdk.signInResponse = AuthResponse(session: sdkSession('confirmed'));
      await repository.signIn(
        email: 'confirmed@example.com',
        password: 'Password1',
      );
      expect(repository.current.user?.id, 'confirmed');
    },
  );

  testWidgets(
    'Timed-out login retains its lock until the SDK actually finishes',
    (tester) async {
      sdk.pendingSignIn = Completer<AuthResponse>();
      final first = repository.signIn(
        email: 'first@example.com',
        password: 'Password1',
      );
      final timedOut = expectLater(
        first,
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.code,
            'code',
            'network_error',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 26));
      await timedOut;
      await expectLater(
        repository.signIn(email: 'second@example.com', password: 'Password2'),
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.code,
            'code',
            'request_pending',
          ),
        ),
      );
      await expectLater(
        repository.signUp(
          name: 'Second',
          email: 'second@example.com',
          password: 'Password2',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.code,
            'code',
            'request_pending',
          ),
        ),
      );
      expect(sdk.signInCalls, 1);
      expect(sdk.signUpCalls, 0);
      sdk.pendingSignIn!.complete(AuthResponse(session: sdkSession('first')));
      await tester.pump();
      sdk.pendingSignIn = null;
      sdk.signInResponse = AuthResponse(session: sdkSession('second'));
      await repository.signIn(
        email: 'second@example.com',
        password: 'Password2',
      );
      expect(sdk.signInCalls, 2);
      expect(repository.current.user?.id, 'second');
      expect(tester.takeException(), isNull);
    },
  );

  test('Metadata and session expiry are projected without exposing tokens', () {
    sdk.session = sdkSession(
      'expired',
      expired: true,
      metadata: {
        'full_name': '  Travel Friend  ',
        'tripmate_avatar': 'unrecognized-avatar',
      },
    );
    final snapshot = repository.current;
    expect(snapshot.expired, isTrue);
    expect(snapshot.user?.name, 'Travel Friend');
    expect(snapshot.user?.avatar, 'initials');
    sdk.session = sdkSession('fallback', metadata: {});
    expect(repository.current.user?.name, 'fallback');
    expect(repository.current.expired, isFalse);
  });

  test(
    'Resend, profile updates and signout use only their intended SDK actions',
    () async {
      await repository.resendConfirmation(email: '  traveller@example.com  ');
      expect(sdk.lastResendType, OtpType.signup);
      expect(sdk.lastRedirect, 'http://localhost:8080/');
      expect(sdk.lastEmail, 'traveller@example.com');
      await repository.updateProfile(
        name: '  Updated Name  ',
        avatar: 'compass',
      );
      expect(sdk.lastAttributes?.data, {
        'full_name': 'Updated Name',
        'tripmate_avatar': 'compass',
      });
      expect(sdk.lastAttributes?.email, isNull);
      expect(sdk.lastAttributes?.password, isNull);
      sdk.session = sdkSession('account');
      await repository.signOut();
      expect(sdk.lastSignOutScope, SignOutScope.local);
      expect(repository.current.user, isNull);
    },
  );

  test(
    'Known errors are actionable and unknown server bodies stay private',
    () async {
      sdk.signInError = const AuthException(
        'raw response with private diagnostics',
        code: 'invalid_credentials',
      );
      await expectLater(
        repository.signIn(email: 'account@example.com', password: 'Password1'),
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.message,
            'message',
            'The email or password is incorrect.',
          ),
        ),
      );
      final restricted = authFailure(
        const AuthException(
          'raw diagnostics',
          code: 'email_address_not_authorized',
        ),
      );
      expect(restricted.message, contains('Email delivery is restricted'));
      final unknown = authFailure(
        const AuthException('raw token private-data', code: 'new_server_error'),
      );
      expect(unknown.message, isNot(contains('private-data')));
      expect(unknown.message, isNot(contains('raw token')));
      final rateLimited = authFailure(
        const AuthException('raw rate data', statusCode: '429'),
      );
      expect(rateLimited.message, contains('Too many attempts'));
    },
  );

  test('Auth stream errors become safe failures and signed-out events clear identity', () async {
    final error = Completer<Object>();
    final signedOut = Completer<AuthSnapshot>();
    final subscription = repository.changes.listen(
      (snapshot) => signedOut.complete(snapshot),
      onError: (Object failure) => error.complete(failure),
    );
    sdk.events.addError(
      const AuthPKCEGrantCodeExchangeError('private verifier detail'),
    );
    final failure = await error.future;
    expect(failure, isA<AuthFailure>());
    expect((failure as AuthFailure).code, 'confirmation_link_error');
    expect(failure.message, isNot(contains('private verifier detail')));
    sdk.events.add(const AuthState(AuthChangeEvent.signedOut, null));
    expect((await signedOut.future).user, isNull);
    await subscription.cancel();
  });
}
