import 'dart:collection';

import 'package:flutter/material.dart';

import '../auth/auth_controller.dart';
import '../data/demo_store.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'expenses.dart';
import 'explore.dart';
import 'cloud_features.dart';
import 'planner.dart';
import 'reminders.dart';
import 'trip_workspace.dart';
import 'trip_form.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.onExplore,
    required this.onTrips,
    required this.onCreate,
    this.onAccount,
  });
  final DemoStore store;
  final VoidCallback onExplore, onTrips, onCreate;
  final VoidCallback? onAccount;
  @override
  Widget build(BuildContext context) {
    final active = store.trips.where((t) => t.status != 'Completed').toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final t = active.firstOrNull;
    final visible = destinations
        .where((d) => !store.hiddenDestinations.contains(d.name))
        .toList();
    final next = t == null
        ? null
        : (t.activities
                  .where((a) => !a.done && a.date.isAfter(DateTime.now()))
                  .toList()
                ..sort((a, b) => a.date.compareTo(b.date)))
              .firstOrNull;
    return PageBody(
      onRefresh: () async {
        await Future<void>.delayed(const Duration(milliseconds: 240));
        store.refresh();
      },
      children: [
        Row(
          children: [
            const BrandMark(size: 36),
            const SizedBox(width: 9),
            const Expanded(
              child: Text(
                'TripMate',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                  letterSpacing: -.8,
                ),
              ),
            ),
            IconButton(
              tooltip: store.darkMode ? 'Light mode' : 'Dark mode',
              onPressed: () => store.setDarkMode(!store.darkMode),
              icon: Icon(
                store.darkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Notifications',
              onPressed: () =>
                  openPage(context, NotificationsScreen(store: store)),
              icon: Badge(
                isLabelVisible: store.trips.any(
                  (t) => t.reminders.any((r) => !r.done),
                ),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${greeting(DateTime.now())}, ${store.name.split(' ').first}!',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: editorialTitle(context, size: 25),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Your next adventure awaits.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Palette.subtle(context),
                    ),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: onAccount,
              borderRadius: BorderRadius.circular(24),
              child: ProfileAvatar(store: store, radius: 21),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (!store.isDemo) ...[
          if (store.sync != null) ...[
            CloudStatusCard(store: store),
            const SizedBox(height: 8),
            InfoRow(
              icon: Icons.mail_outline,
              title: 'Trip invitations',
              subtitle: '${store.sync!.invitations.length} waiting for you',
              onTap: () => openPage(context, InvitationsScreen(store: store)),
            ),
          ] else
            const DemoNote(
              'Your account is connected. Cloud travel storage is unavailable in this preview.',
            ),
          const SizedBox(height: 10),
        ],
        Panel(
          onTap: onExplore,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: Palette.accent(context)),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Where do you want to go?',
                  style: TextStyle(fontSize: 13),
                ),
              ),
              Icon(
                Icons.tune_rounded,
                color: Palette.subtle(context),
                size: 20,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _quick(
              context,
              Icons.add_location_alt_outlined,
              'Plan',
              onCreate,
              const Color(0xFFE2F0EA),
              Palette.deep,
            ),
            _quick(
              context,
              Icons.wallet_outlined,
              'Expenses',
              t == null
                  ? onCreate
                  : () =>
                        openPage(context, ExpenseScreen(store: store, trip: t)),
              const Color(0xFFF4E8D4),
              const Color(0xFF8A5C17),
            ),
            _quick(
              context,
              Icons.event_note_outlined,
              'Schedule',
              t == null
                  ? onTrips
                  : () => openPage(
                      context,
                      ItineraryScreen(store: store, trip: t),
                    ),
              const Color(0xFFE9EBD9),
              const Color(0xFF526B37),
            ),
            _quick(
              context,
              Icons.notifications_active_outlined,
              'Reminders',
              t == null
                  ? () => openPage(context, NotificationsScreen(store: store))
                  : () => openPage(
                      context,
                      RemindersScreen(store: store, trip: t),
                    ),
              const Color(0xFFF4E4DF),
              const Color(0xFF9B5848),
            ),
          ],
        ),
        SectionTitle('Your next trip', action: 'All trips', onTap: onTrips),
        if (t != null) ...[
          SoftEntrance(
            child: Panel(
              onTap: () =>
                  openPage(context, TripWorkspace(store: store, trip: t)),
              onLongPress: () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (sheet) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(title: Text(t.title)),
                      ListTile(
                        leading: const Icon(Icons.edit_outlined),
                        title: const Text('Edit trip'),
                        onTap: () {
                          Navigator.pop(sheet);
                          openPage(context, TripForm(store: store, trip: t));
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.arrow_forward),
                        title: const Text('Open trip'),
                        onTap: () {
                          Navigator.pop(sheet);
                          openPage(
                            context,
                            TripWorkspace(store: store, trip: t),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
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
                          destination: t.destination,
                          store: store,
                          height: MediaQuery.textScalerOf(context)
                              .scale(116)
                              .clamp(116.0, 190.0)
                              .toDouble(),
                        ),
                        const Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xDD102A21)],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 9,
                          left: 10,
                          child: Pill(
                            tripCountdown(t, DateTime.now()),
                            icon: Icons.calendar_today_outlined,
                            color: Colors.white,
                          ),
                        ),
                        Positioned(
                          left: 13,
                          right: 12,
                          bottom: 11,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: editorialTitle(
                                        context,
                                        size: 22,
                                        color: Colors.white,
                                      ),
                                    ),
                                    Text(
                                      '${shortDate(t.start)} – ${shortDate(t.end)} • ${t.members.length} traveller${t.members.length == 1 ? '' : 's'}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_outward,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Trip readiness',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${(t.readiness * 100).round()}%',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Palette.accent(context),
                                ),
                              ),
                              const SizedBox(height: 3),
                              AnimatedProgress(
                                value: t.readiness,
                                minHeight: 4,
                                color: Palette.accent(context),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Container(
                          width: 1,
                          height: 47,
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.budgetSpent > t.budget
                                    ? 'Over budget'
                                    : 'Budget left',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                money((t.budget - t.budgetSpent).abs()),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: t.budgetSpent > t.budget
                                      ? Theme.of(context).colorScheme.error
                                      : Palette.accent(context),
                                  fontSize: 17,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: Panel(
                  onTap: () =>
                      openPage(context, ChecklistScreen(store: store, trip: t)),
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      Icon(
                        Icons.checklist_rounded,
                        color: Palette.accent(context),
                        size: 22,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Packing',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              '${t.tasks.length - t.completedTasks} left',
                              style: TextStyle(
                                fontSize: 11,
                                color: Palette.subtle(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Panel(
                  onTap: () => openPage(
                    context,
                    WeatherScreen(
                      destination: t.destination,
                      demo: store.isDemo,
                    ),
                  ),
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_outlined,
                        color: Palette.accent(context),
                        size: 22,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Weather',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              store.isDemo
                                  ? 'Sample forecast'
                                  : 'Current + 5 days',
                              style: TextStyle(
                                fontSize: 11,
                                color: Palette.subtle(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SectionTitle(
            'Your travel agenda',
            action: 'Schedule',
            onTap: () =>
                openPage(context, ItineraryScreen(store: store, trip: t)),
          ),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (next != null)
                  ListTile(
                    leading: Icon(
                      Icons.schedule_rounded,
                      color: Palette.accent(context),
                    ),
                    title: Text(next.title),
                    subtitle: Text(
                      '${shortDate(next.date)} • ${timeLabel(next.date)}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(
                      context,
                      ItineraryScreen(store: store, trip: t),
                    ),
                  )
                else
                  ListTile(
                    leading: Icon(
                      Icons.event_available,
                      color: Palette.accent(context),
                    ),
                    title: const Text('No upcoming activity'),
                    subtitle: const Text('Add an activity to your itinerary.'),
                    onTap: () => openPage(
                      context,
                      ItineraryScreen(store: store, trip: t),
                    ),
                  ),
                const Divider(height: 1, indent: 14, endIndent: 14),
                ListTile(
                  leading: Icon(
                    Icons.notifications_none_rounded,
                    color: Palette.accent(context),
                  ),
                  title: Text(
                    '${t.reminders.where((r) => !r.done).length} pending reminders',
                  ),
                  subtitle: const Text('Dates, times and places'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openPage(context, RemindersScreen(store: store, trip: t)),
                ),
              ],
            ),
          ),
        ] else ...[
          const EmptyState(
            Icons.luggage_outlined,
            'No upcoming trip',
            'Create your first journey to get started.',
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add),
            label: const Text('Plan a trip'),
          ),
        ],
        SectionTitle(
          'Explore destinations',
          action: 'Discover',
          onTap: onExplore,
        ),
        if (visible.isEmpty)
          const EmptyState(
            Icons.travel_explore,
            'No destinations',
            'The demo catalogue is currently empty.',
          )
        else
          SizedBox(
            height:
                194 +
                (MediaQuery.textScalerOf(context).scale(14) - 14)
                        .clamp(0.0, 50.0)
                        .toDouble() *
                    3,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: visible.length,
              separatorBuilder: (context, i) => const SizedBox(width: 10),
              itemBuilder: (context, i) => SizedBox(
                width: 151,
                child: DestinationCard(
                  destination: visible[i],
                  store: store,
                  compact: true,
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        Text(
          store.isDemo ? 'Offline demo • Changes are kept for this session.' : 'Email account connected • Travel plans are not yet saved to the cloud.',
          style: TextStyle(color: Palette.subtle(context), fontSize: 11),
        ),
      ],
    );
  }

  Widget _quick(
    BuildContext context,
    IconData icon,
    String text,
    VoidCallback onTap,
    Color tint,
    Color ink,
  ) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 49,
              height: 44,
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.primaryContainer
                    : tint,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Icon(
                icon,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Theme.of(context).colorScheme.onPrimaryContainer
                    : ink,
                size: 23,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    ),
  );
}

class MyTripsScreen extends StatefulWidget {
  const MyTripsScreen({super.key, required this.store, required this.onCreate});
  final DemoStore store;
  final VoidCallback onCreate;
  @override
  State<MyTripsScreen> createState() => _MyTripsScreenState();
}

class _MyTripsScreenState extends State<MyTripsScreen> {
  static const filters = ['All', 'Upcoming', 'Ongoing', 'Completed'];
  String query = '';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => DefaultTabController(
      length: filters.length,
      child: Column(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const PageIntro(
                      'My itinerary',
                      'Your journeys, past and future.',
                    ),
                    TextField(
                      onChanged: (v) => setState(() => query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search trips',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [for (final f in filters) Tab(text: f)],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [for (final filter in filters) _trips(filter)],
            ),
          ),
        ],
      ),
    ),
  );
  Widget _trips(String filter) {
    final list =
        widget.store.trips
            .where(
              (t) =>
                  (filter == 'All' || t.status == filter) &&
                  '${t.title} ${t.destination.name}'.toLowerCase().contains(
                    query.toLowerCase(),
                  ),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    return PageBody(
      key: ValueKey(filter),
      children: [
        if (list.isEmpty)
          const EmptyState(
            Icons.travel_explore,
            'No matching trips',
            'Choose another tab or create a journey.',
          ),
        for (final t in list) ...[
          TripCard(
            trip: t,
            store: widget.store,
            onTap: () =>
                openPage(context, TripWorkspace(store: widget.store, trip: t)),
            onEdit: () =>
                openPage(context, TripForm(store: widget.store, trip: t)),
          ),
          const SizedBox(height: 13),
        ],
        FilledButton.icon(
          onPressed: widget.onCreate,
          icon: const Icon(Icons.add),
          label: const Text('Create trip'),
        ),
      ],
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.store});
  final DemoStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final list = <(Trip, TripReminder)>[
        for (final t in store.trips)
          for (final r in t.reminders)
            if (!r.done) (t, r),
      ];
      return Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: PageBody(
          children: [
            const PageIntro(
              'Your travel updates',
              'A handy overview of pending reminder records.',
            ),
            const DemoNote(
              'This is an in-app reminder inbox, not a live push notification service.',
            ),
            const SectionTitle('Pending reminders'),
            if (list.isEmpty)
              const EmptyState(
                Icons.notifications_none,
                'All caught up',
                'No pending reminder records.',
              ),
            for (final item in list) ...[
              InfoRow(
                icon: reminderIcon(item.$2.kind),
                title: item.$2.title,
                subtitle:
                    '${item.$1.title} · ${reminderLabel(item.$2, item.$1)}',
                onTap: () => openPage(
                  context,
                  RemindersScreen(store: store, trip: item.$1),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      );
    },
  );
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.store, this.radius = 32});
  final DemoStore store;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final icon = switch (store.avatar) {
      'mountain' => Icons.terrain_rounded,
      'forest' => Icons.park_outlined,
      'compass' => Icons.explore_outlined,
      _ => null,
    };
    final words = store.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2);
    final initials = words.map((s) => s.characters.first.toUpperCase()).join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: Palette.pale,
      foregroundColor: Palette.deep,
      child: icon == null
          ? Padding(
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  initials.isEmpty ? 'T' : initials,
                  maxLines: 1,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: radius * .78,
                  ),
                ),
              ),
            )
          : Icon(icon, size: radius),
    );
  }
}

