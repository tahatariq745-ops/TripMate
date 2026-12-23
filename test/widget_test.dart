import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/main.dart';

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Splash, onboarding, demo navigation and dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    expect(find.text('TripMate'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding_demo')), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_next')));
    expect(find.text('The best trips\nare shared.'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_demo')));
    expect(find.textContaining(', Taha!'), findsOneWidget);
    expect(find.text('Hunza Adventure'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Dark mode'));
    await tester.pumpAndSettle();
    final homeContext = tester.element(find.textContaining(', Taha!'));
    expect(Theme.of(homeContext).brightness, Brightness.dark);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Explore somewhere new'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Demo admin can enter separate console from named login route', (
    tester,
  ) async {
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_signin')));
    final admin = find.text('Administrator access');
    await tapVisible(tester, admin);
    final fill = find.text('Fill demonstration credentials');
    await tapVisible(tester, fill);
    final open = find.text('Open admin dashboard');
    await tapVisible(tester, open);
    expect(find.text('Admin · Overview'), findsOneWidget);
    expect(find.text('Welcome, administrator'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Phone layout and wide browser preview keep navigation compact', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_demo')));
    expect(tester.getSize(find.byType(NavigationBar)).width, 340);
    expect(tester.takeException(), isNull);
    // Test fresh desktop startup rather than reparenting a live navigator.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1200, 850);
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_demo')));
    expect(tester.getSize(find.byType(NavigationBar)).width, 420);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sign-in offers email only, with no Google demo bypass', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const ValueKey('onboarding_signin')));
    expect(find.byKey(const ValueKey('auth_google')), findsNothing);
    expect(find.byKey(const ValueKey('auth_email')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth_password')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth_submit')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Registration includes email form without Google', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const TripMateApp.demo(enableNetworkImages: false));
    await tester.pumpAndSettle();
    for (var step = 0; step < 2; step++) {
      final next = find.byKey(const ValueKey('onboarding_next'));
      await tapVisible(tester, next);
    }
    final start = find.byKey(const ValueKey('onboarding_next'));
    await tapVisible(tester, start);
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.byKey(const ValueKey('auth_email')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth_password')), findsOneWidget);
    expect(find.byKey(const ValueKey('auth_google')), findsNothing);
    expect(find.byKey(const ValueKey('auth_name')), findsOneWidget);
    final name = find.byKey(const ValueKey('auth_name'));
    final email = find.byKey(const ValueKey('auth_email'));
    final password = find.byKey(const ValueKey('auth_password'));
    await tester.ensureVisible(name);
    await tester.enterText(name, 'Test Traveller');
    await tester.ensureVisible(email);
    await tester.enterText(email, 'traveller@example.com');
    await tester.ensureVisible(password);
    await tester.enterText(password, 'demo123');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Create demo account'));
    expect(find.textContaining(', Test!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
