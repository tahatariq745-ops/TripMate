import 'dart:collection';

import 'package:flutter/material.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

IconData reminderIcon(ReminderKind kind) => switch (kind) {
  ReminderKind.dateTime => Icons.alarm_rounded,
  ReminderKind.location => Icons.location_on_outlined,
  ReminderKind.activity => Icons.event_available_outlined,
};
String kindLabel(ReminderKind kind) => switch (kind) {
  ReminderKind.dateTime => 'Date & time',
  ReminderKind.location => 'Location',
  ReminderKind.activity => 'Activity',
};

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  int filter = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final list = widget.trip.reminders
          .where(
            (r) => filter == 2
                ? r.done
                : !r.done && (filter != 1 || r.kind == ReminderKind.location),
          )
          .toList();
      return Scaffold(
        appBar: AppBar(
          title: const Text('Smart reminders'),
          actions: [
            IconButton(
              tooltip: 'Add reminder',
              onPressed: () => openPage(
                context,
                ReminderForm(store: widget.store, trip: widget.trip),
              ),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => openPage(
            context,
            ReminderForm(store: widget.store, trip: widget.trip),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Reminder'),
        ),
        body: PageBody(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
          children: [
            PageIntro('Never miss a moment', widget.trip.title),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const {
                  0: 'Upcoming',
                  1: 'Location',
                  2: 'Done',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: filter == entry.key,
                    onSelected: (_) => setState(() => filter = entry.key),
                  ),
              ],
            ),
            const SizedBox(height: 15),
            ReminderDeliveryCard(store: widget.store, trip: widget.trip),
            const SizedBox(height: 15),
            if (list.isEmpty)
              const EmptyState(
                Icons.notifications_none,
                'No reminders here',
                'Create a reminder for your next activity or destination.',
              ),
            for (final r in list) ...[
              Dismissible(
                key: ValueKey(r.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: Palette.deep,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(
                        r.done ? Icons.undo : Icons.check,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        r.done ? 'Restore' : 'Complete',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                onDismissed: (_) {
                  r.done = !r.done;
                  widget.store.refresh();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        r.done ? 'Reminder completed' : 'Reminder restored',
                      ),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () {
                          r.done = !r.done;
                          widget.store.refresh();
                        },
                      ),
                    ),
                  );
                },
                child: Panel(
                  onTap: () => openPage(
                    context,
                    ReminderForm(
                      store: widget.store,
                      trip: widget.trip,
                      reminder: r,
                    ),
                  ),
                  padding: const EdgeInsets.all(13),
                  child: Row(
                    children: [
                      IconTile(reminderIcon(r.kind)),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              reminderLabel(r, widget.trip),
                              style: const TextStyle(fontSize: 12),
                            ),
                            if (r.kind == ReminderKind.activity &&
                                !widget.trip.activities.any(
                                  (a) => a.id == r.activityId,
                                ))
                              const Text(
                                'Tap to choose another activity. No phone alert is scheduled.',
                                style: TextStyle(fontSize: 12),
                              ),
                            const SizedBox(height: 5),
                            Text(
                              kindLabel(r.kind),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                                color: Palette.accent(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: r.done ? 'Mark upcoming' : 'Mark complete',
                        onPressed: () {
                          r.done = !r.done;
                          widget.store.refresh();
                        },
                        icon: Icon(
                          r.done
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: Palette.accent(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => openPage(
                context,
                ReminderForm(store: widget.store, trip: widget.trip),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Create reminder'),
            ),
            const SizedBox(height: 13),
            Text(
              'Completing or deleting a reminder cancels its phone alert. Editing an activity updates its reminder time.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      );
    },
  );
}

class ReminderDeliveryCard extends StatefulWidget {
  const ReminderDeliveryCard({
    super.key,
    required this.store,
    required this.trip,
  });
  final DemoStore store;
  final Trip trip;
  @override
  State<ReminderDeliveryCard> createState() => _ReminderDeliveryCardState();
}

class _ReminderDeliveryCardState extends State<ReminderDeliveryCard> {
  late final NotificationService service;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    service = widget.store.notifications ?? NotificationService.instance;
    if (!widget.store.isDemo) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) service.status();
      });
    }
  }

  Future<void> perform(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> enableArrival() async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Enable arrival alerts?'),
        scrollable: true,
        content: const Text(
          'TripMate uses your precise location in the background to notify you when you enter a saved reminder area, even when the app is closed. Android checks these areas on your phone; TripMate does not upload your live location history.\n\nArrival alerts operate during the trip dates. You can continue using every other feature without enabling them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    await perform(() async {
      var current = await service.status();
      if (!current.notifications) {
        current = await service.requestNotificationPermission();
      }
      if (!current.preciseLocation) {
        current = await service.requestLocationPermission();
      }
      if (!mounted) return;
      if (!current.preciseLocation || !current.notifications) {
        toast(
          context,
          'Permission was not granted. Your reminder remains saved.',
        );
        return;
      }
      if (!current.backgroundLocation) {
        final settings = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Allow background arrival alerts'),
            scrollable: true,
            content: const Text(
              'On the next Android settings page, open Permissions → Location and select “Allow all the time”. Keep precise location enabled. This lets your arrival reminders work while TripMate is closed.\n\nYou can change this permission later in Android settings.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Not now'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Open settings'),
              ),
            ],
          ),
        );
        if (settings == true) await service.openBackgroundLocationSettings();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.store.isDemo) {
      return const DemoNote(
        'Demo reminders stay in this preview. Sign in to save your own reminders and enable Android phone alerts.',
      );
    }
    if (!service.supported) {
      return const DemoNote(
        'Your reminders are saved here. Scheduled phone alerts and arrival detection are available in the Android app after you allow the required permissions.',
      );
    }
    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final status = service.currentStatus;
        final hasArrival = widget.trip.reminders.any(
          (r) => r.kind == ReminderKind.location && !r.done,
        );
        return Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.notifications_active_outlined),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Phone reminders',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (busy)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    IconButton(
                      tooltip: 'Refresh phone reminder status',
                      onPressed: () => perform(() async {
                        final account = widget.store.accountId;
                        if (account != null) {
                          await service.sync(
                            account,
                            widget.store.trips,
                            force: true,
                          );
                        }
                        await service.status();
                      }),
                      icon: const Icon(Icons.refresh),
                    ),
                ],
              ),
              if (status == null)
                const Text('Checking phone settings…')
              else ...[
                Text(
                  status.notifications
                      ? '${status.scheduled} scheduled alerts · ${status.geofences} active arrival areas'
                      : 'Phone notification permission is needed to deliver alerts.',
                ),
                const SizedBox(height: 8),
                if (!status.notifications)
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => perform(service.requestNotificationPermission),
                    icon: const Icon(Icons.notifications_outlined),
                    label: const Text('Allow phone notifications'),
                  ),
                if (status.notifications && !status.exactAlarms) ...[
                  const Text(
                    'Android may delay time reminders to save battery. Allow precise alarms if an activity needs an exact alert time.',
                  ),
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => perform(service.requestExactAlarmPermission),
                    icon: const Icon(Icons.alarm),
                    label: const Text('Precise alarm settings'),
                  ),
                ],
                if (hasArrival) ...[
                  const SizedBox(height: 8),
                  Text(
                    status.locationReady
                        ? 'Arrival permissions are enabled. Android may deliver an alert a few minutes after entering an active area.'
                        : 'Arrival alerts need precise location, background location and phone notifications.',
                  ),
                  if (!status.locationReady)
                    OutlinedButton.icon(
                      onPressed: busy ? null : enableArrival,
                      icon: const Icon(Icons.location_on_outlined),
                      label: const Text('Enable arrival alerts'),
                    ),
                  if (!status.locationEnabled)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => perform(service.openLocationSettings),
                      child: const Text('Turn on phone location'),
                    ),
                  if (!status.playServices)
                    const Text(
                      'Arrival alerts require Google Play services on this phone.',
                    ),
                ],
                if (service.error != null || status.message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    service.error ?? status.message!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                TextButton(
                  onPressed: busy
                      ? null
                      : () => perform(service.openNotificationSettings),
                  child: const Text('Android notification settings'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class ReminderForm extends StatefulWidget {
  const ReminderForm({
    super.key,
    required this.store,
    required this.trip,
    this.reminder,
  });
  final DemoStore store;
  final Trip trip;
  final TripReminder? reminder;
  @override
  State<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<ReminderForm> {
  final key = GlobalKey<FormState>();
  late final TextEditingController title;
  late ReminderKind kind;
  late DateTime date;
  late TimeOfDay time;
  late Destination location;
  late int radius, minutes;
  String? activityId;
  late bool customLocation;
  late final TextEditingController placeName, latitude, longitude;
  @override
  void initState() {
    super.initState();
    final r = widget.reminder;
    title = TextEditingController(text: r?.title ?? '');
    kind = r?.kind ?? ReminderKind.dateTime;
    final when = r?.when ?? DateTime.now().add(const Duration(hours: 1));
    date = dayOnly(when);
    time = TimeOfDay.fromDateTime(when);
    location = r?.location ?? widget.trip.destination;
    radius = (r?.radius ?? 200).clamp(100, 1000);
    minutes = const [5, 10, 15, 30, 60, 120].contains(r?.minutesBefore)
        ? r!.minutesBefore
        : 30;
    activityId =
        widget.trip.activities
            .where((a) => a.id == r?.activityId)
            .firstOrNull
            ?.id ??
        widget.trip.activities.firstOrNull?.id;
    customLocation = !destinations.contains(location);
    placeName = TextEditingController(
      text: customLocation ? location.name : '',
    );
    latitude = TextEditingController(
      text: customLocation ? location.lat.toString() : '',
    );
    longitude = TextEditingController(
      text: customLocation ? location.lng.toString() : '',
    );
  }

  @override
  void dispose() {
    title.dispose();
    placeName.dispose();
    latitude.dispose();
    longitude.dispose();
    super.dispose();
  }

  void save() {
    if (!widget.store.isDemo && !widget.store.trips.contains(widget.trip)) {
      toast(context, 'This trip is no longer available. Go back to My trips.');
      return;
    }
    if (!key.currentState!.validate()) return;
    final when = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (kind == ReminderKind.dateTime && !when.isAfter(DateTime.now())) {
      toast(context, 'Choose a time in the future.');
      return;
    }
    if (kind == ReminderKind.activity && activityId == null) {
      toast(context, 'Add an itinerary activity first.');
      return;
    }
    if (kind == ReminderKind.activity) {
      final a = widget.trip.activities
          .where((a) => a.id == activityId)
          .firstOrNull;
      if (a == null || a.done) {
        toast(context, 'Choose an upcoming, incomplete activity.');
        return;
      }
      if (!a.date
          .subtract(Duration(minutes: minutes))
          .isAfter(DateTime.now())) {
        toast(context, 'The activity reminder must be in the future.');
        return;
      }
    }
    if (kind == ReminderKind.location &&
        !DateTime(
          widget.trip.end.year,
          widget.trip.end.month,
          widget.trip.end.day + 1,
        ).isAfter(DateTime.now())) {
      toast(
        context,
        'This trip has ended. Update its dates before adding an arrival reminder.',
      );
      return;
    }
    final chosenLocation = kind == ReminderKind.location && customLocation
        ? Destination(
            placeName.text.trim(),
            'Custom location',
            'Custom',
            'hunza',
            double.parse(latitude.text.trim()),
            double.parse(longitude.text.trim()),
            'User-selected coordinates',
          )
        : location;
    final r = TripReminder(
      id: widget.reminder?.id ?? widget.store.id(),
      title: title.text.trim(),
      kind: kind,
      when: kind == ReminderKind.dateTime ? when : null,
      location: kind == ReminderKind.location ? chosenLocation : null,
      radius: radius,
      activityId: kind == ReminderKind.activity ? activityId : null,
      minutesBefore: minutes,
      done: widget.reminder?.done ?? false,
    );
    final i = widget.trip.reminders.indexWhere((x) => x.id == r.id);
    if (i < 0) {
      widget.trip.reminders.add(r);
    } else {
      widget.trip.reminders[i] = r;
    }
    widget.store.refresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.reminder == null ? 'Create reminder' : 'Edit reminder',
      ),
      actions: [
        if (widget.reminder != null)
          IconButton(
            tooltip: 'Delete reminder',
            icon: const Icon(Icons.delete_outline, color: Palette.red),
            onPressed: () async {
              if (await confirm(
                    context,
                    'Delete reminder?',
                    'Remove this reminder and cancel its phone alert?',
                  ) &&
                  context.mounted) {
                widget.trip.reminders.removeWhere(
                  (r) => r.id == widget.reminder!.id,
                );
                widget.store.refresh();
                Navigator.pop(context);
              }
            },
          ),
      ],
    ),
    body: Form(
      key: key,
      child: PageBody(
        children: [
          const PageIntro(
            'A little heads-up',
            'Choose when or where your reminder should happen.',
          ),
          TextFormField(
            controller: title,
            decoration: const InputDecoration(
              labelText: 'Reminder title',
              hintText: 'e.g. Pack warm clothes',
            ),
            validator: requiredText,
            maxLength: 70,
          ),
          const SectionTitle('Reminder trigger'),
          for (final k in ReminderKind.values) ...[
            Panel(
              onTap: () => setState(() => kind = k),
              color: kind == k
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surface,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  IconTile(reminderIcon(k)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kindLabel(k),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(switch (k) {
                          ReminderKind.dateTime =>
                            'Choose a specific date and time',
                          ReminderKind.location =>
                            'When entering a selected area',
                          ReminderKind.activity =>
                            'Before an itinerary activity',
                        }, style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  Icon(
                    kind == k
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: Palette.accent(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (kind == ReminderKind.dateTime) ...[
            const SectionTitle('Date and time'),
            DateField(
              label: 'Date',
              value: date,
              onChanged: (d) => setState(() => date = d),
            ),
            const SizedBox(height: 9),
            TimeField(value: time, onChanged: (t) => setState(() => time = t)),
          ],
          if (kind == ReminderKind.location) ...[
            const SectionTitle('Location trigger'),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Destination')),
                ButtonSegment(value: true, label: Text('Custom pin')),
              ],
              selected: {customLocation},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() {
                customLocation = v.first;
                if (!customLocation && !destinations.contains(location)) {
                  location =
                      destinations
                          .where((d) => d.name == widget.trip.destination.name)
                          .firstOrNull ??
                      destinations.first;
                }
              }),
            ),
            const SizedBox(height: 12),
            if (!customLocation)
              DropdownButtonFormField<Destination>(
                initialValue: destinations.contains(location)
                    ? location
                    : destinations.first,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Arrive near',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
                items: destinations
                    .map((d) => DropdownMenuItem(value: d, child: Text(d.name)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => location = v);
                },
              ),
            if (customLocation) ...[
              TextFormField(
                controller: placeName,
                validator: requiredText,
                decoration: const InputDecoration(labelText: 'Place name'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: latitude,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Latitude (-90 to 90)',
                ),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  return n == null || !n.isFinite || n < -90 || n > 90
                      ? 'Enter a valid latitude'
                      : null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: longitude,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: true,
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Longitude (-180 to 180)',
                ),
                validator: (v) {
                  final n = double.tryParse(v?.trim() ?? '');
                  return n == null || !n.isFinite || n < -180 || n > 180
                      ? 'Enter a valid longitude'
                      : null;
                },
              ),
            ],
            const SizedBox(height: 14),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Trigger radius · $radius metres',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Slider(
                    value: radius.toDouble(),
                    min: 100,
                    max: 1000,
                    divisions: 9,
                    label: '$radius m',
                    activeColor: Palette.accent(context),
                    onChanged: (v) => setState(() => radius = v.round()),
                  ),
                  Text(
                    customLocation
                        ? 'Radius is measured around your entered coordinates.'
                        : 'Selected coordinates: ${location.lat.toStringAsFixed(4)}, ${location.lng.toStringAsFixed(4)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
          if (kind == ReminderKind.activity) ...[
            const SectionTitle('Activity reminder'),
            if (widget.trip.activities.isEmpty)
              const DemoNote('Add an activity in the daily itinerary first.')
            else
              DropdownButtonFormField<String>(
                initialValue:
                    widget.trip.activities.any((a) => a.id == activityId)
                    ? activityId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Itinerary activity',
                ),
                items: widget.trip.activities
                    .map(
                      (a) => DropdownMenuItem(
                        value: a.id,
                        child: Text(a.title, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => activityId = v),
              ),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              initialValue: minutes,
              decoration: const InputDecoration(labelText: 'Remind me before'),
              items: [5, 10, 15, 30, 60, 120]
                  .map(
                    (m) =>
                        DropdownMenuItem(value: m, child: Text('$m minutes')),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => minutes = v);
              },
            ),
          ],
          const SizedBox(height: 18),
          Text(
            widget.store.isDemo
                ? 'This is a demo reminder. Native phone alerts are enabled for signed-in accounts.'
                : kind == ReminderKind.location
                ? 'Arrival alerts are active during your trip dates. Enable arrival alerts in reminder settings on your Android phone.'
                : 'Times use your device’s local time zone. Your Android phone delivers alerts after notification permission is enabled.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: save,
            icon: const Icon(Icons.check),
            label: const Text('Save reminder'),
          ),
        ],
      ),
    ),
  );
}
