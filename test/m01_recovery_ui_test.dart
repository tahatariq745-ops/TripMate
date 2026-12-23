import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/auth/auth_controller.dart';
import 'package:tripmate/screens/auth_recovery.dart';
import 'package:tripmate/theme/app_theme.dart';

class RecoveryFormRepository implements AuthRepository {
  RecoveryFormRepository({bool recovery = false})
    : snapshot = recovery
          ? const AuthSnapshot(
              user: TripMateUser(
                id: 'recovery-account',
                email: 'traveller@example.com',
                name: 'Traveller',
              ),
              recovery: true,
            )
          : const AuthSnapshot();

  final events = StreamController<AuthSnapshot>.broadcast();
  AuthSnapshot snapshot;
  int requestCalls = 0;
  int updateCalls = 0;
  int signOutCalls = 0;
  String? submittedEmail;
  String? submittedPassword;
  AuthFailure? requestFailure;
  AuthFailure? updateFailure;
  Completer<void>? requestWait;
  Completer<void>? updateWait;

  @override
  AuthSnapshot get current => snapshot;

  @override
  Stream<AuthSnapshot> get changes => events.stream;

  @override
  Future<void> requestPasswordReset({required String email}) async {
    requestCalls++;
    submittedEmail = email;
    if (requestWait != null) await requestWait!.future;
    if (requestFailure != null) throw requestFailure!;
  }

  @override
  Future<void> updatePassword({required String password}) async {
    updateCalls++;
    submittedPassword = password;
    if (updateWait != null) await updateWait!.future;
    if (updateFailure != null) throw updateFailure!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    snapshot = const AuthSnapshot();
    events.add(snapshot);
  }

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async => RegistrationOutcome.confirmationRequired;

  @override
  Future<void> resendConfirmation({required String email}) async {}

  @override
  Future<void> updateProfile({
    required String name,
    required String avatar,
  }) async {}
}

