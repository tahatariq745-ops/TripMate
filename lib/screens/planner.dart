import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'explore.dart';
import 'cloud_features.dart';
import 'reminders.dart';

String packingGroup(String title) {
  final t = title.toLowerCase();
  if (t.contains('cloth') || t.contains('jacket') || t.contains('shoe')) {
    return 'Clothes';
  }
  if (t.contains('document') || t.contains('cnic') || t.contains('passport')) {
    return 'Documents';
  }
  if (t.contains('charg') || t.contains('cable') || t.contains('phone')) {
    return 'Gadgets';
  }
  if (t.contains('aid') || t.contains('medic') || t.contains('emergency')) {
    return 'Health & safety';
  }
  return 'Travel arrangements';
}

IconData activityIcon(Activity a) {
  final title = a.title.toLowerCase();
  if (title.contains('lunch') ||
      title.contains('dinner') ||
      title.contains('food') ||
      title.contains('breakfast')) {
    return Icons.restaurant_outlined;
  }
  if (title.contains('hotel') ||
      title.contains('stay') ||
      title.contains('check-in')) {
    return Icons.hotel_outlined;
  }
  if (title.contains('depart') ||
      title.contains('arriv') ||
      title.contains('drive')) {
    return Icons.directions_car_outlined;
  }
  return Icons.photo_camera_outlined;
}

