import 'dart:convert';

import '../models/travel.dart';

/// The wire format uses real user IDs. Only the current UI calls its user 'me'.
class TravelCodec {
  const TravelCodec(this.userId);
  final String userId;
  String wireId(String id) => id == 'me' ? userId : id;
  String localId(String id) => id == userId ? 'me' : id;

  static Map<String, dynamic> object(Object? value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};
  static List<Map<String, dynamic>> objects(Object? value) =>
      value is List ? value.map(object).toList() : [];
  static String text(Object? value, [String fallback = '']) =>
      value is String ? value : fallback;
  static int integer(Object? value, [int fallback = 0]) =>
      value is num ? value.toInt() : fallback;
  static DateTime date(Object? value) =>
      DateTime.parse(value as String).toLocal();
  static String calendarDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  static Map<String, dynamic> destination(Destination d) => {
    'name': d.name,
    'region': d.region,
    'category': d.category,
    'asset': d.asset,
    'lat': d.lat,
    'lng': d.lng,
    'description': d.description,
    if (d.photo != null) 'photo': d.photo,
    if (d.credit != null) 'credit': d.credit,
  };
  static Destination readDestination(Object? value) {
    final d = object(value);
    return Destination(
      text(d['name']),
      text(d['region']),
      text(d['category']),
      text(d['asset']),
      (d['lat'] as num).toDouble(),
      (d['lng'] as num).toDouble(),
      text(d['description']),
      photo: d['photo'] as String?,
      credit: d['credit'] as String?,
    );
  }

  Map<String, dynamic> expense(Expense e) => {
    'id': e.id,
    'title': e.title,
    'category': e.category,
    'amount': e.amount,
    'payer': wireId(e.payer),
    'participants': e.participants.map(wireId).toList(),
    'date': e.date.toUtc().toIso8601String(),
    'personal': e.personal,
  };
  Expense readExpense(Map<String, dynamic> e) => Expense(
    id: text(e['id']),
    title: text(e['title']),
    category: text(e['category'], 'Other'),
    amount: integer(e['amount']),
    payer: localId(text(e['payer'])),
    participants: (e['participants'] as List)
        .cast<String>()
        .map(localId)
        .toList(),
    date: date(e['date']),
    personal: e['personal'] == true,
  );

  Map<String, dynamic> shared(Trip trip) => {
    'id': trip.id,
    'title': trip.title,
    'destination': destination(trip.destination),
    'start': calendarDate(trip.start),
    'end': calendarDate(trip.end),
    'budget': trip.budget,
    'group': trip.group,
    'purpose': trip.purpose,
    'activities': [
      for (final a in trip.activities)
        {
          'id': a.id,
          'title': a.title,
          'date': a.date.toUtc().toIso8601String(),
          'place': a.place,
          'notes': a.notes,
          'done': a.done,
        },
    ],
    'tasks': [
      for (final t in trip.tasks)
        {
          'id': t.id,
          'title': t.title,
          'assignee': wireId(t.assignee),
          'done': t.done,
        },
    ],
    'expenses': [
      for (final e in trip.expenses.where((e) => !e.personal)) expense(e),
    ],
  };

  Map<String, dynamic> privateData(Trip trip) => {
    'expenses': [
      for (final e in trip.expenses.where((e) => e.personal && e.payer == 'me'))
        expense(e),
    ],
    'reminders': [
      for (final r in trip.reminders)
        {
          'id': r.id,
          'title': r.title,
          'kind': r.kind.name,
          'when': r.when?.toUtc().toIso8601String(),
          'location': r.location == null ? null : destination(r.location!),
          'radius': r.radius,
          'activityId': r.activityId,
          'minutesBefore': r.minutesBefore,
          'done': r.done,
        },
    ],
  };

