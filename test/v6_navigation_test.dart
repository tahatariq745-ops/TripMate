import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/main.dart';
import 'package:tripmate/screens/dashboard.dart';
import 'package:tripmate/screens/explore.dart';
import 'package:tripmate/screens/trip_form.dart';
import 'package:tripmate/theme/app_theme.dart';
import 'package:tripmate/utils/nearby.dart';
import 'package:tripmate/utils/expense_math.dart';
import 'package:tripmate/widgets/common.dart';

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void phone(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void main() {
  test('18 distinct destination entries and local geographic relations', () {
    expect(destinations.length, 18);
    expect(destinations.map((d) => d.asset).toSet().length, 18);
    final hunza = destinations.first;
    final nearby = nearbyPlaces(hunza, destinations);
    final names = nearby.map((p) => p.destination.name).toSet();
    expect(
      names,
      containsAll([
        'Attabad Lake',
        'Baltit Fort',
        "Eagle's Nest",
        'Passu Cones',
      ]),
    );
    expect(names, isNot(contains('Lahore')));
    expect(distanceKm(hunza, hunza), 0);
    for (var i = 1; i < nearby.length; i++) {
      expect(nearby[i - 1].km, lessThanOrEqualTo(nearby[i].km));
    }
    final attabad = destinations.firstWhere((d) => d.asset == 'attabad');
    expect(
      distanceKm(hunza, attabad),
      closeTo(distanceKm(attabad, hunza), .0001),
    );
    expect(distanceKm(hunza, attabad), inInclusiveRange(15.0, 25.0));
    expect(
      nearbyPlaces(
        hunza,
        destinations,
        hidden: {'Attabad Lake'},
      ).any((p) => p.destination == attabad),
      false,
    );
    final positions = plotPositions(hunza, [attabad]);
    expect(positions[hunza.asset]!.x, .5);
    expect(positions[hunza.asset]!.y, .5);
    expect(positions[attabad.asset]!.x, greaterThan(.5));
    expect(positions[attabad.asset]!.y, lessThan(.5));
  });
  test('saving a place validates trip, day, duplicate and preserves expense balances', () {
    final store = DemoStore();
    addTearDown(store.dispose);
    final trip = store.trips.first;
    final place = destinations.firstWhere((d) => d.asset == 'eagles_nest');
    final before = balances(trip).map((b) => b.net).toList();
    final day = DateTime(trip.start.year, trip.start.month, trip.start.day, 10);
    expect(store.addAttraction(trip, place, day), true);
    expect(trip.activities.last.place, place.name);
    expect(trip.activities.last.date, day);
    expect(
      store.addAttraction(trip, place, day.add(const Duration(hours: 1))),
      false,
    );
    expect(
      store.addAttraction(
        trip,
        place,
        trip.start.subtract(const Duration(days: 1)),
      ),
      false,
    );
    expect(
      store.addAttraction(trip, place, trip.end.add(const Duration(days: 1))),
      false,
    );
    expect(balances(trip).map((b) => b.net).toList(), before);
  });
  testWidgets(
    'Wizard creates a real solo trip and retains entered information',
    (tester) async {
      phone(tester, const Size(360, 640));
      final store = DemoStore();
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => openPage(context, TripForm(store: store)),
                  child: const Text('Start wizard'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Start wizard'));
      final next = find.byKey(const ValueKey('trip_step_next'));
      await tapVisible(tester, next);
      expect(find.text('Who is going?'), findsOneWidget);
      await tapVisible(tester, next);
      final title = find.byKey(const ValueKey('trip_title'));
      final budget = find.byKey(const ValueKey('trip_budget'));
      await tester.enterText(title, 'My new getaway');
      await tester.enterText(budget, '15000.50');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tapVisible(tester, next);
      expect(find.text('Ready to go?'), findsOneWidget);
      await tapVisible(tester, next);
      final saved = store.trips.last;
      expect(saved.title, 'My new getaway');
      expect(saved.group, false);
      expect(saved.budget, 1500050);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Details saves a nearby attraction to an existing trip', (
    tester,
  ) async {
    phone(tester, const Size(390, 844));
    final store = DemoStore();
    addTearDown(store.dispose);
    final place = destinations.firstWhere((d) => d.asset == 'eagles_nest');
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: DestinationDetails(store: store, destination: place),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Save to Trip'));
    expect(find.byKey(const ValueKey('save_place_trip')), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('save_place_confirm')));
    expect(
      store.trips.first.activities.any((a) => a.place == place.name),
      true,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('Premium profile works in dark mode at larger text', (
    tester,
  ) async {
    phone(tester, const Size(320, 568));
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(dark: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.2)),
          child: child!,
        ),
        home: Scaffold(
          body: AccountScreen(store: store, onSignOut: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('My trips'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('profile_edit')));
    expect(find.text('Personal details'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tapVisible(tester, find.byKey(const ValueKey('avatar-compass')));
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('avatar-compass')))
          .selected,
      true,
    );
    await tapVisible(tester, find.byKey(const ValueKey('profile_save')));
    expect(store.avatar, 'compass');
    expect(find.text('My profile'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('setting-Travel history')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets('Main tabs and scrolling at ${size.width} x ${size.height}', (
      tester,
    ) async {
      phone(tester, size);
      await tester.pumpWidget(
        const TripMateApp.demo(enableNetworkImages: false),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const ValueKey('onboarding_demo')));
      expect(find.textContaining(', Taha!'), findsOneWidget);
      for (final label in ['Explore', 'Itinerary', 'Account', 'Home']) {
        await tapVisible(
          tester,
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      await tapVisible(tester, find.byTooltip('Dark mode'));
      expect(
        Theme.of(tester.element(find.textContaining(', Taha!'))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