class AccountScreen extends StatelessWidget {
  const AccountScreen({
    super.key,
    required this.store,
    required this.onSignOut,
    this.onTrips,
    this.auth,
    this.signingOut = false,
  });

  final DemoStore store;
  final VoidCallback onSignOut;
  final VoidCallback? onTrips;
  final AuthController? auth;
  final bool signingOut;

  void _edit(BuildContext context) =>
      openPage(context, EditProfileScreen(store: store, auth: auth));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => PageBody(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My profile',
                style: editorialTitle(context, size: 28),
              ),
            ),
            IconButton(
              tooltip: store.darkMode ? 'Light appearance' : 'Dark appearance',
              onPressed: () => store.setDarkMode(!store.darkMode),
              icon: Icon(
                store.darkMode
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ForestBanner(
          landscape: true,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 17),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                Semantics(
                  button: true,
                  label: 'Change profile avatar',
                  child: InkWell(
                    onTap: signingOut ? null : () => _edit(context),
                    borderRadius: BorderRadius.circular(50),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFE2B45E),
                          width: 1.5,
                        ),
                      ),
                      child: ProfileAvatar(store: store, radius: 41),
                    ),
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  store.name,
                  style: editorialTitle(context, size: 25, color: Colors.white),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  store.email,
                  textAlign: TextAlign.center,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFDBE9DD),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  store.isDemo
                      ? 'YOUR TRAVEL SPACE • DEMO'
                      : 'YOUR TRAVEL SPACE • EMAIL ACCOUNT',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF2D69C),
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('profile_edit'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54),
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: signingOut ? null : () => _edit(context),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit profile'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 7),
          child: Row(
            children: [
              _stat(context, '${store.trips.length}', 'My trips', onTrips),
              _stat(
                context,
                '${store.trips.where((t) => t.status == 'Completed').length}',
                'Completed',
                () => openPage(context, TravelHistoryScreen(store: store)),
              ),
              _stat(
                context,
                '${store.favorites.length}',
                'Saved places',
                () => openPage(context, SavedScreen(store: store)),
              ),
            ],
          ),
        ),
        const SectionTitle('My travel space'),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _setting(
                context,
                Icons.favorite_border,
                'Saved destinations',
                '${store.favorites.length} saved places',
                () => openPage(context, SavedScreen(store: store)),
              ),
              const Divider(height: 1, indent: 15, endIndent: 15),
              _setting(
                context,
                Icons.notifications_none,
                'Reminder inbox',
                '${store.trips.fold<int>(0, (n, t) => n + t.reminders.where((r) => !r.done).length)} pending reminders',
                () => openPage(context, NotificationsScreen(store: store)),
              ),
              const Divider(height: 1, indent: 15, endIndent: 15),
              _setting(
                context,
                Icons.history,
                'Travel history',
                'Completed journeys',
                () => openPage(context, TravelHistoryScreen(store: store)),
              ),
            ],
          ),
        ),
        if (store.sync != null) ...[
          const SizedBox(height: 12),
          CloudStatusCard(store: store),
          const SizedBox(height: 8),
          InfoRow(
            icon: Icons.mail_outline,
            title: 'Trip invitations',
            subtitle: '${store.sync!.invitations.length} waiting',
            onTap: () => openPage(context, InvitationsScreen(store: store)),
          ),
        ],
        const SectionTitle('Preferences'),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              SwitchListTile(
                secondary: Icon(
                  Icons.dark_mode_outlined,
                  color: Palette.accent(context),
                ),
                title: const Text('Dark mode'),
                value: store.darkMode,
                onChanged: store.setDarkMode,
              ),
              const Divider(height: 1, indent: 15, endIndent: 15),
              ListTile(
                leading: Icon(
                  Icons.image_outlined,
                  color: Palette.accent(context),
                ),
                title: const Text('Offline photo library'),
                subtitle: const Text('Bundled destination photos'),
              ),
            ],
          ),
        ),
        const SectionTitle('About TripMate'),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _setting(
                context,
                Icons.info_outline,
                'About the app and credits',
                'Technology and sources',
                () => openPage(context, AboutScreen(liveAuth: !store.isDemo)),
              ),
              if (store.isDemo) ...[
                const Divider(height: 1, indent: 15, endIndent: 15),
                _setting(
                  context,
                  Icons.restart_alt,
                  'Reset demonstration data',
                  'Restore original sample trips',
                  () async {
                    if (await confirm(
                          context,
                          'Reset demo?',
                          'Your local trip changes and profile will be replaced with the sample data.',
                        ) &&
                        context.mounted) {
                      store.reset();
                      toast(context, 'Demo reset.');
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const ValueKey('account_signout'),
          onPressed: signingOut ? null : onSignOut,
          icon: signingOut
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.logout),
          label: Text(
            signingOut
                ? 'Signing out…'
                : store.isDemo
                ? 'Back to welcome screen'
                : 'Sign out',
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            store.isDemo
                ? 'TripMate • Group 15 • Offline demo v8.5'
                : 'TripMate • Group 15 • Connected edition v8.5',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ),
        if (!store.isDemo) ...[
          const SizedBox(height: 8),
          Text(
            store.sync != null
                ? 'Your profile and synced travel changes are saved to your account. Check sync status before signing out with unsynced edits.'
                : 'Your profile is saved to your account. Travel data is temporary in this preview.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Palette.subtle(context)),
          ),
        ],
      ],
    ),
  );

  Widget _stat(
    BuildContext context,
    String value,
    String label,
    VoidCallback? action,
  ) => Expanded(
    child: InkWell(
      onTap: action,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              color: Palette.accent(context),
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Palette.subtle(context)),
          ),
        ],
      ),
    ),
  );

  Widget _setting(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback action,
  ) => InkWell(
    key: ValueKey('setting-$title'),
    onTap: action,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      child: Row(
        children: [
          Icon(icon, color: Palette.accent(context), size: 23),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: Palette.subtle(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, size: 19, color: Palette.subtle(context)),
        ],
      ),
    ),
  );
}