  Trip readTrip(Map<String, dynamic> envelope) {
    final d = object(envelope['document']);
    final p = object(envelope['private_document']);
    return Trip(
      id: text(envelope['id'], text(d['id'])),
      title: text(d['title']),
      destination: readDestination(d['destination']),
      start: date(d['start']),
      end: date(d['end']),
      budget: integer(d['budget']),
      group: d['group'] == true,
      purpose: text(d['purpose'], 'Adventure'),
      ownerId: envelope['owner_id'] as String?,
      revision: integer(envelope['revision']),
      privateRevision: integer(envelope['private_revision']),
      myRole: text(envelope['my_role'], 'member'),
      members: [
        for (final m in objects(envelope['members']))
          Member(
            localId(text(m['user_id'])),
            text(m['name'], 'Traveller'),
            role: text(m['role'], 'member'),
          ),
      ],
      activities: [
        for (final a in objects(d['activities']))
          Activity(
            id: text(a['id']),
            title: text(a['title']),
            date: date(a['date']),
            place: text(a['place']),
            notes: text(a['notes']),
            done: a['done'] == true,
          ),
      ],
      tasks: [
        for (final t in objects(d['tasks']))
          PackingTask(
            text(t['id']),
            text(t['title']),
            localId(text(t['assignee'])),
            done: t['done'] == true,
          ),
      ],
      expenses: [
        ...objects(d['expenses']).map(readExpense),
        ...objects(p['expenses']).map(readExpense),
      ],
      reminders: [
        for (final r in objects(p['reminders']))
          TripReminder(
            id: text(r['id']),
            title: text(r['title']),
            kind: ReminderKind.values.firstWhere(
              (k) => k.name == r['kind'],
              orElse: () => ReminderKind.dateTime,
            ),
            when: r['when'] == null ? null : date(r['when']),
            location: r['location'] == null
                ? null
                : readDestination(r['location']),
            radius: integer(r['radius'], 200),
            activityId: r['activityId'] as String?,
            minutesBefore: integer(r['minutesBefore'], 30),
            done: r['done'] == true,
          ),
      ],
      payments: [
        for (final s in objects(envelope['settlements']))
          RecordedSettlement(
            id: text(s['id']),
            from: localId(text(s['from_user_id'])),
            to: localId(text(s['to_user_id'])),
            amount: integer(s['amount']),
            status: text(s['status']),
            createdAt: date(s['created_at']),
            notes: text(s['notes']),
            expenseIds: (s['expense_ids'] as List? ?? []).cast<String>(),
          ),
      ],
    );
  }

  Map<String, dynamic> envelope(Trip trip) => {
    'id': trip.id,
    'owner_id': trip.ownerId ?? userId,
    'revision': trip.revision,
    'private_revision': trip.privateRevision,
    'my_role': trip.myRole,
    'document': shared(trip),
    'private_document': privateData(trip),
    'members': [
      for (final m in trip.members)
        {
          'user_id': wireId(m.id),
          'name': m.name,
          'role': m.id == 'me' && trip.myRole == 'owner' ? 'owner' : m.role,
        },
    ],
    'settlements': [
      for (final s in trip.payments)
        {
          'id': s.id,
          'from_user_id': wireId(s.from),
          'to_user_id': wireId(s.to),
          'amount': s.amount,
          'status': s.status,
          'created_at': s.createdAt.toUtc().toIso8601String(),
          'notes': s.notes,
          'expense_ids': s.expenseIds,
        },
    ],
  };

  /// Keep the Trip instance used by an open screen while replacing its data.
  static void updateInPlace(Trip target, Trip incoming) {
    target.title = incoming.title;
    target.destination = incoming.destination;
    target.start = incoming.start;
    target.end = incoming.end;
    target.budget = incoming.budget;
    target.group = incoming.group;
    target.purpose = incoming.purpose;
    target.ownerId = incoming.ownerId;
    target.revision = incoming.revision;
    target.privateRevision = incoming.privateRevision;
    target.myRole = incoming.myRole;
    target.members
      ..clear()
      ..addAll(incoming.members);
    target.activities
      ..clear()
      ..addAll(incoming.activities);
    target.tasks
      ..clear()
      ..addAll(incoming.tasks);
    target.expenses
      ..clear()
      ..addAll(incoming.expenses);
    target.reminders
      ..clear()
      ..addAll(incoming.reminders);
    target.payments
      ..clear()
      ..addAll(incoming.payments);
  }

  static String fingerprint(Object? document) =>
      jsonEncode(_canonical(document));
  static Object? _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }
}
