import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/screens/expenses.dart';
import 'package:tripmate/screens/explore.dart';
import 'package:tripmate/screens/planner.dart';
import 'package:tripmate/screens/trip_form.dart';
import 'package:tripmate/theme/app_theme.dart';

void main() {
  void phone(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  testWidgets('Trip form offers purpose and group traveller count', (
    tester,
  ) async {
    phone(tester);
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: TripForm(store: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('trip_step_next')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trip_step_next')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Group'));
    await tester.tap(find.text('Group'));
    await tester.pumpAndSettle();
    final more = find.byTooltip('Add traveller');
    await tester.ensureVisible(more);
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('3 people'), findsOneWidget);
    expect(find.text('Trip purpose'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Expense redesign shows computed balances and personal tab', (
    tester,
  ) async {
    phone(tester);
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: ExpenseScreen(store: store, trip: store.trips.first),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Group Expenses'), findsOneWidget);
    expect(find.text('Rs. 2,500'), findsOneWidget);
    await tester.ensureVisible(find.text('Personal').last);
    await tester.tap(find.text('Personal').last);
    await tester.pumpAndSettle();
    expect(find.text('Travel snacks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Itinerary combines weather and reminder records', (
    tester,
  ) async {
    phone(tester);
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(dark: true),
        home: ItineraryScreen(store: store, trip: store.trips.first),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Itinerary & Reminders'), findsOneWidget);
    expect(find.text('Sample forecast'), findsOneWidget);
    await tester.ensureVisible(find.text('Reminders'));
    expect(find.text('Refuel the car'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Coordinate map has a draggable sheet and zoom controls', (
    tester,
  ) async {
    phone(tester);
    final store = DemoStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: MapScreen(
          store: store,
          destination: store.trips.first.destination,
          trip: store.trips.first,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    expect(find.text('OFFLINE COORDINATE MAP'), findsOneWidget);
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
