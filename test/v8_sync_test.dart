import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/cloud_repository.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/data/travel_cache.dart';
import 'package:tripmate/data/travel_codec.dart';
import 'package:tripmate/data/travel_sync.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/utils/expense_math.dart';

const alice = '00000000-0000-0000-0000-000000000001';
const bob = '00000000-0000-0000-0000-000000000002';
Map<String, dynamic> copy(Map<String, dynamic> value) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

class FakeCloud implements TravelCloudRepository {
  FakeCloud({this.userId = alice});
  String userId;
  final Map<String, Map<String, dynamic>> rows = {};
  Map<String, dynamic> preferences = {
    'document': {
      'favorites': <String>[],
      'hiddenDestinations': <String>[],
      'darkMode': false,
    },
    'revision': 0,
  };
  bool offline = false;
  CloudFailure? saveTripFailure;
  Completer<Map<String, dynamic>>? nextFetch;
  final writes = <Map<String, dynamic>>[];
  final events = StreamController<void>.broadcast();
  @override
  Stream<void> get changes => events.stream;
  void check() {
    if (offline) throw const CloudFailure('network', 'Offline');
  }

  @override
  Future<Map<String, dynamic>> fetchSnapshot() async {
    check();
    if (nextFetch != null) {
      final wait = nextFetch!;
      nextFetch = null;
      return wait.future;
    }
    return copy({
      'trips': rows.values.toList(),
      'preferences': preferences,
      'invitations': [],
    });
  }