class ItineraryScreen extends StatefulWidget {
  const ItineraryScreen({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  State<ItineraryScreen> createState() => _ItineraryScreenState();
}

class _ItineraryScreenState extends State<ItineraryScreen> {
  DateTime? selectedDay;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final trip = widget.trip, store = widget.store;
      final activities = trip.activities.toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      final dayKeys = List.generate(
        (dayOnly(trip.end).difference(dayOnly(trip.start)).inDays + 1)
            .clamp(1, 366)
            .toInt(),
        (i) => DateTime(trip.start.year, trip.start.month, trip.start.day + i),
      );
      final day = dayKeys.contains(selectedDay) ? selectedDay : null;
      final visible = activities
          .where((a) => day == null || dayOnly(a.date) == day)
          .toList();
      final days = <DateTime, List<Activity>>{};
      for (final a in visible) {
        days.putIfAbsent(dayOnly(a.date), () => []).add(a);
      }
      final complete = activities.where((a) => a.done).length;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Your journey'),
          actions: [
            IconButton(
              tooltip: 'Add activity',
              onPressed: () =>
                  openPage(context, ActivityForm(store: store, trip: trip)),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            child: FilledButton.icon(
              onPressed: () =>
                  openPage(context, ActivityForm(store: store, trip: trip)),
              icon: const Icon(Icons.add),
              label: const Text('Add activity'),
            ),
          ),
        ),
        body: PageBody(
          children: [
            PageIntro(
              'Itinerary & Reminders',
              '${trip.title} • ${shortDate(trip.start)} – ${shortDate(trip.end)}',
            ),
            ScenicWeather(
              store: store,
              destination: trip.destination,
              onTap: () => openPage(
                context,
                WeatherScreen(
                  destination: trip.destination,
                  demo: store.isDemo,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Panel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconTile(Icons.route_outlined, size: 38),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Your journey',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              '$complete of ${activities.length} activities complete',
                              style: TextStyle(
                                fontSize: 12,
                                color: Palette.subtle(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AnimatedProgress(
                    value: activities.isEmpty
                        ? 0
                        : complete / activities.length,
                    minHeight: 6,
                  ),
                ],
              ),
            ),
            const SectionTitle('Choose a day'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        'All days',
                        style: TextStyle(
                          color: day == null
                              ? Theme.of(context).colorScheme.onPrimary
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      selected: day == null,
                      onSelected: (_) => setState(() => selectedDay = null),
                    ),
                  ),
                  for (final d in dayKeys)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Day ${d.difference(dayOnly(trip.start)).inDays + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                color: day == d
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              shortDate(d),
                              style: TextStyle(
                                fontSize: 11,
                                color: day == d
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        selected: day == d,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => selectedDay = d),
                      ),
                    ),
                ],
              ),
            ),
            if (visible.isEmpty) ...[
              const SizedBox(height: 12),
              const EmptyState(
                Icons.event_note_outlined,
                'A fresh itinerary',
                'Start by adding a place, activity or departure time.',
              ),
            ],
            for (final entry in days.entries) ...[
              SectionTitle(
                'Day ${entry.key.difference(dayOnly(trip.start)).inDays + 1} · ${shortDate(entry.key)}',
              ),
              for (final a in entry.value) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 62,
                      child: Column(
                        children: [
                          const SizedBox(height: 11),
                          Text(
                            timeLabel(a.date),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Palette.accent(context),
                            ),
                          ),
                          const SizedBox(height: 7),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: Icon(
                              a.done
                                  ? Icons.check_circle
                                  : Icons.radio_button_checked,
                              key: ValueKey(a.done),
                              size: 18,
                              color: Palette.accent(context),
                            ),
                          ),
                          Container(
                            height: 28,
                            width: 1,
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Panel(
                        color: a.done ? Palette.pale : null,
                        onTap: () => openPage(
                          context,
                          ActivityForm(store: store, trip: trip, activity: a),
                        ),
                        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                        child: Row(
                          children: [
                            IconTile(activityIcon(a), size: 30),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.title,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      decoration: a.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.place_outlined,
                                        size: 14,
                                        color: Palette.subtle(context),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          a.place,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Palette.subtle(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (a.notes.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Text(
                                        a.notes,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Checkbox(
                              value: a.done,
                              onChanged: (v) {
                                a.done = v ?? false;
                                HapticFeedback.selectionClick();
                                store.refresh();
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ],
            SectionTitle(
              'Reminders',
              action: '+ Add',
              onTap: () =>
                  openPage(context, ReminderForm(store: store, trip: trip)),
            ),
            if (trip.reminders.where((r) => !r.done).isEmpty)
              const EmptyState(
                Icons.notifications_none,
                'No pending reminders',
                'Add a reminder before departure.',
              ),
            for (final r in trip.reminders.where((r) => !r.done).take(3)) ...[
              InfoRow(
                icon: reminderIcon(r.kind),
                title: r.title,
                subtitle: reminderLabel(r, trip),
                onTap: () => openPage(
                  context,
                  ReminderForm(store: store, trip: trip, reminder: r),
                ),
              ),
              const SizedBox(height: 6),
            ],
            TextButton(
              onPressed: () =>
                  openPage(context, RemindersScreen(store: store, trip: trip)),
              child: const Text('View all reminders'),
            ),
          ],
        ),
      );
    },
  );
}

class ActivityForm extends StatefulWidget {
  const ActivityForm({
    super.key,
    required this.store,
    required this.trip,
    this.activity,
  });
  final DemoStore store;
  final Trip trip;
  final Activity? activity;
  @override
  State<ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<ActivityForm> {
  final key = GlobalKey<FormState>();
  late final TextEditingController title, place, notes;
  late DateTime day;
  late TimeOfDay time;
  @override
  void initState() {
    super.initState();
    final a = widget.activity;
    title = TextEditingController(text: a?.title ?? '');
    place = TextEditingController(
      text: a?.place ?? widget.trip.destination.name,
    );
    notes = TextEditingController(text: a?.notes ?? '');
    day = dayOnly(a?.date ?? widget.trip.start);
    time = a == null
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay.fromDateTime(a.date);
  }

  @override
  void dispose() {
    title.dispose();
    place.dispose();
    notes.dispose();
    super.dispose();
  }

  void save() {
    if (!widget.store.isDemo && !widget.store.trips.contains(widget.trip)) {
      toast(context, 'This trip is no longer available.');
      return;
    }
    if (!key.currentState!.validate()) return;
    if (day.isBefore(dayOnly(widget.trip.start)) ||
        day.isAfter(dayOnly(widget.trip.end))) {
      toast(context, 'Activity date must be within the trip.');
      return;
    }
    final a = Activity(
      id: widget.activity?.id ?? widget.store.id(),
      title: title.text.trim(),
      place: place.text.trim(),
      notes: notes.text.trim(),
      date: DateTime(day.year, day.month, day.day, time.hour, time.minute),
      done: widget.activity?.done ?? false,
    );
    final i = widget.trip.activities.indexWhere((x) => x.id == a.id);
    if (i < 0) {
      widget.trip.activities.add(a);
    } else {
      widget.trip.activities[i] = a;
    }
    widget.store.refresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.activity == null ? 'Add activity' : 'Edit activity'),
      actions: [
        if (widget.activity != null)
          IconButton(
            tooltip: 'Delete activity',
            icon: const Icon(Icons.delete_outline, color: Palette.red),
            onPressed: () async {
              if (await confirm(
                    context,
                    'Delete activity?',
                    'Linked activity reminders will also be removed.',
                  ) &&
                  context.mounted) {
                widget.trip.reminders.removeWhere(
                  (r) => r.activityId == widget.activity!.id,
                );
                widget.trip.activities.removeWhere(
                  (a) => a.id == widget.activity!.id,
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
            'Plan a moment',
            'Add a stop, an activity or a departure to the schedule.',
          ),
          TextFormField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Activity name'),
            validator: requiredText,
            maxLength: 70,
          ),
          const SizedBox(height: 9),
          TextFormField(
            controller: place,
            decoration: const InputDecoration(
              labelText: 'Place',
              prefixIcon: Icon(Icons.place_outlined),
            ),
            validator: requiredText,
            maxLength: 70,
          ),
          const SizedBox(height: 9),
          DateField(
            label: 'Day',
            value: day,
            first: dayOnly(widget.trip.start),
            last: dayOnly(widget.trip.end),
            onChanged: (d) => setState(() => day = d),
          ),
          const SizedBox(height: 8),
          TimeField(value: time, onChanged: (t) => setState(() => time = t)),
          const SizedBox(height: 14),
          TextFormField(
            controller: notes,
            decoration: const InputDecoration(
              labelText: 'Notes (optional)',
              alignLabelWithHint: true,
            ),
            maxLines: 3,
            maxLength: 250,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: save,
            icon: const Icon(Icons.check),
            label: const Text('Save activity'),
          ),
        ],
      ),
    ),
  );
}

class ChecklistScreen extends StatelessWidget {
  const ChecklistScreen({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: const Text('Trip checklist'),
        actions: [
          IconButton(
            tooltip: 'Add task',
            onPressed: () =>
                openPage(context, TaskForm(store: store, trip: trip)),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: PageBody(
        children: [
          PageIntro(
            'Ready for the road?',
            'Tick off tasks as you get prepared.',
          ),
          Panel(
            child: Row(
              children: [
                SizedBox(
                  height: 85,
                  width: 85,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        height: 80,
                        width: 80,
                        child: AnimatedRing(
                          value: trip.readiness,
                          strokeWidth: 8,
                        ),
                      ),
                      Text(
                        '${(trip.readiness * 100).round()}%',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Trip readiness',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${trip.completedTasks} of ${trip.tasks.length} tasks completed',
                        style: const TextStyle(),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Progress updates automatically.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Palette.accent(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle('Preparation tasks'),
          if (trip.tasks.isEmpty)
            const EmptyState(
              Icons.checklist_rounded,
              'No tasks yet',
              'Add packing items or travel preparation tasks.',
            ),
          for (final group in [
            'Clothes',
            'Documents',
            'Gadgets',
            'Health & safety',
            'Travel arrangements',
          ])
            if (trip.tasks.any(
              (task) => packingGroup(task.title) == group,
            )) ...[
              Panel(
                padding: const EdgeInsets.all(4),
                child: ExpansionTile(
                  initiallyExpanded: true,
                  title: Text(
                    group,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${trip.tasks.where((t) => packingGroup(t.title) == group && t.done).length}/${trip.tasks.where((t) => packingGroup(t.title) == group).length} complete',
                    style: const TextStyle(fontSize: 11),
                  ),
                  children: [
                    for (final task in trip.tasks.where(
                      (task) => packingGroup(task.title) == group,
                    )) ...[
                      Panel(
                        color: task.done ? Palette.pale : null,
                        onTap: () => openPage(
                          context,
                          TaskForm(store: store, trip: trip, task: task),
                        ),
                        padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
                        child: Row(
                          children: [
                            Checkbox(
                              value: task.done,
                              activeColor: Palette.accent(context),
                              onChanged: (v) {
                                task.done = v ?? false;
                                HapticFeedback.selectionClick();
                                store.refresh();
                              },
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      decoration: task.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  Text(
                                    'Assigned to ${trip.memberName(task.assignee, store.name)}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.edit_outlined, size: 18),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 9),
          FilledButton.icon(
            onPressed: () =>
                openPage(context, TaskForm(store: store, trip: trip)),
            icon: const Icon(Icons.add),
            label: const Text('Add task'),
          ),
        ],
      ),
    ),
  );
}

class TaskForm extends StatefulWidget {
  const TaskForm({
    super.key,
    required this.store,
    required this.trip,
    this.task,
  });
  final DemoStore store;
  final Trip trip;
  final PackingTask? task;
  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  final key = GlobalKey<FormState>();
  late final TextEditingController title;
  late String assignee;
  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.task?.title ?? '');
    assignee = widget.task?.assignee ?? 'me';
  }

  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  void save() {
    if (!widget.store.isDemo && !widget.store.trips.contains(widget.trip)) {
      toast(context, 'This trip is no longer available.');
      return;
    }
    if (!key.currentState!.validate()) return;
    final task = PackingTask(
      widget.task?.id ?? widget.store.id(),
      title.text.trim(),
      assignee,
      done: widget.task?.done ?? false,
    );
    final i = widget.trip.tasks.indexWhere((t) => t.id == task.id);
    if (i < 0) {
      widget.trip.tasks.add(task);
    } else {
      widget.trip.tasks[i] = task;
    }
    widget.store.refresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.task == null ? 'Add task' : 'Edit task'),
      actions: [
        if (widget.task != null)
          IconButton(
            tooltip: 'Delete task',
            icon: const Icon(Icons.delete_outline, color: Palette.red),
            onPressed: () async {
              if (await confirm(
                    context,
                    'Delete task?',
                    'This will change readiness progress.',
                  ) &&
                  context.mounted) {
                widget.trip.tasks.removeWhere((t) => t.id == widget.task!.id);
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
            'Prepare for the trip',
            'Assign a packing item or preparation task.',
          ),
          TextFormField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Task name'),
            validator: requiredText,
            maxLength: 70,
          ),
          if (widget.trip.group) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: assignee,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Assign to'),
              items: widget.trip.members
                  .map(
                    (m) => DropdownMenuItem(
                      value: m.id,
                      child: Text(
                        widget.trip.memberName(m.id, widget.store.name),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => assignee = v);
              },
            ),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: save,
            icon: const Icon(Icons.check),
            label: const Text('Save task'),
          ),
        ],
      ),
    ),
  );
}

class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  Future<void> add(BuildContext context) async {
    var input = '';
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add travel companion'),
        content: TextField(
          onChanged: (v) => input = v,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Companion name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, input.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null || !context.mounted) return;
    if (name.isEmpty ||
        trip.members.any(
          (m) =>
              trip.memberName(m.id, store.name).toLowerCase() ==
              name.toLowerCase(),
        )) {
      toast(context, 'Please enter a unique companion name.');
      return;
    }
    trip.members.add(Member(store.id(), name));
    store.refresh();
  }

  Future<void> rename(BuildContext context, Member member) async {
    var input = member.name;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit companion name'),
        content: TextFormField(
          initialValue: member.name,
          onChanged: (v) => input = v,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Companion name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, input.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    if (result.isEmpty ||
        trip.members.any(
          (m) =>
              m.id != member.id &&
              trip.memberName(m.id, store.name).toLowerCase() ==
                  result.toLowerCase(),
        )) {
      toast(context, 'Please enter a unique companion name.');
      return;
    }
    final index = trip.members.indexWhere((m) => m.id == member.id);
    if (index < 0) return;
    trip.members[index] = Member(member.id, result);
    store.refresh();
  }

  @override
  Widget build(BuildContext context) => !store.isDemo && store.sync != null
      ? CloudMembersScreen(store: store, trip: trip)
      : ListenableBuilder(
          listenable: store,
          builder: (context, _) => Scaffold(
            appBar: AppBar(title: const Text('Travel companions')),
            body: PageBody(
              children: [
                PageIntro(
                  'Better together',
                  '${trip.members.length} travellers · ${trip.title}',
                ),
                for (final m in trip.members) ...[
                  Panel(
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: Palette.pale,
                          foregroundColor: Palette.deep,
                          child: Text(
                            trip
                                .memberName(m.id, store.name)
                                .characters
                                .first
                                .toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                trip.memberName(m.id, store.name),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                m.id == 'me'
                                    ? 'Trip organizer · You'
                                    : 'Demo companion',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        if (m.id == 'me') const Pill('Owner'),
                        if (m.id != 'me')
                          IconButton(
                            tooltip: 'Edit companion',
                            onPressed: () => rename(context, m),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        if (m.id != 'me')
                          IconButton(
                            tooltip: 'Remove companion',
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () async {
                              if (trip.expenses.any(
                                    (e) =>
                                        e.payer == m.id ||
                                        e.participants.contains(m.id),
                                  ) ||
                                  trip.tasks.any((t) => t.assignee == m.id)) {
                                toast(
                                  context,
                                  'This member has expense shares or assigned tasks. Reassign or delete those first.',
                                );
                                return;
                              }
                              if (await confirm(
                                    context,
                                    'Remove companion?',
                                    'Remove ${m.name} from this local trip.',
                                  ) &&
                                  context.mounted) {
                                trip.members.remove(m);
                                store.refresh();
                              }
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 9),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () => add(context),
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Add companion'),
                ),
                const SizedBox(height: 12),
                const DemoNote(
                  'Demo companions are local records, not real invitations. Adding a companion never changes previously recorded expense shares. Supabase invitations and multi-user access will be integrated later.',
                ),
              ],
            ),
          ),
        );
}