class TravelHistoryScreen extends StatelessWidget {
  const TravelHistoryScreen({super.key, required this.store});
  final DemoStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Travel history')),
      body: PageBody(
        children: [
          const PageIntro(
            'Journeys remembered',
            'Your completed trips in one place.',
          ),
          if (!store.trips.any((t) => t.status == 'Completed'))
            const EmptyState(
              Icons.history,
              'No completed trips',
              'Your travel history will appear here when you finish a trip.',
            ),
          for (final t in store.trips.where(
            (t) => t.status == 'Completed',
          )) ...[
            InfoRow(
              icon: Icons.luggage_outlined,
              title: t.title,
              subtitle:
                  '${t.destination.name} • ${shortDate(t.start)} – ${shortDate(t.end)}',
              onTap: () =>
                  openPage(context, TripWorkspace(store: store, trip: t)),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    ),
  );
}

class SavedScreen extends StatelessWidget {
  const SavedScreen({super.key, required this.store});
  final DemoStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Saved destinations')),
      body: PageBody(
        children: [
          const PageIntro('Places to remember', 'Your travel wishlist.'),
          if (store.favorites.isEmpty)
            const EmptyState(
              Icons.favorite_border,
              'No saved places',
              'Tap a heart on a destination to save it.',
            ),
          for (final d in destinations.where(
            (d) => store.favorites.contains(d.name),
          )) ...[
            DestinationCard(destination: d, store: store),
            const SizedBox(height: 12),
          ],
        ],
      ),
    ),
  );
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, required this.store, this.auth});
  final DemoStore store;
  final AuthController? auth;
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController name;
  late final TextEditingController email;
  late String avatar;
  bool saving = false;
  String? error;
  bool get liveAccount => !widget.store.isDemo;

  @override
  void initState() {
    super.initState();
    avatar = widget.store.avatar;
    name = TextEditingController(text: widget.store.name);
    email = TextEditingController(text: widget.store.email);
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (!liveAccount) {
      widget.store.avatar = avatar;
      widget.store.name = name.text.trim();
      widget.store.email = email.text.trim();
      widget.store.refresh();
      Navigator.pop(context);
      return;
    }
    final controller = widget.auth;
    if (controller == null) {
      setState(
        () => error = 'Please sign in again before changing your profile.',
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await controller.updateProfile(name: name.text, avatar: avatar);
      if (!mounted) return;
      // The auth listener updates the displayed identity after the server saves it.
      Navigator.pop(context);
    } catch (failure) {
      if (!mounted) return;
      setState(
        () => error = failure is AuthFailure ? failure.message : 'Your profile could not be saved. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Edit profile')),
    body: Form(
      key: formKey,
      child: PageBody(
        children: [
          PageIntro(
            'Personal details',
            liveAccount
                ? 'Your name and avatar are saved to your account.'
                : 'Changes affect the local demo identity only.',
          ),
          const SectionTitle('Choose an avatar'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final item in [
                ('initials', 'Initials', Icons.person_outline),
                ('mountain', 'Mountain', Icons.terrain),
                ('forest', 'Forest', Icons.park_outlined),
                ('compass', 'Compass', Icons.explore_outlined),
              ])
                ChoiceChip(
                  key: ValueKey('avatar-${item.$1}'),
                  avatar: Icon(
                    item.$3,
                    size: 17,
                    color: avatar == item.$1
                        ? Theme.of(context).colorScheme.onPrimary
                        : Palette.accent(context),
                  ),
                  label: Text(
                    item.$2,
                    style: TextStyle(
                      color: avatar == item.$1
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  selected: avatar == item.$1,
                  showCheckmark: false,
                  onSelected: saving
                      ? null
                      : (_) => setState(() => avatar = item.$1),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const ValueKey('profile_name'),
            controller: name,
            enabled: !saving,
            decoration: const InputDecoration(labelText: 'Name'),
            validator: requiredText,
            maxLength: 40,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const ValueKey('profile_email'),
            controller: email,
            enabled: !saving,
            readOnly: liveAccount,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Email',
              suffixIcon: liveAccount ? const Icon(Icons.lock_outline) : null,
              helperText: liveAccount
                  ? 'Your verified sign-in email. Secure email changes will be added in a later step.'
                  : null,
              helperMaxLines: 4,
            ),
            validator: liveAccount
                ? null
                : (value) =>
                      value != null &&
                          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                              .hasMatch(value.trim())
                      ? null
                      : 'Enter a valid email',
          ),
          if (error != null) ...[
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                key: const ValueKey('profile_error'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  height: 1.4,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const ValueKey('profile_save'),
            onPressed: saving ? null : save,
            child: saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save profile'),
          ),
        ],
      ),
    ),
  );
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.liveAuth = false});
  final bool liveAuth;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('About TripMate')),
    body: PageBody(
      children: [
        const Center(child: BrandMark(size: 76)),
        const SizedBox(height: 16),
        const Center(
          child: Text(
            'TripMate',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
          ),
        ),
        const Center(child: Text('Plan together. Travel better.')),
        const SectionTitle('Semester project'),
        const Panel(
          child: Text(
            'Air University Islamabad • Group 15\nMuhammad Taha Tariq (2502077)\nMuhammad Abdullah (2504637)\nMuhammad Mahad (2502075)',
            style: TextStyle(height: 1.65),
          ),
        ),
        const SectionTitle('Technology'),
        Panel(
          child: Text(
            liveAuth
                ? 'Flutter and Dart with Provider/ChangeNotifier state. Supabase handles email sign-up, sign-in, email confirmation, sessions and account profile details. Trip data is saved to PostgreSQL with account and group access rules. Open-Meteo forecasts, OpenStreetMap maps, GPS, recorded transfers and Android reminder delivery are integrated. Sign-in uses email. Android reminders require device permissions.'
                : 'Flutter and Dart with Provider/ChangeNotifier state and named authentication routes. This isolated demo uses sample data. The signed-in app connects Supabase/PostgreSQL, Open-Meteo, OpenStreetMap and Android reminders.',
            style: const TextStyle(height: 1.5),
          ),
        ),
        const SectionTitle('Artwork and photo credits'),
        const Panel(
          child: Text(
            'Local photographs are bundled for offline use. Verified sources: Ijaz Rafi (Attabad Lake), Farhan Aslam (Murree), Arif Esapzai (Skardu), Wasif Mehmood (Islamabad) Adnan Temur Barcha (Gilgit) and Faiz ur Rehman (Naran, Pexels). Other supplied previews have unverified source/license information. See IMAGE_CREDITS.md. Photos use cover cropping without stretching.',
            style: TextStyle(height: 1.5),
          ),
        ),
        const SizedBox(height: 14),
        DemoNote(
          liveAuth
              ? 'Signed-in trips and preferences are stored securely in your account. Weather and maps require an internet connection for new data. Android reminders require device permissions.'
              : 'The offline demo uses sample trips and forecasts. No account is required. Demo changes reset when the app restarts.',
        ),
      ],
    ),
  );
}
