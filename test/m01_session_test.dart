import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/auth/auth_controller.dart';
import 'package:tripmate/auth/supabase_auth_repository.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/screens/admin.dart';
import 'package:tripmate/screens/auth_recovery.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

const accountA = TripMateUser(
  id: 'account-a',
  email: 'a@example.com',
  name: 'Ayesha',
);
const accountB = TripMateUser(
  id: 'account-b',
  email: 'b@example.com',
  name: 'Bilal',
);

class SessionRepository implements AuthRepository {
  SessionRepository([this.snapshot = const AuthSnapshot()]);
  AuthSnapshot snapshot;
  final events = StreamController<AuthSnapshot>.broadcast(sync: true);
  Completer<void>? refreshWait;
  AuthFailure? refreshFailure;
  bool signOutNetworkFailure = false;
  int refreshCalls = 0;
  Completer<void>? passwordWait;
  int passwordUpdates = 0;
  int signOutCalls = 0;

  @override
  AuthSnapshot get current => snapshot;
  @override
  Stream<AuthSnapshot> get changes => events.stream;

  void emit(AuthSnapshot value) {
    snapshot = value;
    events.add(value);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    emit(const AuthSnapshot(user: accountA));
  }

  @override
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async => RegistrationOutcome.confirmationRequired;

  @override
  Future<void> resendConfirmation({required String email}) async {}

  @override
  Future<void> requestPasswordReset({required String email}) async {}

  @override
  Future<void> updatePassword({required String password}) async {
    passwordUpdates++;
    if (passwordWait != null) await passwordWait!.future;
  }

