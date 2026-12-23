import 'package:flutter_test/flutter_test.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/utils/expense_math.dart';
import 'package:tripmate/utils/format.dart';

void main() {
  test('sample balances reconcile and personal expenses are separate', () {
    final store = DemoStore();
    final trip = store.trips.first;
    final result = balances(trip);
    final byId = {for (final b in result) b.id: b};
    expect(trip.sharedSpent, 900000);
    expect(trip.personalSpent, 85000);
    expect(byId['me']!.net, 250000);
    expect(byId['abd']!.net, -50000);
    expect(byId['mah']!.net, -200000);
    expect(result.fold<int>(0, (total, b) => total + b.net), 0);
    expect(
      settlements(result).fold<int>(0, (total, s) => total + s.amount),
      250000,
    );
    store.dispose();
  });
  test('one paisa remainder is allocated without losing money', () {
    final expense = Expense(
      id: 'test',
      title: 'Food',
      category: 'Food',
      amount: 100,
      payer: 'a',
      participants: ['a', 'b', 'c'],
      date: DateTime(2026),
      personal: false,
    );
    expect(expenseShares(expense), {'a': 34, 'b': 33, 'c': 33});
  });
  test('adding a member does not change earlier expense shares', () {
    final store = DemoStore();
    final trip = store.trips.first;
    final before = balances(trip).map((b) => b.net).toList();
    trip.members.add(const Member('new', 'New member'));
    expect(balances(trip).map((b) => b.net).toList(), [...before, 0]);
    store.dispose();
  });
  test('money parser validates exact decimal amounts', () {
    expect(parseMoney('12.01'), 1201);
    expect(parseMoney('1,000.50'), 100050);
    expect(parseMoney('2.001'), isNull);
    expect(parseMoney('-3'), isNull);
  });
  test('greeting and countdown use local calendar day', () {
    final store = DemoStore();
    final trip = store.trips.first;
    expect(greeting(DateTime(2026, 12, 11, 8)), 'Good morning');
    expect(greeting(DateTime(2026, 12, 11, 14)), 'Good afternoon');
    expect(greeting(DateTime(2026, 12, 11, 21)), 'Good evening');
    expect(tripCountdown(trip, trip.start), 'Starts today');
    expect(
      tripCountdown(trip, trip.start.subtract(const Duration(days: 1))),
      'In 1 day',
    );
    expect(
      tripCountdown(trip, trip.end.add(const Duration(days: 1))),
      'Completed',
    );
    store.dispose();
  });
  test('solo budget uses personal expenses', () {
    final store = DemoStore();
    final solo = store.trips.last;
    expect(solo.group, false);
    expect(solo.budgetSpent, 220000);
    expect(solo.sharedSpent, 0);
    expect(solo.readiness, .5);
    store.dispose();
  });
}
