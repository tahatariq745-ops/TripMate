import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../models/travel.dart';

/// The native bridge keeps OS notifications separate from saved reminder data.
abstract interface class ReminderPlatform {
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? args,
  ]);
}

class AndroidReminderPlatform implements ReminderPlatform {
  static const _channel = MethodChannel('tripmate/reminders');

  @override
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    final value = await _channel.invokeMapMethod<String, dynamic>(method, args);
    return value ?? <String, dynamic>{};
  }
}

class ReminderDeliveryStatus {
  const ReminderDeliveryStatus({
    required this.supported,
    this.notifications = false,
    this.preciseLocation = false,
    this.backgroundLocation = false,
    this.locationEnabled = false,
    this.playServices = false,
    this.exactAlarms = false,
    this.scheduled = 0,
    this.geofences = 0,
    this.message,
  });

  final bool supported,
      notifications,
      preciseLocation,
      backgroundLocation,
      locationEnabled,
      playServices,
      exactAlarms;
  final int scheduled, geofences;
  final String? message;

  bool get locationReady =>
      notifications &&
      preciseLocation &&
      backgroundLocation &&
      locationEnabled &&
      playServices;

  factory ReminderDeliveryStatus.fromMap(Map<String, dynamic> value) =>
      ReminderDeliveryStatus(
        supported: value['supported'] == true,
        notifications: value['notifications'] == true,
        preciseLocation: value['preciseLocation'] == true,
        backgroundLocation: value['backgroundLocation'] == true,
        locationEnabled: value['locationEnabled'] == true,
        playServices: value['playServices'] == true,
        exactAlarms: value['exactAlarms'] == true,
        scheduled: (value['scheduled'] as num?)?.toInt() ?? 0,
        geofences: (value['geofences'] as num?)?.toInt() ?? 0,
        message: value['message'] as String?,
      );
}

/// An immutable, account-scoped instruction. All times are absolute UTC epochs.
class ReminderDelivery {
  const ReminderDelivery({
    required this.key,
    required this.title,
    required this.body,
    required this.tripId,
    required this.kind,
    this.at,
    this.latitude,
    this.longitude,
    this.radius,
    this.startsAt,
    this.expiresAt,
  });

  final String key, title, body, tripId, kind;
  final int? at, radius, startsAt, expiresAt;
  final double? latitude, longitude;

  Map<String, dynamic> toJson() => {
    'key': key,
    'title': title,
    'body': body,
    'tripId': tripId,
    'kind': kind,
    'at': at,
    'latitude': latitude,
    'longitude': longitude,
    'radius': radius,
    'startsAt': startsAt,
    'expiresAt': expiresAt,
  };
}

List<ReminderDelivery> buildReminderPlan(
  String accountId,
  Iterable<Trip> trips,
  DateTime now,
) {
  if (accountId.isEmpty) return const [];
  final result = <ReminderDelivery>[];
  final seen = <String>{};
  for (final trip in trips) {
    for (final reminder in trip.reminders) {
      final key = '$accountId|${trip.id}|${reminder.id}';
      if (reminder.done || !seen.add(key)) continue;
      DateTime? when = reminder.when;
      if (reminder.kind == ReminderKind.activity) {
        final matches = trip.activities.where(
          (a) => a.id == reminder.activityId,
        );
        if (matches.isEmpty || matches.first.done) continue;
        when = matches.first.date.subtract(
          Duration(minutes: reminder.minutesBefore),
        );
      }
      if (reminder.kind != ReminderKind.location) {
        if (when == null || !when.isAfter(now)) continue;
        result.add(
          ReminderDelivery(
            key: key,
            title: reminder.title,
            body: trip.title,
            tripId: trip.id,
            kind: 'time',
            at: when.toUtc().millisecondsSinceEpoch,
          ),
        );
        continue;
      }
      final point = reminder.location;
      final expires = DateTime(trip.end.year, trip.end.month, trip.end.day + 1);
      if (point == null ||
          !point.lat.isFinite ||
          !point.lng.isFinite ||
          point.lat.abs() > 90 ||
          point.lng.abs() > 180 ||
          reminder.radius < 100 ||
          reminder.radius > 5000 ||
          !expires.isAfter(now)) {
        continue;
      }
      final start = DateTime(trip.start.year, trip.start.month, trip.start.day);
      result.add(
        ReminderDelivery(
          key: key,
          title: reminder.title,
          body: '${point.name} · ${trip.title}',
          tripId: trip.id,
          kind: 'location',
          latitude: point.lat,
          longitude: point.lng,
          radius: reminder.radius,
          startsAt: start.toUtc().millisecondsSinceEpoch,
          expiresAt: expires.toUtc().millisecondsSinceEpoch,
        ),
      );
    }
  }
  result.sort((a, b) => a.key.compareTo(b.key));
  return result;
}

