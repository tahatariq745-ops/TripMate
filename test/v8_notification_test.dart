import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/screens/reminders.dart';
import 'package:tripmate/services/notification_service.dart';
import 'package:tripmate/theme/app_theme.dart';

const _place = Destination(
  'Hunza',
  'Gilgit-Baltistan',
  'Mountain',
  'hunza',
  36.3167,
  74.65,
  'Test place',
);
Trip _trip({List<TripReminder>? reminders, List<Activity>? activities}) => Trip(
  id: 'trip-a',
  title: 'Hunza journey',
  destination: _place,
  start: DateTime(2030, 6, 10),
  end: DateTime(2030, 6, 12),
  budget: 100000,
  group: false,
  reminders: reminders,
  activities: activities,
);

class FakeReminderPlatform implements ReminderPlatform {
  final calls = <({String method, Map<String, dynamic>? arguments})>[];
  final active = <Map<String, dynamic>>[];
  bool failSync = false;
  Completer<void>? hold;
  Map<String, dynamic> result = {
    'supported': true,
    'notifications': false,
    'exactAlarms': false,
  };
  @override
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    calls.add((method: method, arguments: args));
    if (method == 'sync') {
      if (hold != null) await hold!.future;
      if (failSync) throw StateError('Bridge unavailable');
      active
        ..clear()
        ..addAll((args!['items'] as List).cast<Map<String, dynamic>>());
    }
    if (method == 'clear') active.clear();
    if (method == 'requestNotificationPermission') {
      result = {...result, 'notifications': true};
    }
    return {
      ...result,
      'scheduled': active.where((e) => e['kind'] == 'time').length,
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Reminder time preserves a Pakistan UTC offset and activity lead time',
    () {
      final at = DateTime.parse('2030-06-10T09:30:00+05:00');
      final trip = _trip(
        activities: [
          Activity(id: 'walk', title: 'Walk', date: at, place: 'Trail'),
        ],
        reminders: [
          TripReminder(
            id: 'time',
            title: 'Leave hotel',
            kind: ReminderKind.dateTime,
            when: at,
          ),
          TripReminder(
            id: 'activity',
            title: 'Start walk',
            kind: ReminderKind.activity,
            activityId: 'walk',
            minutesBefore: 30,
          ),
        ],
      );
      final plan = buildReminderPlan('user-a', [
        trip,
      ], DateTime.utc(2030, 6, 10, 3));
      expect(
        plan.singleWhere((e) => e.key.endsWith('|time')).at,
        DateTime.utc(2030, 6, 10, 4, 30).millisecondsSinceEpoch,
      );
      expect(
        plan.singleWhere((e) => e.key.endsWith('|activity')).at,
        DateTime.utc(2030, 6, 10, 4).millisecondsSinceEpoch,
      );
    },
  );

  test(
    'Past, completed and orphaned activity reminders never become alarms',
    () {
      final now = DateTime.utc(2030, 6, 10, 3);
      final trip = _trip(
        activities: [
          Activity(
            id: 'done',
            title: 'Finished',
            date: now.add(const Duration(hours: 3)),
            place: 'Trail',
            done: true,
          ),
        ],
        reminders: [
          TripReminder(
            id: 'past',
            title: 'Past',
            kind: ReminderKind.dateTime,
            when: now,
          ),
          TripReminder(
            id: 'done',
            title: 'Done',
            kind: ReminderKind.dateTime,
            when: now.add(const Duration(hours: 1)),
            done: true,
          ),
          TripReminder(
            id: 'orphan',
            title: 'Missing',
            kind: ReminderKind.activity,
            activityId: 'missing',
          ),
          TripReminder(
            id: 'completed-activity',
            title: 'Completed activity',
            kind: ReminderKind.activity,
            activityId: 'done',
          ),
        ],
      );
      expect(buildReminderPlan('user-a', [trip], now), isEmpty);
    },
  );

  test(
    'Arrival plan is account scoped, validated and bounded by trip dates',
    () {
      final trip = _trip(
        reminders: [
          TripReminder(
            id: 'arrival',
            title: 'Buy snacks',
            kind: ReminderKind.location,
            location: _place,
            radius: 200,
          ),
          TripReminder(
            id: 'bad-radius',
            title: 'Invalid radius',
            kind: ReminderKind.location,
            location: _place,
            radius: 0,
          ),
          TripReminder(
            id: 'missing',
            title: 'Missing pin',
            kind: ReminderKind.location,
          ),
          TripReminder(
            id: 'bad-point',
            title: 'Invalid coordinates',
            kind: ReminderKind.location,
            location: const Destination('Bad', '', '', '', 91, 0, ''),
          ),
        ],
      );
      final plan = buildReminderPlan('user-a', [
        trip,
        trip,
      ], DateTime(2030, 6, 9));
      expect(plan, hasLength(1));
      expect(plan.single.key, 'user-a|trip-a|arrival');
      expect(
        plan.single.startsAt,
        DateTime(2030, 6, 10).millisecondsSinceEpoch,
      );
      expect(
        plan.single.expiresAt,
        DateTime(2030, 6, 13).millisecondsSinceEpoch,
      );
      expect(
        buildReminderPlan('user-a', [trip], DateTime(2030, 6, 13)),
        isEmpty,
      );
      expect(buildReminderPlan('', [trip], DateTime(2030, 6, 9)), isEmpty);
    },
  );