  @override
  Future<void> refreshSession() async {
    refreshCalls++;
    if (refreshWait != null) await refreshWait!.future;
    if (refreshFailure != null) throw refreshFailure!;
    emit(
      AuthSnapshot(
        user: snapshot.user,
        recovery: snapshot.recovery,
        sessionId: snapshot.sessionId,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    emit(const AuthSnapshot());
    if (signOutNetworkFailure) {
      throw const AuthFailure('No connection', code: 'network_error');
    }
  }

  @override
  Future<void> updateProfile({
    required String name,
    required String avatar,
  }) async {
    final user = snapshot.user!;
    emit(
      AuthSnapshot(
        user: TripMateUser(
          id: user.id,
          email: user.email,
          name: name,
          avatar: avatar,
        ),
      ),
    );
  }
}

AuthController controllerFor(SessionRepository repository) {
  final controller = AuthController(repository);
  addTearDown(() async {
    controller.dispose();
    await repository.events.close();
  });
  return controller;
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('Password update requires a verified recovery session', () async {
    final repository = SessionRepository(const AuthSnapshot(user: accountA));
    final controller = controllerFor(repository);
    await expectLater(
      controller.completePasswordRecovery(password: 'Travel123!'),
      throwsA(
        isA<AuthFailure>().having(
          (e) => e.code,
          'code',
          'recovery_session_required',
        ),
      ),
    );
    expect(repository.passwordUpdates, 0);
    expect(repository.signOutCalls, 0);
  });

  test(
    'Password recovery ends with sign-out and a new-password notice',
    () async {
      final repository = SessionRepository(
        const AuthSnapshot(
          user: accountA,
          recovery: true,
          sessionId: 'session-a',
        ),
      );
      final controller = controllerFor(repository);
      expect(controller.isPasswordRecovery, isTrue);
      expect(controller.isAuthenticated, isFalse);
      await controller.completePasswordRecovery(password: 'Travel123!');
      expect(repository.passwordUpdates, 1);
      expect(repository.signOutCalls, 1);
      expect(controller.user, isNull);
      expect(controller.sessionError, contains('Password updated'));
    },
  );

  test(
    'Late password save cannot sign out a different account or new session',
    () async {
      for (final replacement in [
        const AuthSnapshot(
          user: accountB,
          recovery: true,
          sessionId: 'session-b',
        ),
        const AuthSnapshot(
          user: accountA,
          recovery: true,
          sessionId: 'session-a-new',
        ),
      ]) {
        final repository = SessionRepository(
          const AuthSnapshot(
            user: accountA,
            recovery: true,
            sessionId: 'session-a',
          ),
        )..passwordWait = Completer<void>();
        final controller = controllerFor(repository);
        final request = controller.completePasswordRecovery(
          password: 'Travel123!',
        );
        final failed = expectLater(
          request,
          throwsA(
            isA<AuthFailure>().having((e) => e.code, 'code', 'session_changed'),
          ),
        );
        repository.emit(replacement);
        repository.passwordWait!.complete();
        await failed;
        expect(repository.signOutCalls, 0);
        expect(controller.user?.id, replacement.user!.id);
      }
    },
  );

  testWidgets('Recovery callback gates home and removes protected navigation', (
    tester,
  ) async {
    final repository = SessionRepository(
      const AuthSnapshot(user: accountA, sessionId: 'session-a'),
    );
    final controller = controllerFor(repository);
    await tester.pumpWidget(TripMateApp(auth: controller));
    await tester.pumpAndSettle();
    expect(find.byType(MainShell), findsOneWidget);
    repository.emit(
      const AuthSnapshot(
        user: accountA,
        recovery: true,
        sessionId: 'recovery-a',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PasswordRecoveryScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    final context = tester.element(find.byType(PasswordRecoveryScreen));
    Navigator.of(context).pushNamed('/login');
    await tester.pumpAndSettle();
    expect(find.text('Choose a new password'), findsWidgets);
    expect(find.byType(MainShell), findsNothing);
    await controller.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(PasswordRecoveryScreen), findsNothing);
    expect(find.byType(MainShell), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Failed recovery link never selects an existing account for reset',
    (tester) async {
      final repository = SessionRepository(
        const AuthSnapshot(user: accountB, sessionId: 'normal-b'),
      );
      final controller = AuthController(
        repository,
        initialRecoveryLinkFailure: true,
      );
      addTearDown(() async {
        controller.dispose();
        await repository.events.close();
      });
      await tester.pumpWidget(TripMateApp(auth: controller));
      await tester.pumpAndSettle();
      expect(
        find.text('Open the reset link in your TripMate browser'),
        findsOneWidget,
      );
      expect(find.byType(PasswordRecoveryScreen), findsNothing);
      expect(repository.passwordUpdates, 0);
      await tapVisible(tester, find.text('Continue with this account'));
      expect(find.byType(MainShell), findsOneWidget);
      expect(controller.user?.id, accountB.id);
      expect(repository.signOutCalls, 0);
    },
  );

  test(
    'Initial callback notice survives a signed-out initial session event',
    () async {
      final repository = SessionRepository();
      final controller = AuthController(
        repository,
        initialNotice: 'Try the confirmation link in the original browser.',
      );
      addTearDown(() async {
        controller.dispose();
        await repository.events.close();
      });
      repository.emit(const AuthSnapshot());
      expect(controller.sessionError, contains('original browser'));
      repository.emit(const AuthSnapshot(user: accountA));
      expect(controller.sessionError, isNull);
    },
  );

  test(
    'Pending email confirmation never creates an authenticated session',
    () async {
      final repository = SessionRepository();
      final controller = controllerFor(repository);
      final result = await controller.signUp(
        name: 'Ayesha',
        email: 'a@example.com',
        password: 'Travel123!',
      );
      expect(result, RegistrationOutcome.confirmationRequired);
      expect(controller.isAuthenticated, isFalse);
      expect(controller.user, isNull);
    },
  );

  test(
    'Expired session is gated, failed refresh is handled, retry recovers',
    () async {
      final repository = SessionRepository(
        const AuthSnapshot(user: accountA, expired: true),
      )..refreshFailure = const AuthFailure('Connect to the internet');
      final controller = controllerFor(repository);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isAuthenticated, isFalse);
      expect(controller.requiresRefresh, isTrue);
      expect(controller.restoring, isFalse);
      expect(controller.sessionError, 'Connect to the internet');
      expect(repository.refreshCalls, 1);
      repository.refreshFailure = null;
      await controller.retrySession();
      expect(controller.isAuthenticated, isTrue);
      expect(controller.sessionError, isNull);
    },
  );

  test(
    'Auth stream errors are handled without an unhandled exception',
    () async {
      final repository = SessionRepository(const AuthSnapshot(user: accountA));
      final controller = controllerFor(repository);
      repository.snapshot = const AuthSnapshot(user: accountA, expired: true);
      repository.events.addError(
        const AuthFailure('Connection lost'),
        StackTrace.current,
      );
      expect(controller.isAuthenticated, isFalse);
      expect(controller.sessionError, 'Connection lost');
    },
  );

  test(
    'Local sign out stays signed out if server revocation cannot connect',
    () async {
      final repository = SessionRepository(const AuthSnapshot(user: accountA))
        ..signOutNetworkFailure = true;
      final controller = controllerFor(repository);
      await controller.signOut();
      expect(controller.user, isNull);
      expect(controller.isAuthenticated, isFalse);
      expect(controller.signOutNotice, contains('Signed out on this device'));
    },
  );

  test('Known backend errors are mapped without exposing raw server text', () {
    expect(
      authFailure(
        const AuthException('sensitive response', code: 'invalid_credentials'),
      ).message,
      'The email or password is incorrect.',
    );
    expect(
      authFailure(const AuthException('raw', code: 'email_not_confirmed')).code,
      'email_not_confirmed',
    );
    expect(
      authFailure(const AuthException('raw token', code: 'unknown')).message,
      isNot(contains('raw token')),
    );
    expect(authFailure(TimeoutException('raw url')).code, 'network_error');
  });

  testWidgets(
    'Restored account has no samples; same-user refresh preserves drafts',
    (tester) async {
      final repository = SessionRepository(const AuthSnapshot(user: accountA));
      final controller = controllerFor(repository);
      await tester.pumpWidget(TripMateApp(auth: controller));
      await tester.pumpAndSettle();
      final store = tester.widget<MainShell>(find.byType(MainShell)).store;
      expect(store.isDemo, isFalse);
      expect(store.accountId, accountA.id);
      expect(store.trips, isEmpty);
      expect(find.text('Hunza Adventure'), findsNothing);
      expect(find.textContaining(', Ayesha!'), findsOneWidget);
      final now = DateTime.now();
      store.saveTrip(
        Trip(
          id: 'private-draft',
          title: 'A private draft',
          destination: destinations.first,
          start: now,
          end: now,
          budget: 100000,
          group: false,
        ),
      );
      store.favorites.add(destinations.first.name);
      repository.emit(const AuthSnapshot(user: accountA));
      await tester.pumpAndSettle();
      expect(store.trips.single.id, 'private-draft');
      await controller.updateProfile(name: 'Ayesha Khan', avatar: 'compass');
      await tester.pumpAndSettle();
      expect(store.name, 'Ayesha Khan');
      expect(store.avatar, 'compass');
      expect(store.trips.single.id, 'private-draft');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Sign out closes nested account pages and isolates the next user',
    (tester) async {
      final repository = SessionRepository(const AuthSnapshot(user: accountA));
      final controller = controllerFor(repository);
      await tester.pumpWidget(TripMateApp(auth: controller));
      await tester.pumpAndSettle();
      final store = tester.widget<MainShell>(find.byType(MainShell)).store;
      store.favorites.add(destinations.first.name);
      final now = DateTime.now();
      store.saveTrip(
        Trip(
          id: 'only-a',
          title: 'Private A',
          destination: destinations.first,
          start: now,
          end: now,
          budget: 123000,
          group: false,
        ),
      );
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Account'),
        ),
      );
      await tapVisible(tester, find.byKey(const ValueKey('profile_edit')));
      expect(find.text('Personal details'), findsOneWidget);
      await controller.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(MainShell), findsNothing);
      expect(find.text('Personal details'), findsNothing);
      expect(store.trips, isEmpty);
      expect(store.favorites, isEmpty);
      repository.emit(const AuthSnapshot(user: accountB));
      await tester.pumpAndSettle();
      expect(find.textContaining(', Bilal!'), findsOneWidget);
      expect(store.accountId, accountB.id);
      expect(store.trips, isEmpty);
      expect(store.favorites, isEmpty);
      expect(find.text('Private A'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Live demo is isolated and real admin route has no demo login', (
    tester,
  ) async {
    final repository = SessionRepository();
    final controller = controllerFor(repository);
    await tester.pumpWidget(TripMateApp(auth: controller));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_demo')));
    final store = tester.widget<MainShell>(find.byType(MainShell)).store;
    expect(store.isDemo, isTrue);
    expect(store.trips.length, 2);
    expect(controller.isAuthenticated, isFalse);
    repository.emit(const AuthSnapshot(user: accountB));
    await tester.pumpAndSettle();
    expect(store.isDemo, isFalse);
    expect(store.trips, isEmpty);
    final context = tester.element(find.byType(MainShell));
    unawaited(Navigator.of(context).pushNamed<void>('/admin'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminLogin), findsNothing);
    expect(find.textContaining('secure roles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
