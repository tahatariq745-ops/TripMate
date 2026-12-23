import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/travel_cache.dart';
import 'package:tripmate/data/travel_codec.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/screens/cloud_features.dart';
import 'package:tripmate/screens/dashboard.dart';
import 'package:tripmate/screens/expenses.dart';
import 'package:tripmate/screens/trip_form.dart';
import 'package:tripmate/theme/app_theme.dart';

import 'v8_sync_test.dart' as f;

class UiCloud extends f.FakeCloud {
  String? invitedEmail;
  @override
  Future<Map<String, dynamic>> invite({
    required String tripId,
    required String email,
  }) async {
    invitedEmail = email;
    return {'id': 'invite'};
  }
}

void main() {
  testWidgets(
    'a cloud-restored destination can be edited without dropdown mismatch',
    (tester) async {
      final store = f.account();
      final trip = const TravelCodec(f.alice)
          .readTrip(const TravelCodec(f.alice).envelope(f.makeTrip()));
      store.saveTrip(trip);
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(),
          home: TripForm(store: store, trip: trip),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hunza'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      store.dispose();
    },
  );
  testWidgets(
    'real members screen sends an in-app invite to the entered account email',
    (tester) async {
      final store = f.account(), repo = UiCloud();
      final sync = f.controller(store, repo, MemoryTravelCache());
      await sync.bindAccount(f.alice);
      final trip = f.makeTrip();
      store.saveTrip(trip);
      await sync.syncNow();
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(),
          home: CloudMembersScreen(store: store, trip: trip),
        ),
      );
      await tester.enterText(find.byType(TextField), 'FRIEND@EXAMPLE.COM');
      await tester.ensureVisible(find.text('Invite to trip'));
      await tester.tap(find.text('Invite to trip'));
      await tester.pumpAndSettle();
      expect(repo.invitedEmail, 'friend@example.com');
      expect(
        find.textContaining('No invitation email is sent.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      sync.dispose();
      store.dispose();
    },
  );
  testWidgets('confirmed-transfer expenses are read-only in the expense form', (
    tester,
  ) async {
    final store = f.account(), trip = f.makeTrip();
    final expense = Expense(
      id: 'taxi',
      title: 'Taxi',
      category: 'Transport',
      amount: 10000,
      payer: 'me',
      participants: ['me', f.bob],
      date: DateTime(2026),
      personal: false,
    );
    trip.expenses.add(expense);
    trip.payments.add(
      RecordedSettlement(
        id: 'transfer',
        from: f.bob,
        to: 'me',
        amount: 5000,
        status: 'confirmed',
        createdAt: DateTime(2026),
        expenseIds: ['taxi'],
      ),
    );
    store.saveTrip(trip);
    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseForm(store: store, trip: trip, expense: expense),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save expense'), findsNothing);
    expect(find.byTooltip('Delete expense'), findsNothing);
    expect(find.textContaining('locked'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });
  testWidgets('large expense amounts remain scrollable at 320px and larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 568); tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
    final store = f.account(), trip = f.makeTrip();
    trip.group = false;
    trip.expenses.add(Expense(id: 'large', title: 'An unusually large travel payment', category: 'Transport', amount: 99999999999, payer: 'me', participants: ['me'], date: DateTime(2026), personal: true));
    store.saveTrip(trip);
    await tester.pumpWidget(MaterialApp(theme: tripTheme(dark: true), builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)), child: child!), home: ExpenseScreen(store: store, trip: trip)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('An unusually large travel payment')); await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox()); store.dispose();
  });
  for (final size in [const Size(320, 568), const Size(390, 844)]) {
    testWidgets(
      'connected profile, invitations and sync scroll in dark mode at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final store = f.account(), repo = UiCloud();
        final actual = f.controller(store, repo, MemoryTravelCache());
        await actual.bindAccount(f.alice);
        store.darkMode = true;
        Widget wrap(Widget child) => MaterialApp(
          theme: tripTheme(dark: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: child,
        );
        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: AccountScreen(
                store: store,
                onSignOut: () async {},
                onTrips: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Trip invitations'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(wrap(InvitationsScreen(store: store)));
        await tester.pumpAndSettle();
        expect(find.text('No invitations yet'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(wrap(SyncStatusScreen(store: store)));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sync now'));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        actual.dispose();
        store.dispose();
      },
    );
  }
}
