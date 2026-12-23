import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/auth/auth_controller.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/screens/welcome.dart';
import 'package:tripmate/theme/app_theme.dart';

class FormAuthRepository implements AuthRepository {
  final events = StreamController<AuthSnapshot>.broadcast();
  AuthSnapshot snapshot = const AuthSnapshot();
  int signInCalls = 0;
  int signUpCalls = 0;
  int resendCalls = 0;
  String? submittedEmail;
  String? submittedName;
  String? submittedPassword;
  AuthFailure? signInFailure;
  AuthFailure? signUpFailure;
  AuthFailure? resendFailure;
  Completer<void>? signInWait;
  Completer<void>? signUpWait;

  @override
  AuthSnapshot get current => snapshot;

  @override
  Stream<AuthSnapshot> get changes => events.stream;

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls++;
    submittedEmail = email;
    submittedPassword = password;
    if (signInWait != null) await signInWait!.future;
    if (signInFailure != null) throw signInFailure!;
    snapshot = AuthSnapshot(
      user: TripMateUser(
        id: 'verified-account',
        email: email,
        name: 'Traveller',
      ),
    );
    events.add(snapshot);
  }

  @override
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    signUpCalls++;
    submittedName = name;
    submittedEmail = email;
    submittedPassword = password;
    if (signUpWait != null) await signUpWait!.future;
    if (signUpFailure != null) throw signUpFailure!;
    return RegistrationOutcome.confirmationRequired;
  }

  @override
  Future<void> resendConfirmation({required String email}) async {
    resendCalls++;
    submittedEmail = email;
    if (resendFailure != null) throw resendFailure!;
  }

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> signOut() async {
    snapshot = const AuthSnapshot();
    events.add(snapshot);
  }

  @override
  Future<void> updateProfile({
    required String name,
    required String avatar,
  }) async {}

  @override
  Future<void> requestPasswordReset({required String email}) async {}

  @override
  Future<void> updatePassword({required String password}) async {}
}

