import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/auth/auth_controller.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/screens/dashboard.dart';

const _account = TripMateUser(
  id: 'profile-account',
  email: 'traveller@example.com',
  name: 'Ayesha',
);

class ProfileRepository implements AuthRepository {
  AuthSnapshot snapshot = const AuthSnapshot(user: _account);
  final events = StreamController<AuthSnapshot>.broadcast(sync: true);
  Completer<void>? saveWait;
  AuthFailure? saveFailure;
  int saveCalls = 0;
  String? submittedName;
  String? submittedAvatar;

  @override
  AuthSnapshot get current => snapshot;

  @override
  Stream<AuthSnapshot> get changes => events.stream;

  @override
  Future<void> updateProfile({
    required String name,
    required String avatar,
  }) async {
    saveCalls++;
    submittedName = name;
    submittedAvatar = avatar;
    if (saveWait != null) await saveWait!.future;
    if (saveFailure != null) throw saveFailure!;
    final oldUser = snapshot.user!;
    snapshot = AuthSnapshot(
      user: TripMateUser(
        id: oldUser.id,
        email: oldUser.email,
        name: name,
        avatar: avatar,
      ),
    );
    events.add(snapshot);
  }

  @override
  Future<void> refreshSession() async {}

  @override
  Future<void> signOut() async {
    snapshot = const AuthSnapshot();
    events.add(snapshot);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    throw UnimplementedError('This fixture only tests an existing account.');
  }

  @override
  Future<RegistrationOutcome> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    throw UnimplementedError('This fixture only tests an existing account.');
  }

  @override
  Future<void> resendConfirmation({required String email}) async {
    throw UnimplementedError('This fixture only tests an existing account.');
  }

  @override
  Future<void> requestPasswordReset({required String email}) async {
    throw UnimplementedError('This fixture only tests an existing account.');
  }

  @override
  Future<void> updatePassword({required String password}) async {
    throw UnimplementedError('This fixture only tests an existing account.');
  }
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<({DemoStore store, Trip draft})> _openProfile(
  WidgetTester tester,
  ProfileRepository repository, {
  Size size = const Size(390, 844),
  bool dark = false,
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
  await tester.pumpWidget(TripMateApp(auth: controller));
  await tester.pumpAndSettle();
  final store = tester.widget<MainShell>(find.byType(MainShell)).store;
  final now = DateTime.now();
  final draft = Trip(
    id: 'profile-test-draft',
    title: 'My existing journey',
    destination: destinations.first,
    start: now,
    end: now.add(const Duration(days: 1)),
    budget: 120000,
    group: false,
  );
  store.saveTrip(draft);
  store.favorites.add(destinations.first.name);
  store.setDarkMode(dark);
  await tester.pumpAndSettle();
  await _tapVisible(
    tester,
    find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Account'),
    ),
  );
  await _tapVisible(tester, find.byKey(const ValueKey('profile_edit')));
  return (store: store, draft: draft);
}

TextField _field(WidgetTester tester, String key) => tester.widget<TextField>(
  find.descendant(
    of: find.byKey(ValueKey(key)),
    matching: find.byType(TextField),
  ),
);

void main() {
  testWidgets(
    'Account profile email is read-only and metadata saves without losing trips',
    (tester) async {
      final wait = Completer<void>();
      final repository = ProfileRepository()..saveWait = wait;
      final result = await _openProfile(tester, repository);
      final store = result.store;
      expect(_field(tester, 'profile_email').readOnly, isTrue);
      expect(_field(tester, 'profile_email').controller!.text, _account.email);
      await _tapVisible(tester, find.byKey(const ValueKey('avatar-compass')));
      final nameField = find.byKey(const ValueKey('profile_name'));
      await tester.ensureVisible(nameField);
      await tester.enterText(nameField, '  Ayesha Khan  ');
      FocusManager.instance.primaryFocus?.unfocus();
      final save = find.byKey(const ValueKey('profile_save'));
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      // The save is still in flight; do not settle the progress indicator.
      await tester.pump();
      expect(repository.saveCalls, 1);
      expect(repository.submittedName, 'Ayesha Khan');
      expect(repository.submittedAvatar, 'compass');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      expect(_field(tester, 'profile_name').enabled, isFalse);
      expect(store.name, _account.name);
      expect(store.avatar, 'initials');
      expect(store.trips.single, same(result.draft));
      wait.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileScreen), findsNothing);
      expect(find.text('My profile'), findsOneWidget);
      expect(store.name, 'Ayesha Khan');
      expect(store.avatar, 'compass');
      expect(store.email, _account.email);
      expect(store.accountId, _account.id);
      expect(store.trips.single, same(result.draft));
      expect(store.favorites, contains(destinations.first.name));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Failed profile save remains editable and preserves the account at 320px',
    (tester) async {
      final repository = ProfileRepository()
        ..saveFailure = const AuthFailure(
          'Connect to the internet and try again.',
        );
      final result = await _openProfile(
        tester,
        repository,
        size: const Size(320, 568),
        dark: true,
      );
      await _tapVisible(tester, find.byKey(const ValueKey('avatar-forest')));
      final nameField = find.byKey(const ValueKey('profile_name'));
      await tester.ensureVisible(nameField);
      await tester.enterText(nameField, 'Changed locally');
      await _tapVisible(tester, find.byKey(const ValueKey('profile_save')));
      expect(repository.saveCalls, 1);
      expect(find.byType(EditProfileScreen), findsOneWidget);
      final error = find.byKey(const ValueKey('profile_error'));
      await tester.ensureVisible(error);
      await tester.pumpAndSettle();
      expect(
        find.text('Connect to the internet and try again.'),
        findsOneWidget,
      );
      expect(_field(tester, 'profile_name').enabled, isTrue);
      expect(
        _field(tester, 'profile_name').controller!.text,
        'Changed locally',
      );
      expect(_field(tester, 'profile_email').readOnly, isTrue);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('profile_save')))
            .onPressed,
        isNotNull,
      );
      expect(result.store.name, _account.name);
      expect(result.store.email, _account.email);
      expect(result.store.avatar, 'initials');
      expect(result.store.accountId, _account.id);
      expect(result.store.trips.single, same(result.draft));
      expect(result.store.favorites, contains(destinations.first.name));
      expect(tester.takeException(), isNull);
    },
  );
}
