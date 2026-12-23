import 'dart:collection';

import '../models/travel.dart';

const months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
String dateLabel(DateTime d) => '${d.day} ${months[d.month - 1]} ${d.year}';
String shortDate(DateTime d) => '${d.day} ${months[d.month - 1]}';
String timeLabel(DateTime d) =>
    '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
String money(int paisa) {
  final abs = paisa.abs();
  final whole = (abs ~/ 100).toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final fraction = abs % 100;
  return '${paisa < 0 ? '-' : ''}Rs. $whole${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
}

String amountInput(int paisa) =>
    (paisa / 100).toStringAsFixed(paisa % 100 == 0 ? 0 : 2);
int? parseMoney(String text) {
  final s = text.trim().replaceAll(',', '');
  if (!RegExp(r'^\d{1,9}(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  return int.parse(parts[0]) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String reminderLabel(TripReminder r, Trip trip) {
  switch (r.kind) {
    case ReminderKind.dateTime:
      return r.when == null
          ? 'No time selected'
          : '${shortDate(r.when!)} • ${timeLabel(r.when!)}';
    case ReminderKind.location:
      return 'Near ${r.location?.name ?? 'selected place'} • ${r.radius} m';
    case ReminderKind.activity:
      final a = trip.activities.where((a) => a.id == r.activityId).firstOrNull;
      if (a == null) return 'Activity removed';
      final trigger = a.date.subtract(Duration(minutes: r.minutesBefore));
      return '${r.minutesBefore} min before ${a.title} • ${shortDate(trigger)} ${timeLabel(trigger)}';
  }
}

String greeting(DateTime now) => now.hour < 12
    ? 'Good morning'
    : now.hour < 18
    ? 'Good afternoon'
    : 'Good evening';
String tripCountdown(Trip trip, DateTime now) {
  final days = dayOnly(trip.start).difference(dayOnly(now)).inDays;
  if (days > 0) return 'In $days ${days == 1 ? "day" : "days"}';
  if (dayOnly(now).isAfter(dayOnly(trip.end))) return 'Completed';
  return days == 0 ? 'Starts today' : 'In progress';
}