Future<void> showAuth(
  WidgetTester tester,
  FormAuthRepository repository, {
  bool signup = false,
  bool dark = false,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final store = DemoStore();
  final controller = AuthController(repository);
  addTearDown(() async {
    controller.dispose();
    store.dispose();
    await repository.events.close();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: tripTheme(dark: dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: AuthForm(store: store, signup: signup, auth: controller),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String key, String value) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> tap(WidgetTester tester, String key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Live signup validates before sending and waits for confirmation',
    (tester) async {
      final repository = FormAuthRepository();
      await showAuth(tester, repository, signup: true);
      await enter(tester, 'auth_name', '  Test Traveller  ');
      await enter(tester, 'auth_email', '  traveller@example.com  ');
      await enter(tester, 'auth_password', 'onlylowercase');
      await tap(tester, 'auth_submit');
      expect(repository.signUpCalls, 0);
      expect(
        find.text('Use 8+ characters, uppercase, lowercase and a number'),
        findsOneWidget,
      );
      await enter(tester, 'auth_password', 'Travel123!');
      await tap(tester, 'auth_submit');
      expect(repository.signUpCalls, 1);
      expect(repository.submittedName, 'Test Traveller');
      expect(repository.submittedEmail, 'traveller@example.com');
      expect(find.byKey(const ValueKey('auth_confirmation')), findsOneWidget);
      expect(repository.current.user, isNull);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.textContaining('If this address is eligible'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const ValueKey('auth_resend')))
            .onPressed,
        isNull,
      );
      await tap(tester, 'auth_back_signin');
      expect(find.byKey(const ValueKey('auth_confirmation')), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth_email')))
            .controller!
            .text,
        '  traveller@example.com  ',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth_password')))
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Live login accepts existing passwords and shows an actionable error',
    (tester) async {
      final repository = FormAuthRepository()
        ..signInFailure = const AuthFailure(
          'The email or password is incorrect.',
          code: 'invalid_credentials',
        );
      await showAuth(tester, repository);
      await enter(tester, 'auth_email', 'traveller@example.com');
      // Existing accounts may predate the current sign-up password policy.
      await enter(tester, 'auth_password', 'old');
      await tap(tester, 'auth_submit');
      expect(repository.signInCalls, 1);
      expect(repository.submittedPassword, 'old');
      expect(find.text('The email or password is incorrect.'), findsOneWidget);
      expect(find.byKey(const ValueKey('auth_error')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('auth_submit')))
            .onPressed,
        isNotNull,
      );
      expect(repository.current.user, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A pending request disables fields and cannot be submitted twice',
    (tester) async {
      final repository = FormAuthRepository()..signInWait = Completer<void>();
      await showAuth(tester, repository);
      await enter(tester, 'auth_email', 'traveller@example.com');
      await enter(tester, 'auth_password', 'Travel123!');
      FocusManager.instance.primaryFocus?.unfocus();
      final submit = find.byKey(const ValueKey('auth_submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
      expect(repository.signInCalls, 1);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth_email')))
            .enabled,
        isFalse,
      );
      repository.signInWait!.complete();
      await tester.pumpAndSettle();
      expect(repository.current.user?.id, 'verified-account');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Unconfirmed sign-in offers resend and applies its cooldown', (
    tester,
  ) async {
    final repository = FormAuthRepository()
      ..signInFailure = const AuthFailure(
        'Confirm your email.',
        code: 'email_not_confirmed',
      );
    await showAuth(tester, repository);
    await enter(tester, 'auth_email', 'traveller@example.com');
    await enter(tester, 'auth_password', 'Travel123!');
    await tap(tester, 'auth_submit');
    expect(find.byKey(const ValueKey('auth_confirmation')), findsOneWidget);
    await tap(tester, 'auth_resend');
    expect(repository.resendCalls, 1);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('auth_resend')))
          .onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('auth_resend')))
          .onPressed,
      isNotNull,
    );
    repository.resendFailure = const AuthFailure(
      'Email delivery is temporarily limited. Try again later.',
    );
    await tap(tester, 'auth_resend');
    expect(repository.resendCalls, 2);
    expect(
      find.text('Email delivery is temporarily limited. Try again later.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('auth_confirmation')), findsOneWidget);
    expect(repository.current.user, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Google and demo administrator cannot bypass live authentication',
    (tester) async {
      final repository = FormAuthRepository();
      await showAuth(tester, repository);
      expect(find.byKey(const ValueKey('auth_google')), findsNothing);
      expect(find.text('Continue with Google'), findsNothing);
      expect(find.text('Administrator access'), findsNothing);
      expect(find.byKey(const ValueKey('google_continue')), findsNothing);
      expect(repository.signInCalls, 0);
      expect(repository.current.user, isNull);
    },
  );

  testWidgets(
    'Completing signup after leaving its form does not update disposed state',
    (tester) async {
      final repository = FormAuthRepository()..signUpWait = Completer<void>();
      await showAuth(tester, repository, signup: true);
      await enter(tester, 'auth_name', 'Test Traveller');
      await enter(tester, 'auth_email', 'traveller@example.com');
      await enter(tester, 'auth_password', 'Travel123!');
      FocusManager.instance.primaryFocus?.unfocus();
      final submit = find.byKey(const ValueKey('auth_submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      repository.signUpWait!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets(
      'Live signup and confirmation scroll in dark mode at $size with larger text',
      (tester) async {
        final repository = FormAuthRepository()
          ..signUpFailure = const AuthFailure(
            'We could not connect. Check your internet connection and try again.',
          );
        await showAuth(
          tester,
          repository,
          signup: true,
          dark: true,
          size: size,
          textScale: 1.3,
        );
        await enter(tester, 'auth_name', 'Test Traveller');
        await enter(tester, 'auth_email', 'traveller@example.com');
        await enter(tester, 'auth_password', 'Travel123!');
        await tap(tester, 'auth_submit');
        await tester.ensureVisible(find.byKey(const ValueKey('auth_error')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        repository.signUpFailure = null;
        await tap(tester, 'auth_submit');
        expect(find.byKey(const ValueKey('auth_confirmation')), findsOneWidget);
        await tester.ensureVisible(find.byKey(const ValueKey('auth_resend')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tap(tester, 'auth_back_signin');
        expect(find.byKey(const ValueKey('auth_password')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