/// Android runs alarms and geofences while the app is closed. Other platforms
/// retain reminder records but make no claim of native delivery.
class NotificationService extends ChangeNotifier with WidgetsBindingObserver {
  NotificationService({
    ReminderPlatform? platform,
    bool? supported,
    DateTime Function()? clock,
  }) : _platform = platform ?? AndroidReminderPlatform(),
       supported =
           supported ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
       _clock = clock ?? DateTime.now;

  static final instance = NotificationService();
  final ReminderPlatform _platform;
  final DateTime Function() _clock;
  final bool supported;
  ReminderDeliveryStatus? currentStatus;
  String? error;
  String? _accountId;
  List<Trip> _trips = [];
  String? _lastJson;
  Future<void> _queue = Future<void>.value();
  bool _observing = false;
  bool _disposed = false;

  void _observe() {
    if (_observing || !supported) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
  }

  Future<ReminderDeliveryStatus> status() async {
    if (!supported) {
      return const ReminderDeliveryStatus(
        supported: false,
        message: 'Phone alerts are available in the Android app. Your reminder records are still saved here.',
      );
    }
    _observe();
    try {
      final value = await _platform
          .call('status')
          .timeout(const Duration(seconds: 12));
      currentStatus = ReminderDeliveryStatus.fromMap(value);
      error = null;
    } catch (_) {
      error = 'Phone reminder settings could not be read. Please try again.';
      currentStatus = ReminderDeliveryStatus(supported: true, message: error);
    }
    if (!_disposed) notifyListeners();
    return currentStatus!;
  }

  Future<void> sync(
    String accountId,
    Iterable<Trip> trips, {
    bool force = false,
  }) {
    _accountId = accountId;
    _trips = trips.toList();
    if (!supported) return Future<void>.value();
    _observe();
    final encoded = jsonEncode({
      'accountId': accountId,
      'items': buildReminderPlan(
        accountId,
        _trips,
        _clock(),
      ).map((e) => e.toJson()).toList(),
    });
    if (!force && encoded == _lastJson) return _queue;
    _lastJson = encoded;
    _queue = _queue.then((_) async {
      try {
        final value = await _platform
            .call('sync', jsonDecode(encoded) as Map<String, dynamic>)
            .timeout(const Duration(seconds: 12));
        currentStatus = ReminderDeliveryStatus.fromMap(value);
        error = null;
      } catch (_) {
        _lastJson = null;
        error = 'Your reminder is saved, but phone alerts could not be updated. Open reminder settings to retry.';
      }
      if (!_disposed) notifyListeners();
    });
    return _queue;
  }

  Future<void> clear() {
    _accountId = null;
    _trips = [];
    _lastJson = null;
    if (!supported) return Future<void>.value();
    _queue = _queue.then((_) async {
      try {
        final value = await _platform
            .call('clear')
            .timeout(const Duration(seconds: 12));
        currentStatus = ReminderDeliveryStatus.fromMap(value);
        error = null;
      } catch (_) {
        error = 'Phone alerts could not be cleared. Open Android notification settings if needed.';
      }
      if (!_disposed) notifyListeners();
    });
    return _queue;
  }

  Future<ReminderDeliveryStatus> requestNotificationPermission() =>
      _permission('requestNotificationPermission');
  Future<ReminderDeliveryStatus> requestLocationPermission() =>
      _permission('requestLocationPermission');
  Future<ReminderDeliveryStatus> requestExactAlarmPermission() =>
      _permission('requestExactAlarmPermission');
  Future<ReminderDeliveryStatus> openBackgroundLocationSettings() =>
      _permission('openBackgroundLocationSettings');
  Future<ReminderDeliveryStatus> openNotificationSettings() =>
      _permission('openNotificationSettings');
  Future<ReminderDeliveryStatus> openLocationSettings() =>
      _permission('openLocationSettings');

  Future<ReminderDeliveryStatus> _permission(String method) async {
    if (!supported) return status();
    try {
      await _platform.call(method);
      final account = _accountId;
      if (account != null) await sync(account, _trips, force: true);
    } catch (_) {
      error = 'The phone settings could not be opened. Please try again.';
    }
    return status();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final account = _accountId;
    if (account != null) {
      unawaited(sync(account, _trips, force: true));
    } else {
      unawaited(status());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
