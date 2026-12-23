import 'dart:collection';

// Shared model types stay independent of Flutter and network libraries.
class Destination {
  const Destination(
    this.name,
    this.region,
    this.category,
    this.asset,
    this.lat,
    this.lng,
    this.description, {
    this.photo,
    this.credit,
  });
  final String name, region, category, asset, description;
  final double lat, lng;
  final String? photo, credit;
  @override
  bool operator ==(Object other) =>
      other is Destination &&
      other.asset == asset &&
      other.name == name &&
      other.lat == lat &&
      other.lng == lng;
  @override
  int get hashCode => Object.hash(asset, name, lat, lng);
}

class Member {
  const Member(this.id, this.name, {this.role = 'member'});
  final String id, name;
  final String role;
}

class RecordedSettlement {
  const RecordedSettlement({
    required this.id,
    required this.from,
    required this.to,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.notes = '',
    this.expenseIds = const [],
  });
  final String id, from, to, status, notes;
  final int amount;
  final DateTime createdAt;
  final List<String> expenseIds;
}

class Activity {
  Activity({
    required this.id,
    required this.title,
    required this.date,
    required this.place,
    this.notes = '',
    this.done = false,
  });
  final String id;
  final String title, place, notes;
  final DateTime date;
  bool done;
}

class PackingTask {
  PackingTask(this.id, this.title, this.assignee, {this.done = false});
  final String id, title, assignee;
  bool done;
}

class Expense {
  Expense({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.payer,
    required this.participants,
    required this.date,
    required this.personal,
  });
  final String id, title, category, payer;
  // Store money as integer paisa so split totals always reconcile.
  final int amount;
  final List<String> participants;
  final DateTime date;
  final bool personal;
}

enum ReminderKind { dateTime, location, activity }

class TripReminder {
  TripReminder({
    required this.id,
    required this.title,
    required this.kind,
    this.when,
    this.location,
    this.radius = 200,
    this.activityId,
    this.minutesBefore = 30,
    this.done = false,
  });
  final String id, title;
  final ReminderKind kind;
  final DateTime? when;
  final Destination? location;
  final int radius, minutesBefore;
  final String? activityId;
  bool done;
}

class Trip {
  Trip({
    required this.id,
    required this.title,
    required this.destination,
    required this.start,
    required this.end,
    required this.budget,
    required this.group,
    this.purpose = 'Adventure',
    List<Member>? members,
    List<Activity>? activities,
    List<Expense>? expenses,
    List<PackingTask>? tasks,
    List<TripReminder>? reminders,
    List<RecordedSettlement>? payments,
    this.ownerId,
    this.revision = 0,
    this.privateRevision = 0,
    this.myRole = 'owner',
  }) : members = members ?? [const Member('me', 'Taha')],
       activities = activities ?? [],
       expenses = expenses ?? [],
       tasks = tasks ?? [],
       reminders = reminders ?? [],
       payments = payments ?? [];
  final String id;
  String title;
  Destination destination;
  DateTime start, end;
  int budget;
  bool group;
  String purpose;
  final List<Member> members;
  final List<Activity> activities;
  final List<Expense> expenses;
  final List<PackingTask> tasks;
  final List<TripReminder> reminders;
  final List<RecordedSettlement> payments;
  String? ownerId;
  int revision, privateRevision;
  String myRole;
  int get completedTasks => tasks.where((t) => t.done).length;
  double get readiness => tasks.isEmpty ? 0 : completedTasks / tasks.length;
  int get sharedSpent =>
      expenses.where((e) => !e.personal).fold(0, (s, e) => s + e.amount);
  int get personalSpent => expenses
      .where((e) => e.personal && e.payer == 'me')
      .fold(0, (s, e) => s + e.amount);
  int get budgetSpent => group ? sharedSpent : personalSpent;
  String memberName(String id, String myName) => id == 'me'
      ? myName
      : members.where((m) => m.id == id).map((m) => m.name).firstOrNull ??
            'Former member';
  String get status {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (today.isBefore(first)) return 'Upcoming';
    if (today.isAfter(last)) return 'Completed';
    return 'Ongoing';
  }
}
