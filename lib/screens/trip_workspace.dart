import 'dart:collection';

import 'package:flutter/material.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'expenses.dart';
import 'cloud_features.dart';
import 'explore.dart';
import 'planner.dart';
import 'reminders.dart';
import 'trip_form.dart';

class TripWorkspace extends StatelessWidget {
  const TripWorkspace({super.key, required this.store, required this.trip});
  final DemoStore store;
  final Trip trip;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      if (!store.isDemo && store.sync != null && !store.trips.contains(trip)) {
        return Scaffold(
          appBar: AppBar(title: const Text('Trip unavailable')),
          body: const PageBody(
            children: [
              EmptyState(
                Icons.luggage_outlined,
                'This trip is no longer available',
                'It may have been deleted or your membership ended. Return to My Trips to continue.',
              ),
            ],
          ),
        );
      }
      final upcoming =
          trip.activities
              .where((a) => !a.done && a.date.isAfter(DateTime.now()))
              .toList()
            ..sort((a, b) => a.date.compareTo(b.date));
      final next = upcoming.firstOrNull;
      return Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              BrandMark(size: 28),
              SizedBox(width: 8),
              Text('TripMate'),
            ],
          ),
          actions: [
            if (store.isDemo || trip.myRole == 'owner')
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'edit') {
                    await openPage(context, TripForm(store: store, trip: trip));
                  } else if (await confirm(
                        context,
                        'Delete trip?',
                        store.isDemo
                            ? 'All locally stored expenses, tasks, and reminders for this trip will be removed.'
                            : 'This deletes the trip and its expenses, reminders and group records for every member after syncing.',
                      ) &&
                      context.mounted) {
                    store.deleteTrip(trip);
                    Navigator.pop(context);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit trip')),
                  PopupMenuItem(value: 'delete', child: Text('Delete trip')),
                ],
              ),
          ],
        ),
        body: PageBody(
          children: [
            if (store.sync != null) ...[
              CloudStatusCard(store: store),
              const SizedBox(height: 10),
            ],
            Panel(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    child: Stack(
                      children: [
                        DestinationArt(
                          destination: trip.destination,
                          store: store,
                          height: MediaQuery.textScalerOf(context)
                              .scale(124)
                              .clamp(124.0, 220.0)
                              .toDouble(),
                        ),
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xE010281F)],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          left: 12,
                          child: Pill(
                            trip.group ? 'Group trip' : 'Solo trip',
                            color: Colors.white,
                            icon: trip.group
                                ? Icons.groups_outlined
                                : Icons.person_outline,
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 13,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                trip.title,
                                style: editorialTitle(
                                  context,
                                  size: 23,
                                  color: Colors.white,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${trip.destination.name} • ${shortDate(trip.start)} – ${shortDate(trip.end)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        _fact(
                          context,
                          Icons.calendar_month_outlined,
                          '${dayOnly(trip.end).difference(dayOnly(trip.start)).inDays + 1} days',
                        ),
                        _fact(
                          context,
                          Icons.groups_outlined,
                          trip.group
                              ? '${trip.members.length} travellers'
                              : 'Solo trip',
                        ),
                        _fact(context, Icons.terrain_outlined, trip.purpose),
                      ],
                    ),
                  ),
                  if (trip.group) ...[
                    const Divider(height: 1, indent: 12, endIndent: 12),
                    ListTile(
                      leading: SizedBox(
                        width: trip.members.take(3).length * 19.0 + 12,
                        height: 30,
                        child: Stack(
                          children: [
                            for (
                              var i = 0;
                              i < trip.members.take(3).length;
                              i++
                            )
                              Positioned(
                                left: i * 19.0,
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: [
                                    Palette.deep,
                                    Palette.teal,
                                    const Color(0xFF92703D),
                                  ][i],
                                  foregroundColor: Colors.white,
                                  child: Text(
                                    trip
                                        .memberName(
                                          trip.members[i].id,
                                          store.name,
                                        )
                                        .characters
                                        .first
                                        .toUpperCase(),
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      title: Text(
                        '${trip.members.length} travel companions',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPage(
                        context,
                        MembersScreen(store: store, trip: trip),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 13),
            Panel(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InkWell(
                    key: const ValueKey('workspace_checklist'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => openPage(
                      context,
                      ChecklistScreen(store: store, trip: trip),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 58,
                          height: 58,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              SizedBox(
                                width: 55,
                                height: 55,
                                child: AnimatedRing(
                                  value: trip.readiness,
                                  strokeWidth: 6,
                                ),
                              ),
                              Text(
                                '${(trip.readiness * 100).round()}%',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Trip readiness',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                '${trip.completedTasks}/${trip.tasks.length} tasks completed',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                              Text(
                                'Manage preparation',
                                style: TextStyle(
                                  color: Palette.accent(context),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 20),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => openPage(
                            context,
                            ExpenseScreen(store: store, trip: trip),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.wallet_outlined,
                                color: Palette.accent(context),
                                size: 21,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                trip.budgetSpent > trip.budget
                                    ? 'Over budget'
                                    : trip.group
                                    ? 'Shared budget left'
                                    : 'Budget left',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                              Text(
                                money((trip.budget - trip.budgetSpent).abs()),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: trip.budgetSpent > trip.budget
                                      ? Theme.of(context).colorScheme.error
                                      : Palette.accent(context),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InkWell(
                          onTap: () => openPage(
                            context,
                            RemindersScreen(store: store, trip: trip),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.notifications_none_rounded,
                                color: Palette.accent(context),
                                size: 21,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Pending reminders',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                              Text(
                                '${trip.reminders.where((r) => !r.done).length}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SectionTitle('Trip toolkit'),
            _grid(context),
            SectionTitle(
              'Next activity',
              action: 'Full itinerary',
              onTap: () =>
                  openPage(context, ItineraryScreen(store: store, trip: trip)),
            ),
            if (next == null)
              const EmptyState(
                Icons.calendar_month_outlined,
                'No upcoming activity',
                'Add a future activity to your trip.',
              )
            else
              InfoRow(
                icon: Icons.schedule_rounded,
                title: next.title,
                subtitle:
                    '${shortDate(next.date)} · ${timeLabel(next.date)} · ${next.place}',
                onTap: () => openPage(
                  context,
                  ActivityForm(store: store, trip: trip, activity: next),
                ),
              ),
            const SectionTitle('Travel conditions'),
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
            const SizedBox(height: 9),
            InfoRow(
              icon: Icons.map_outlined,
              title: 'Trip map',
              subtitle: 'Destinations and itinerary stops',
              onTap: () => openPage(
                context,
                MapScreen(
                  destination: trip.destination,
                  trip: trip,
                  store: store,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
  Widget _fact(BuildContext context, IconData icon, String value) => Expanded(
    child: Column(
      children: [
        Icon(icon, color: Palette.accent(context), size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
  Widget _grid(BuildContext context) {
    final actions = <(IconData, String, String, Widget)>[
      (
        Icons.calendar_month_outlined,
        'Itinerary',
        'Plan your days',
        ItineraryScreen(store: store, trip: trip),
      ),
      (
        Icons.account_balance_wallet_outlined,
        'Expenses',
        'Track spending',
        ExpenseScreen(store: store, trip: trip),
      ),
      if (trip.group)
        (
          Icons.groups_outlined,
          'Members',
          'Travel together',
          MembersScreen(store: store, trip: trip),
        ),
      (
        Icons.checklist_rounded,
        'Checklist',
        'Get prepared',
        ChecklistScreen(store: store, trip: trip),
      ),
      (
        Icons.alarm_rounded,
        'Reminders',
        'Never forget',
        RemindersScreen(store: store, trip: trip),
      ),
      if (store.sync != null)
        (
          Icons.history,
          'Activity',
          'Recent changes',
          TripActivityScreen(store: store, trip: trip),
        ),
      (
        Icons.map_outlined,
        'Map',
        'View places',
        MapScreen(destination: trip.destination, trip: trip, store: store),
      ),
    ];
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: LayoutBuilder(
        builder: (context, c) {
          final columns = MediaQuery.textScalerOf(context).scale(13) > 17
              ? 2
              : 3;
          final width = c.maxWidth / columns;
          return Wrap(
            runSpacing: 6,
            children: [
              for (final a in actions)
                SizedBox(
                  width: width,
                  child: InkWell(
                    key: ValueKey('workspace-${a.$2}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => openPage(context, a.$4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 8,
                      ),
                      child: Column(
                        children: [
                          IconTile(a.$1, size: 37),
                          const SizedBox(height: 6),
                          Text(
                            a.$2,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            a.$3,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              color: Palette.subtle(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