Future<AuthController> showRecoveryForm(
  WidgetTester tester,
  RecoveryFormRepository repository, {
  bool recovery = false,
  String initialEmail = '',
  bool dark = false,
  Size size = const Size(390, 844),
  double textScale = 1,
  double keyboardInset = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final controller = AuthController(repository);
  addTearDown(() async {
    controller.dispose();
    await repository.events.close();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: tripTheme(dark: dark),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          viewInsets: EdgeInsets.only(bottom: keyboardInset),
        ),
        child: child!,
      ),
      home: recovery
          ? PasswordRecoveryScreen(auth: controller)
          : PasswordResetRequestScreen(
              auth: controller,
              initialEmail: initialEmail,
            ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> recoveryEnter(
  WidgetTester tester,
  String key,
  String value,
) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> recoveryTap(WidgetTester tester, String key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Reset request validates and gives neutral confirmation with cooldown',
    (tester) async {
      final repository = RecoveryFormRepository();
      await showRecoveryForm(tester, repository, initialEmail: ' invalid ');
      await recoveryTap(tester, 'recovery_request_submit');
      expect(repository.requestCalls, 0);
      expect(find.text('Enter a valid email address'), findsOneWidget);

      await recoveryEnter(
        tester,
        'recovery_email',
        '  traveller@example.com  ',
      );
      await recoveryTap(tester, 'recovery_request_submit');
      expect(repository.requestCalls, 1);
      expect(repository.submittedEmail, 'traveller@example.com');
      expect(
        find.textContaining('If an account uses this email'),
        findsOneWidget,
      );
      final submit = find.byKey(const ValueKey('recovery_request_submit'));
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.tap(submit);
      await tester.pump();
      expect(repository.requestCalls, 1);
      await tester.pump(const Duration(seconds: 61));
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(repository.current.user, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'A pending reset request blocks duplicate sends and reports email limits',
    (tester) async {
      final repository = RecoveryFormRepository()
        ..requestWait = Completer<void>()
        ..requestFailure = const AuthFailure(
          'The project email limit has been reached. Please wait before requesting another email.',
          code: 'over_email_send_rate_limit',
        );
      await showRecoveryForm(
        tester,
        repository,
        initialEmail: 'traveller@example.com',
      );
      final submit = find.byKey(const ValueKey('recovery_request_submit'));
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
      expect(repository.requestCalls, 1);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('recovery_email')))
            .enabled,
        isFalse,
      );
      repository.requestWait!.complete();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('recovery_request_error')),
        findsOneWidget,
      );
      expect(find.textContaining('The project email limit'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('recovery_request_success')),
        findsNothing,
      );
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('New passwords must meet policy and match before submission', (
    tester,
  ) async {
    final repository = RecoveryFormRepository(recovery: true);
    await showRecoveryForm(tester, repository, recovery: true);
    expect(find.text('traveller@example.com'), findsOneWidget);
    await recoveryEnter(tester, 'recovery_password', 'short');
    await recoveryEnter(tester, 'recovery_password_repeat', 'short');
    await recoveryTap(tester, 'recovery_password_submit');
    expect(repository.updateCalls, 0);
    expect(
      find.text('Use 8+ characters, uppercase, lowercase and a number'),
      findsOneWidget,
    );

    await recoveryEnter(tester, 'recovery_password', 'NewTravel123!');
    await recoveryEnter(tester, 'recovery_password_repeat', 'Different123!');
    await recoveryTap(tester, 'recovery_password_submit');
    expect(repository.updateCalls, 0);
    expect(find.text('The passwords do not match'), findsOneWidget);
    expect(repository.signOutCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Password update preserves spaces and blocks duplicate submissions',
    (tester) async {
      final repository = RecoveryFormRepository(recovery: true)
        ..updateWait = Completer<void>();
      final controller = await showRecoveryForm(
        tester,
        repository,
        recovery: true,
      );
      const password = ' NewTravel123! ';
      await recoveryEnter(tester, 'recovery_password', password);
      await recoveryEnter(tester, 'recovery_password_repeat', password);
      FocusManager.instance.primaryFocus?.unfocus();
      final submit = find.byKey(const ValueKey('recovery_password_submit'));
      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
      expect(repository.updateCalls, 1);
      expect(repository.submittedPassword, password);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('recovery_password_cancel')),
            )
            .onPressed,
        isNull,
      );
      repository.updateWait!.complete();
      await tester.pumpAndSettle();
      expect(repository.signOutCalls, 1);
      expect(controller.isAuthenticated, isFalse);
      expect(repository.current.user, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A rejected password update stays recoverable without signing out',
    (tester) async {
      final repository = RecoveryFormRepository(recovery: true)
        ..updateFailure = const AuthFailure(
          'Choose a password different from your current password.',
          code: 'same_password',
        );
      final controller = await showRecoveryForm(
        tester,
        repository,
        recovery: true,
      );
      await recoveryEnter(tester, 'recovery_password', 'NewTravel123!');
      await recoveryEnter(tester, 'recovery_password_repeat', 'NewTravel123!');
      await recoveryTap(tester, 'recovery_password_submit');
      expect(repository.updateCalls, 1);
      expect(repository.signOutCalls, 0);
      expect(controller.isPasswordRecovery, isTrue);
      expect(
        find.byKey(const ValueKey('recovery_password_error')),
        findsOneWidget,
      );
      expect(
        find.text('Choose a password different from your current password.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Cancel ends recovery without changing the password', (
    tester,
  ) async {
    final repository = RecoveryFormRepository(recovery: true);
    final controller = await showRecoveryForm(
      tester,
      repository,
      recovery: true,
    );
    await recoveryTap(tester, 'recovery_password_cancel');
    expect(repository.signOutCalls, 1);
    expect(repository.updateCalls, 0);
    expect(controller.isAuthenticated, isFalse);
    expect(controller.isPasswordRecovery, isFalse);
    expect(tester.takeException(), isNull);
  });

  for (final recovery in [false, true]) {
    testWidgets(
      '${recovery ? 'New password' : 'Reset request'} scrolls at320px with large text, dark mode and keyboard',
      (tester) async {
        final repository = RecoveryFormRepository(recovery: recovery);
        await showRecoveryForm(
          tester,
          repository,
          recovery: recovery,
          dark: true,
          size: const Size(320, 568),
          textScale: 1.3,
          keyboardInset: 230,
        );
        await recoveryEnter(
          tester,
          recovery ? 'recovery_password_repeat' : 'recovery_email',
          recovery ? 'Other123!' : 'invalid',
        );
        await recoveryTap(
          tester,
          recovery ? 'recovery_password_submit' : 'recovery_request_submit',
        );
        final last = find.byKey(
          ValueKey(
            recovery ? 'recovery_password_cancel' : 'recovery_request_back',
          ),
        );
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(repository.requestCalls, 0);
        expect(repository.updateCalls, 0);
      },
    );
  }
}
