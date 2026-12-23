import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/data/local_photos.dart';
import 'package:tripmate/screens/trip_workspace.dart';
import 'package:tripmate/screens/explore.dart';
import 'package:tripmate/theme/app_theme.dart';
import 'package:tripmate/utils/expense_math.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'All 18 destinations and two onboarding assets have bundled photographs',
    () async {
      expect(installedPhotoAssets.length, 20);
      expect(
        destinations
            .where((d) => !installedPhotoAssets.contains(d.asset))
            .map((d) => d.asset)
            .toList(),
        isEmpty,
      );
      for (final asset in installedPhotoAssets) {
        final data = await rootBundle.load('assets/images/$asset.jpg');
        expect(data.lengthInBytes, greaterThan(1000));
        expect(data.getUint8(0), 0xff);
        expect(data.getUint8(1), 0xd8);
      }
    },
  );
  testWidgets(
    'Compact trip workspace opens expense module without changing balances',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final store = DemoStore();
      addTearDown(store.dispose);
      final trip = store.trips.first;
      final before = balances(trip).map((b) => b.net).toList();
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(dark: true),
          home: TripWorkspace(store: store, trip: trip),
        ),
      );
      await tester.pumpAndSettle();
      final target = find.byKey(const ValueKey('workspace-Expenses'));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.text('Group Expenses'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(balances(trip).map((b) => b.net).toList(), before);
    },
  );
  testWidgets('Offline map keeps save action visible on a short phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = DemoStore();
    addTearDown(store.dispose);
    final trip = store.trips.first;
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: MapScreen(
          store: store,
          destination: trip.destination,
          trip: trip,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('map_save'));
    expect(save.hitTestable(), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('save_place_trip')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