  @override
  Future<Map<String, dynamic>> saveTrip({
    required String id,
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) async {
    check();
    if (saveTripFailure != null) throw saveTripFailure!;
    final old = rows[id];
    final rev = old?['revision'] as int? ?? 0;
    if (expectedRevision != rev) {
      throw const CloudFailure('conflict', 'Changed elsewhere');
    }
    writes.add(copy(document));
    rows[id] = {
      ...?old,
      'id': id,
      'owner_id': userId,
      'my_role': 'owner',
      'revision': rev + 1,
      'document': copy(document),
      'private_document':
          old?['private_document'] ?? {'expenses': [], 'reminders': []},
      'private_revision': old?['private_revision'] ?? 0,
      'members':
          old?['members'] ??
          [
            {'user_id': userId, 'name': 'Alice', 'role': 'owner'},
          ],
      'settlements': old?['settlements'] ?? [],
      'activity': [],
      'invitations': [],
    };
    return {'revision': rev + 1};
  }

  @override
  Future<Map<String, dynamic>> savePrivate({
    required String tripId,
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) async {
    check();
    final row = rows[tripId]!;
    final rev = row['private_revision'] as int;
    if (rev != expectedRevision) {
      throw const CloudFailure('conflict', 'Changed elsewhere');
    }
    row['private_revision'] = rev + 1;
    row['private_document'] = copy(document);
    return {'revision': rev + 1};
  }

  @override
  Future<Map<String, dynamic>> savePreferences({
    required Map<String, dynamic> document,
    required int expectedRevision,
  }) async {
    check();
    final rev = preferences['revision'] as int;
    if (rev != expectedRevision) {
      throw const CloudFailure('conflict', 'Changed elsewhere');
    }
    preferences = {'document': copy(document), 'revision': rev + 1};
    return {'revision': rev + 1};
  }

  @override
  Future<void> deleteTrip({
    required String id,
    required int expectedRevision,
  }) async {
    check();
    if (rows[id]?['revision'] != expectedRevision) {
      throw const CloudFailure('conflict', 'Changed elsewhere');
    }
    rows.remove(id);
  }

  @override
  void dispose() {
    unawaited(events.close());
  }

  @override
  Future<Map<String, dynamic>> invite({
    required String tripId,
    required String email,
  }) async => {};
  @override
  Future<Map<String, dynamic>> acceptInvite({required String inviteId}) async =>
      {};
  @override
  Future<void> declineInvite({required String inviteId}) async {}
  @override
  Future<void> revokeInvite({required String inviteId}) async {}
  @override
  Future<void> removeMember({
    required String tripId,
    required String userId,
  }) async {}
  @override
  Future<Map<String, dynamic>> recordSettlement({
    required String tripId,
    required String id,
    required String fromUserId,
    required String toUserId,
    required int amount,
    String notes = '',
  }) async => {};
  @override
  Future<void> confirmSettlement({required String settlementId}) async {}
  @override
  Future<void> rejectSettlement({required String settlementId}) async {}
}

Trip makeTrip({String id = 'trip-one'}) => Trip(
  id: id,
  title: 'Hunza weekend',
  destination: destinations.first,
  start: DateTime(2026, 12, 20),
  end: DateTime(2026, 12, 23),
  budget: 100000,
  group: true,
  members: [const Member('me', 'Alice', role: 'owner')],
);
DemoStore account([String id = alice]) => DemoStore(seedDemo: false)
  ..useAccount(
    id: id,
    name: 'Alice',
    email: 'alice@example.com',
    avatar: 'initials',
  );
TravelSyncController controller(
  DemoStore store,
  FakeCloud repo,
  TravelCache cache,
) {
  final sync = TravelSyncController(
    store: store,
    repository: repo,
    cache: cache,
    debounce: const Duration(days: 1),
    pollInterval: null,
  );
  store.sync = sync;
  return sync;
}

void main() {
  test(
    'canonical hashes ignore object key order but preserve participant order',
    () {
      expect(
        TravelCodec.fingerprint({'b': 2, 'a': 1}),
        TravelCodec.fingerprint({'a': 1, 'b': 2}),
      );
      expect(
        TravelCodec.fingerprint(['a', 'b']),
        isNot(TravelCodec.fingerprint(['b', 'a'])),
      );
    },
  );
  test(
    'codec separates private data and replaces only the signed-in member ID',
    () {
      final t = makeTrip()..members.add(const Member(bob, 'Bob'));
      t.expenses.addAll([
        Expense(
          id: 'shared',
          title: 'Taxi',
          category: 'Transport',
          amount: 101,
          payer: bob,
          participants: [bob, 'me'],
          date: DateTime(2026, 12, 20, 9),
          personal: false,
        ),
        Expense(
          id: 'private',
          title: 'Gift',
          category: 'Shopping',
          amount: 12,
          payer: 'me',
          participants: ['me'],
          date: DateTime(2026, 12, 20, 10),
          personal: true,
        ),
      ]);
      t.reminders.add(
        TripReminder(
          id: 'r',
          title: 'Passport',
          kind: ReminderKind.dateTime,
          when: DateTime(2026, 12, 20, 8),
        ),
      );
      const codec = TravelCodec(alice);
      final shared = codec.shared(t), private = codec.privateData(t);
      expect(shared['expenses'], hasLength(1));
      expect(shared.containsKey('reminders'), false);
      expect((shared['expenses'] as List).first['participants'], [bob, alice]);
      expect(private['expenses'], hasLength(1));
      final restored = codec.readTrip(codec.envelope(t));
      expect(restored.expenses.first.participants, [bob, 'me']);
      expect(restored.reminders.single.when, t.reminders.single.when);
      expect(restored.start, t.start);
    },
  );
  test(
    'create syncs shared and private records and preserves open Trip identity',
    () async {
      final store = account(), repo = FakeCloud(), cache = MemoryTravelCache();
      final sync = controller(store, repo, cache);
      await sync.bindAccount(alice);
      final trip = makeTrip();
      store.saveTrip(trip);
      await sync.syncNow();
      expect(repo.rows.length, 1);
      expect(trip.revision, 1);
      expect(sync.hasPending, false);
      expect(identical(store.trips.single, trip), true);
      expect(repo.writes.single.containsKey('members'), false);
      await sync.persistNow();
      expect((await cache.read(alice))!['trips'], hasLength(1));
      sync.dispose();
      store.dispose();
    },
  );
  test(
    'offline drafts survive a new controller and sync on reconnection',
    () async {
      final cache = MemoryTravelCache(), repo = FakeCloud()..offline = true;
      final store = account();
      final first = controller(store, repo, cache);
      await first.bindAccount(alice);
      store.saveTrip(makeTrip());
      await first.persistNow();
      first.dispose();
      store.dispose();
      final nextStore = account(), nextRepo = FakeCloud()..offline = true;
      final next = controller(nextStore, nextRepo, cache);
      await next.bindAccount(alice);
      expect(nextStore.trips.single.title, 'Hunza weekend');
      expect(next.hasPending, true);
      nextRepo.offline = false;
      await next.syncNow();
      expect(nextRepo.rows.length, 1);
      expect(next.hasPending, false);
      next.dispose();
      nextStore.dispose();
    },
  );
  test(
    'existing cloud preferences load before local defaults can overwrite them',
    () async {
      final repo = FakeCloud()
        ..preferences = {
          'document': {
            'favorites': ['Hunza'],
            'hiddenDestinations': [],
            'darkMode': true,
          },
          'revision': 3,
        };
      final store = account();
      final actual = controller(store, repo, MemoryTravelCache());
      await actual.bindAccount(alice);
      expect(store.favorites, {'Hunza'});
      expect(store.darkMode, true);
      expect(repo.preferences['revision'], 3);
      actual.dispose();
      store.dispose();
    },
  );
  test('concurrent shared edits preserve the draft and require explicit resolution', () async {
    final store = account(), repo = FakeCloud();
    final sync = controller(store, repo, MemoryTravelCache());
    await sync.bindAccount(alice);
    final trip = makeTrip();
    store.saveTrip(trip);
    await sync.syncNow();
    trip.title = 'My offline title';
    store.refresh();
    repo.rows[trip.id]!['document']['title'] = 'Other member title';
    repo.rows[trip.id]!['revision'] = 2;
    await sync.syncNow();
    expect(trip.title, 'My offline title');
    expect(sync.conflicts, contains('${trip.id}:shared'));
    expect(repo.rows[trip.id]!['document']['title'], 'Other member title');
    await sync.resolve('${trip.id}:shared', keepLocal: false);
    expect(trip.title, 'Other member title');
    expect(sync.conflicts, isEmpty);
    expect(sync.hasPending, false);
    sync.dispose();
    store.dispose();
  });
  test(
    'explicit keep local uses latest revision and never blind-overwrites',
    () async {
      final store = account(), repo = FakeCloud();
      final sync = controller(store, repo, MemoryTravelCache());
      await sync.bindAccount(alice);
      final trip = makeTrip();
      store.saveTrip(trip);
      await sync.syncNow();
      trip.title = 'Reviewed local title';
      store.refresh();
      repo.rows[trip.id]!['document']['title'] = 'Changed title';
      repo.rows[trip.id]!['revision'] = 2;
      await sync.syncNow();
      await sync.resolve('${trip.id}:shared', keepLocal: true);
      expect(repo.rows[trip.id]!['document']['title'], 'Reviewed local title');
      expect(trip.revision, 3);
      sync.dispose();
      store.dispose();
    },
  );
  test(
    'remote deletion retains unsynced draft but cannot recreate revoked trip',
    () async {
      final store = account(), repo = FakeCloud();
      final sync = controller(store, repo, MemoryTravelCache());
      await sync.bindAccount(alice);
      final trip = makeTrip();
      store.saveTrip(trip);
      await sync.syncNow();
      trip.title = 'Unsynced draft';
      store.refresh();
      repo.rows.clear();
      await sync.syncNow();
      expect(store.trips, hasLength(1));
      expect(sync.conflicts, contains('${trip.id}:access'));
      expect(repo.rows, isEmpty);
      await sync.resolve('${trip.id}:access', keepLocal: true);
      expect(repo.rows, isEmpty);
      await sync.resolve('${trip.id}:access', keepLocal: false);
      expect(store.trips, isEmpty);
      sync.dispose();
      store.dispose();
    },
  );
  test('delete conflicts can restore the newer cloud trip', () async {
    final store = account(), repo = FakeCloud();
    final sync = controller(store, repo, MemoryTravelCache());
    await sync.bindAccount(alice);
    final trip = makeTrip();
    store.saveTrip(trip);
    await sync.syncNow();
    store.deleteTrip(trip);
    repo.rows[trip.id]!['revision'] = 2;
    repo.rows[trip.id]!['document']['title'] = 'Updated';
    await sync.syncNow();
    expect(sync.conflicts, contains('${trip.id}:delete'));
    await sync.resolve('${trip.id}:delete', keepLocal: false);
    expect(store.trips.single.title, 'Updated');
    expect(repo.rows, hasLength(1));
    sync.dispose();
    store.dispose();
  });
  test(
    'account switch ignores a late snapshot from the previous account',
    () async {
      final store = account(), repo = FakeCloud();
      final sync = controller(store, repo, MemoryTravelCache());
      await sync.bindAccount(alice);
      final late = Completer<Map<String, dynamic>>();
      repo.nextFetch = late;
      final pending = sync.syncNow();
      await Future<void>.delayed(Duration.zero);
      store.useAccount(
        id: bob,
        name: 'Bob',
        email: 'bob@example.com',
        avatar: 'initials',
      );
      repo.userId = bob;
      await sync.bindAccount(bob);
      late.complete({
        'trips': [const TravelCodec(alice).envelope(makeTrip())],
        'preferences': repo.preferences,
      });
      await pending;
      expect(store.trips, isEmpty);
      expect(sync.userId, bob);
      sync.dispose();
      store.dispose();
    },
  );
  test(
    'explicit sign-out clears only that account cache behind queued writes',
    () async {
      final store = account(), repo = FakeCloud(), cache = MemoryTravelCache();
      await cache.write(bob, {'version': 1, 'user_id': bob, 'sentinel': true});
      final sync = controller(store, repo, cache);
      await sync.bindAccount(alice);
      store.saveTrip(makeTrip());
      await sync.persistNow();
      await sync.bindAccount(null, erasePrevious: true);
      await sync.persistNow();
      expect(await cache.read(alice), isNull);
      expect((await cache.read(bob))!['sentinel'], true);
      sync.dispose();
      store.dispose();
    },
  );
  test('account switching resets appearance before adopting the next account defaults', () async {
    final store = account(), repo = FakeCloud(), cache = MemoryTravelCache();
    final sync = controller(store, repo, cache);
    await sync.bindAccount(alice);
    store.setDarkMode(true);
    await sync.syncNow();
    expect(store.darkMode, true);
    store.useAccount(
      id: bob,
      name: 'Bob',
      email: 'bob@example.com',
      avatar: 'initials',
    );
    repo.preferences = {
      'document': {
        'favorites': [],
        'hiddenDestinations': [],
        'darkMode': false,
      },
      'revision': 0,
    };
    await sync.bindAccount(bob);
    expect(store.darkMode, false);
    expect(repo.preferences['document']['darkMode'], false);
    sync.dispose();
    store.dispose();
  });
  test('settlement locking creates a resolvable conflict without changing the trip revision', () async {
    final store = account(), repo = FakeCloud();
    final sync = controller(store, repo, MemoryTravelCache());
    await sync.bindAccount(alice);
    final trip = makeTrip();
    store.saveTrip(trip);
    await sync.syncNow();
    // Accepting Bob's invitation is a server-owned membership change.
    (repo.rows[trip.id]!['members'] as List).add({
      'user_id': bob,
      'name': 'Bob',
      'role': 'member',
    });
    repo.rows[trip.id]!['revision'] = 2;
    await sync.syncNow();
    trip.expenses.add(
      Expense(
        id: 'locked-expense',
        title: 'Taxi',
        category: 'Transport',
        amount: 101,
        payer: 'me',
        participants: ['me', bob],
        date: DateTime(2026, 12, 20),
        personal: false,
      ),
    );
    store.refresh();
    await sync.syncNow();
    final savedRevision = trip.revision, successfulWrites = repo.writes.length;
    trip.expenses
        .clear(); // Offline deletion races a remote receipt confirmation.
    store.refresh();
    repo.rows[trip.id]!['settlements'] = [
      {
        'id': 'received',
        'from_user_id': bob,
        'to_user_id': alice,
        'amount': 50,
        'status': 'confirmed',
        'created_at': '2026-12-20T10:00:00Z',
        'notes': '',
        'expense_ids': ['locked-expense'],
      },
    ];
    repo.saveTripFailure = const CloudFailure(
      'settled_expense_locked',
      'This expense belongs to a confirmed settlement.',
    );
    await sync.syncNow();
    expect(trip.revision, savedRevision);
    expect(trip.expenses, isEmpty); // Keep the unsynced draft for review.
    expect(sync.conflicts, contains('${trip.id}:shared'));
    expect(sync.remoteVersion(trip.id), isNotNull);
    expect(sync.error, isNull);
    // Keeping an invalid draft cannot erase the conflict or alter cloud history.
    await sync.resolve('${trip.id}:shared', keepLocal: true);
    expect(sync.conflicts, contains('${trip.id}:shared'));
    await sync.resolve('${trip.id}:shared', keepLocal: false);
    expect(trip.expenses.single.amount, 101);
    expect(trip.payments.single.expenseIds, ['locked-expense']);
    expect(sync.conflicts, isEmpty);
    expect(sync.hasPending, false);
    expect(repo.writes.length, successfulWrites);
    sync.dispose();
    store.dispose();
  });
  test('pending transfers do not change balances; confirmed transfers reconcile exactly', () {
    final trip = makeTrip()..members.add(const Member(bob, 'Bob'));
    trip.expenses.add(
      Expense(
        id: 'e',
        title: 'Taxi',
        category: 'Transport',
        amount: 101,
        payer: 'me',
        participants: ['me', bob],
        date: DateTime(2026),
        personal: false,
      ),
    );
    trip.payments.add(
      RecordedSettlement(
        id: 'p',
        from: bob,
        to: 'me',
        amount: 50,
        status: 'pending',
        createdAt: DateTime(2026),
      ),
    );
    expect(balances(trip).first.net, 50);
    trip.payments[0] = RecordedSettlement(
      id: 'p',
      from: bob,
      to: 'me',
      amount: 50,
      status: 'confirmed',
      createdAt: DateTime(2026),
      expenseIds: ['e'],
    );
    expect(balances(trip).every((b) => b.net == 0), true);
    expect(settlements(balances(trip)), isEmpty);
    expect(balances(trip).first.paid, 101);
    expect(balances(trip).first.share, 51);
  });
}