  test(
    'Sync is serialized, skips identical plans, and never requests permission',
    () async {
      final bridge = FakeReminderPlatform()..hold = Completer<void>();
      final service = NotificationService(
        platform: bridge,
        supported: true,
        clock: () => DateTime(2030, 6, 9),
      );
      addTearDown(service.dispose);
      final trip = _trip(
        reminders: [
          TripReminder(
            id: 'time',
            title: 'Leave',
            kind: ReminderKind.dateTime,
            when: DateTime(2030, 6, 10, 9),
          ),
        ],
      );
      final first = service.sync('user-a', [trip]);
      final second = service.sync('user-a', [trip]);
      await Future<void>.delayed(Duration.zero);
      expect(bridge.calls.map((e) => e.method), ['sync']);
      bridge.hold!.complete();
      await Future.wait([first, second]);
      expect(bridge.active, hasLength(1));
      expect(bridge.calls.any((e) => e.method.startsWith('request')), isFalse);
    },
  );

  test(
    'Editing, completing, deleting and sign-out replace the native plan',
    () async {
      final bridge = FakeReminderPlatform();
      final service = NotificationService(
        platform: bridge,
        supported: true,
        clock: () => DateTime(2030, 6, 9),
      );
      addTearDown(service.dispose);
      final trip = _trip(
        activities: [
          Activity(
            id: 'walk',
            title: 'Walk',
            date: DateTime(2030, 6, 10, 10),
            place: 'Trail',
          ),
        ],
        reminders: [
          TripReminder(
            id: 'before',
            title: 'Walk reminder',
            kind: ReminderKind.activity,
            activityId: 'walk',
            minutesBefore: 15,
          ),
        ],
      );
      await service.sync('user-a', [trip]);
      final firstTime = bridge.active.single['at'];
      trip.activities[0] = Activity(
        id: 'walk',
        title: 'Walk',
        date: DateTime(2030, 6, 10, 11),
        place: 'Trail',
      );
      await service.sync('user-a', [trip]);
      expect(
        bridge.active.single['at'],
        (firstTime as int) + const Duration(hours: 1).inMilliseconds,
      );
      trip.reminders.single.done = true;
      await service.sync('user-a', [trip]);
      expect(bridge.active, isEmpty);
      trip.reminders.single.done = false;
      await service.sync('user-a', [trip]);
      trip.reminders.clear();
      await service.sync('user-a', [trip]);
      expect(bridge.active, isEmpty);
      await service.clear();
      expect(bridge.calls.last.method, 'clear');
    },
  );

  test('Bridge failures are visible and retry the same plan', () async {
    final bridge = FakeReminderPlatform()..failSync = true;
    final service = NotificationService(
      platform: bridge,
      supported: true,
      clock: () => DateTime(2030, 6, 9),
    );
    addTearDown(service.dispose);
    final trip = _trip(
      reminders: [
        TripReminder(
          id: 'time',
          title: 'Leave',
          kind: ReminderKind.dateTime,
          when: DateTime(2030, 6, 10, 9),
        ),
      ],
    );
    await service.sync('user-a', [trip]);
    expect(service.error, isNotNull);
    bridge.failSync = false;
    await service.sync('user-a', [trip]);
    expect(service.error, isNull);
    expect(bridge.active, hasLength(1));
  });

  test(
    'Browser stores reminder data without claiming native delivery',
    () async {
      final bridge = FakeReminderPlatform();
      final service = NotificationService(platform: bridge, supported: false);
      addTearDown(service.dispose);
      await service.sync('user-a', [_trip()]);
      await service.requestNotificationPermission();
      await service.clear();
      expect((await service.status()).supported, isFalse);
      expect(bridge.calls, isEmpty);
    },
  );

  testWidgets(
    'Reminder permissions need a tap and dark layout scrolls at 320px with large text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final bridge = FakeReminderPlatform();
      final service = NotificationService(platform: bridge, supported: true);
      final store = DemoStore(seedDemo: false)..notifications = service;
      store.useAccount(
        id: 'user-a',
        name: 'Traveller',
        email: 'traveller@example.com',
        avatar: 'initials',
      );
      final trip = _trip();
      store.trips.add(trip);
      addTearDown(service.dispose);
      addTearDown(store.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: tripTheme(dark: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: RemindersScreen(store: store, trip: trip),
        ),
      );
      await tester.pumpAndSettle();
      expect(bridge.calls.any((e) => e.method.startsWith('request')), isFalse);
      final allow = find.text('Allow phone notifications');
      await tester.ensureVisible(allow);
      await tester.tap(allow);
      await tester.pumpAndSettle();
      expect(
        bridge.calls.any((e) => e.method == 'requestNotificationPermission'),
        isTrue,
      );
      await tester.ensureVisible(find.text('Create reminder'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Create reminder'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Location'));
      await tester.tap(find.text('Location'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save reminder'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
