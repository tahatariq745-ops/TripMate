import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_store.dart';
import '../data/local_photos.dart';
import '../models/travel.dart';
import '../services/weather_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/nearby.dart';
import '../widgets/common.dart';
import 'trip_form.dart';
import 'trip_workspace.dart';
import 'live_map_weather.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, required this.store});
  final DemoStore store;
  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  String query = '', filter = 'All';
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final list = destinations
          .where(
            (d) =>
                !widget.store.hiddenDestinations.contains(d.name) &&
                (filter == 'All' ||
                    filter == 'Saved' &&
                        widget.store.favorites.contains(d.name) ||
                    d.category == filter) &&
                ('${d.name} ${d.region}'.toLowerCase().contains(
                  query.toLowerCase(),
                )),
          )
          .toList();
      final featured = list.isEmpty
          ? null
          : list.firstWhere(
              (d) => d.asset == 'attabad',
              orElse: () => list.first,
            );
      return PageBody(
        onRefresh: () async {
          await Future<void>.delayed(const Duration(milliseconds: 280));
          if (mounted) {
            widget.store.refresh();
          }
        },
        children: [
          const PageIntro(
            'Explore somewhere new',
            'Discover Pakistan, from mountains to city escapes.',
          ),
          TextField(
            controller: controller,
            onChanged: (v) => setState(() => query = v),
            decoration: InputDecoration(
              hintText: 'Search a destination',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() {
                        query = '';
                        controller.clear();
                      }),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 13),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in [
                  'All',
                  'Mountains',
                  'Lakes',
                  'Cities',
                  'Culture',
                  'Saved',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        switch (f) {
                          'Mountains' => Icons.terrain,
                          'Lakes' => Icons.water,
                          'Cities' => Icons.location_city,
                          'Culture' => Icons.account_balance,
                          'Saved' => Icons.favorite_border,
                          _ => Icons.explore_outlined,
                        },
                        size: 15,
                        color: filter == f
                            ? Theme.of(context).colorScheme.onPrimary
                            : Palette.accent(context),
                      ),
                      label: Text(
                        f,
                        style: TextStyle(
                          color: filter == f
                              ? Theme.of(context).colorScheme.onPrimary
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      selected: filter == f,
                      showCheckmark: false,

                      onSelected: (_) => setState(() => filter = f),
                    ),
                  ),
              ],
            ),
          ),
          SectionTitle(
            query.isEmpty ? 'Discover Pakistan' : 'Search results',
            action: 'Map',
            onTap: () => openPage(
              context,
              MapScreen(
                destination: list.isEmpty ? destinations.first : list.first,
                store: widget.store,
              ),
            ),
          ),
          if (list.isEmpty)
            EmptyState(
              Icons.search_off,
              'No places found',
              'Try a different search or category.',
              action: 'Clear filters',
              onAction: () => setState(() {
                query = '';
                filter = 'All';
                controller.clear();
              }),
            ),
          if (list.isNotEmpty) ...[
            if (query.isEmpty && filter == 'All') ...[
              DestinationCard(destination: featured!, store: widget.store),
              const SectionTitle('Popular destinations'),
            ],
            LayoutBuilder(
              builder: (context, c) {
                final items = query.isEmpty && filter == 'All'
                    ? list.where((d) => d != featured).toList()
                    : list;
                final width = c.maxWidth >= 290
                    ? (c.maxWidth - 10) / 2
                    : c.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final d in items)
                      SizedBox(
                        width: width,
                        height:
                            194 +
                            (MediaQuery.textScalerOf(context).scale(14) - 14)
                                    .clamp(0.0, 50.0)
                                    .toDouble() *
                                3,
                        child: DestinationCard(
                          destination: d,
                          store: widget.store,
                          compact: true,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
          ],
          DemoNote(
            widget.store.isDemo
                ? 'Explore the curated catalogue in offline demo mode. Map backgrounds and weather in this mode are labelled previews.'
                : 'Explore our curated Pakistan catalogue. The map uses OpenStreetMap, with current weather and forecasts from Open-Meteo.',
          ),
        ],
      );
    },
  );
}

class DestinationCard extends StatelessWidget {
  const DestinationCard({
    super.key,
    required this.destination,
    required this.store,
    this.compact = false,
  });
  final Destination destination;
  final DemoStore store;
  final bool compact;
  String get tag =>
      'destination-${destination.name}-${compact ? 'compact' : 'full'}';
  @override
  Widget build(BuildContext context) => GestureDetector(
    onDoubleTap: () {
      store.toggleFavorite(destination);
      toast(
        context,
        store.favorites.contains(destination.name)
            ? 'Saved to your wishlist'
            : 'Removed from wishlist',
      );
    },
    child: Material(
      color: Palette.surface(context),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPage(
          context,
          DestinationDetails(
            store: store,
            destination: destination,
            heroTag: tag,
          ),
        ),
        onLongPress: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(destination.name),
                  subtitle: Text(destination.region),
                ),
                ListTile(
                  leading: const Icon(Icons.favorite_border),
                  title: Text(
                    store.favorites.contains(destination.name)
                        ? 'Remove from saved'
                        : 'Save destination',
                  ),
                  onTap: () {
                    store.toggleFavorite(destination);
                    Navigator.pop(c);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: const Text('View map'),
                  onTap: () {
                    Navigator.pop(c);
                    openPage(
                      context,
                      MapScreen(destination: destination, store: store),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Hero(
                  tag: tag,
                  child: DestinationArt(
                    destination: destination,
                    store: store,
                    height: compact ? 126 : 205,
                  ),
                ),
                if (!compact)
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xD0103328)],
                          stops: [.35, 1],
                        ),
                      ),
                    ),
                  ),
                if (!compact)
                  Positioned(
                    left: 15,
                    right: 48,
                    bottom: 14,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          destination.name,
                          style: editorialTitle(
                            context,
                            size: 28,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          destination.region,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                if (!compact)
                  Positioned(
                    right: 10,
                    bottom: 13,
                    child: Container(
                      width: 33,
                      height: 33,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_forward,
                        color: Palette.deep,
                        size: 19,
                      ),
                    ),
                  ),
                Positioned(
                  top: 9,
                  right: 9,
                  child: Material(
                    color: const Color(0xEFFFFFFF),
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: store.favorites.contains(destination.name)
                          ? 'Remove saved destination'
                          : 'Save destination',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => store.toggleFavorite(destination),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, a) =>
                            ScaleTransition(scale: a, child: child),
                        child: Icon(
                          store.favorites.contains(destination.name)
                              ? Icons.favorite
                              : Icons.favorite_border,
                          key: ValueKey(
                            store.favorites.contains(destination.name),
                          ),
                          color: store.favorites.contains(destination.name)
                              ? Palette.red
                              : Palette.deep,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!compact)
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Pill(
                      destination.category,
                      color: Colors.white,
                      icon: Icons.terrain,
                    ),
                  ),
              ],
            ),
            if (compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            destination.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 15 : 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.4,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            destination.region.split(',').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Palette.subtle(context),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!compact)
                      Icon(
                        Icons.arrow_outward_rounded,
                        color: Palette.accent(context),
                        size: 23,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class DestinationDetails extends StatelessWidget {
  const DestinationDetails({
    super.key,
    required this.store,
    required this.destination,
    this.heroTag,
  });
  final String? heroTag;
  final DemoStore store;
  final Destination destination;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 265,
            backgroundColor: Palette.deep,
            foregroundColor: Colors.white,
            systemOverlayStyle: tripSystemBars(
              dark: Theme.of(context).brightness == Brightness.dark,
              photoHeader: true,
            ),
            title: Text(
              destination.name,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Save destination',
                onPressed: () => store.toggleFavorite(destination),
                icon: Icon(
                  store.favorites.contains(destination.name)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: Colors.white,
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (heroTag == null)
                    DestinationArt(
                      destination: destination,
                      store: store,
                      height: 265,
                    )
                  else
                    Hero(
                      tag: heroTag!,
                      child: DestinationArt(
                        destination: destination,
                        store: store,
                        height: 265,
                      ),
                    ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xA010281F),
                          Colors.transparent,
                          Color(0x6610281F),
                        ],
                        stops: [0, .45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageIntro(destination.name, destination.region),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Pill(destination.category, icon: Icons.terrain),
                      const Pill(
                        'Explore Pakistan',
                        icon: Icons.explore_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    destination.description,
                    style: const TextStyle(height: 1.6, fontSize: 15),
                  ),
                  if (destination.credit?.contains('User-supplied') ?? false)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Supplied photograph; source and exact location to be confirmed.',
                        style: TextStyle(
                          fontSize: 10,
                          color: Palette.subtle(context),
                        ),
                      ),
                    ),
                  const SectionTitle('Before you go'),
                  ScenicWeather(
                    destination: destination,
                    store: store,
                    onTap: () => openPage(
                      context,
                      WeatherScreen(
                        destination: destination,
                        demo: store.isDemo,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (store.isDemo) const ForecastStrip(),
                  const SizedBox(height: 10),
                  InfoRow(
                    icon: Icons.map_outlined,
                    title: 'View destination map',
                    subtitle: 'Pin location and preview saved places',
                    onTap: () => openPage(
                      context,
                      MapScreen(destination: destination, store: store),
                    ),
                  ),
                  NearbyGallery(
                    store: store,
                    destination: destination,
                    onSelect: (d) => openPage(
                      context,
                      DestinationDetails(store: store, destination: d),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => planAtPlace(context, store, destination),
                    icon: const Icon(Icons.add_location_alt_outlined),
                    label: const Text('Plan a new trip'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => openPage(
                    context,
                    MapScreen(destination: destination, store: store),
                  ),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Map'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: () => savePlace(context, store, destination),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save to Trip'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ForecastStrip extends StatelessWidget {
  const ForecastStrip({super.key});
  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '5-day preview • sample data',
          style: TextStyle(
            fontSize: 11,
            color: Palette.subtle(context),
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (int i = 0; i < 5; i++)
              Expanded(
                child: Column(
                  children: [
                    Text(
                      i == 0
                          ? 'Today'
                          : shortDate(DateTime.now().add(Duration(days: i))),
                      style: const TextStyle(fontSize: 10),
                    ),
                    const SizedBox(height: 5),
                    Icon(
                      [
                        Icons.cloud_outlined,
                        Icons.wb_sunny_outlined,
                        Icons.water_drop_outlined,
                        Icons.ac_unit,
                        Icons.cloud_outlined,
                      ][i],
                      color: i == 1 ? Palette.gold : Palette.accent(context),
                      size: 22,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${[10, 12, 7, 4, 6][i]}°',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${[2, 3, 1, -2, 0][i]}°',
                      style: TextStyle(
                        fontSize: 10,
                        color: Palette.subtle(context),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class WeatherCard extends StatelessWidget {
  const WeatherCard({
    super.key,
    required this.destination,
    required this.onTap,
    this.demo = false,
  });
  final Destination destination;
  final VoidCallback onTap;
  final bool demo;
  @override
  Widget build(BuildContext context) => demo
      ? Panel(
          onTap: onTap,
          color: Palette.pale,
          child: Row(
            children: [
              Icon(
                Icons.wb_cloudy_outlined,
                size: 43,
                color: Palette.accent(context),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${destination.name} weather',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Sample forecast • 8°C · Partly cloudy',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: Palette.accent(context)),
            ],
          ),
        )
      : LiveScenicWeather(destination: destination, onTap: onTap);
}

class WeatherScreen extends StatelessWidget {
  const WeatherScreen({
    super.key,
    required this.destination,
    this.demo = false,
    this.service,
  });
  final Destination destination;
  final bool demo;
  final WeatherService? service;
  @override
  Widget build(BuildContext context) => demo
      ? _DemoWeatherScreen(destination: destination)
      : LiveWeatherScreen(destination: destination, service: service);
}

class _DemoWeatherScreen extends StatelessWidget {
  const _DemoWeatherScreen({required this.destination});
  final Destination destination;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Weather forecast')),
    body: PageBody(
      children: [
        PageIntro(destination.name, 'Plan with the weather in mind.'),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [Palette.deep, Palette.teal],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Pill(
                'SAMPLE DATA',
                color: Color(0xFF355D61),
                foreground: Colors.white,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '8°C',
                          style: TextStyle(
                            fontSize: 54,
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -3,
                          ),
                        ),
                        Text(
                          'Partly cloudy',
                          style: TextStyle(color: Colors.white, fontSize: 15),
                        ),
                        Text(
                          'Feels like 5°C',
                          style: TextStyle(
                            color: Color(0xFFB8DCD5),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.cloud_outlined,
                    size: 82,
                    color: Colors.white.withValues(alpha: .9),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'High 10°  ·  Low 2°  ·  Wind 12 km/h',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
        const ForecastStrip(),
        const SectionTitle('7-day outlook'),
        Panel(
          child: Column(
            children: [
              for (var i = 0; i < 7; i++) ...[
                Row(
                  children: [
                    SizedBox(
                      width: 65,
                      child: Text(
                        shortDate(DateTime.now().add(Duration(days: i))),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(
                      [
                        Icons.cloud_outlined,
                        Icons.wb_sunny_outlined,
                        Icons.water_drop_outlined,
                        Icons.ac_unit,
                        Icons.cloud_outlined,
                        Icons.wb_sunny_outlined,
                        Icons.cloud_outlined,
                      ][i],
                      color: i == 1 || i == 5
                          ? Palette.gold
                          : Palette.accent(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        [
                          'Cloudy',
                          'Sunny',
                          'Rain',
                          'Snow',
                          'Cloudy',
                          'Sunny',
                          'Cloudy',
                        ][i],
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Text(
                      '${[10, 12, 7, 4, 6, 9, 8][i]}° / ${[2, 3, 1, -2, 0, 1, 0][i]}°',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                if (i < 6) const Divider(height: 22),
              ],
            ],
          ),
        ),
        const SectionTitle('Travel preparation'),
        const InfoRow(
          icon: Icons.backpack_outlined,
          title: 'Pack for cooler conditions',
          subtitle:
              'Illustrative preparation tip based on the sample forecast.',
        ),
        const SizedBox(height: 13),
        const DemoNote(
          'This is an offline demo forecast. Sign in to see current destination weather from Open-Meteo. Do not use these sample values for travel decisions.',
        ),
      ],
    ),
  );
}

Future<void> planAtPlace(
  BuildContext context,
  DemoStore store,
  Destination place,
) async {
  final trip = await openPage<Trip>(
    context,
    TripForm(store: store, destination: place),
  );
  if (trip != null && context.mounted) {
    await openPage(context, TripWorkspace(store: store, trip: trip));
  }
}

/// Choose an existing trip, date and time. No invitation, network or routing call.
Future<void> savePlace(
  BuildContext context,
  DemoStore store,
  Destination place, {
  Trip? preferred,
}) async {
  final options = store.trips.where((t) => t.status != 'Completed').toList();
  if (options.isEmpty) {
    final create = await confirm(
      context,
      'No active trip',
      'Create a trip for ${place.name} first?',
    );
    if (create && context.mounted) await planAtPlace(context, store, place);
    return;
  }
  Trip chosen = options.contains(preferred) ? preferred! : options.first;
  DateTime day = dayOnly(chosen.start);
  TimeOfDay time = const TimeOfDay(hour: 10, minute: 0);
  String? saveError;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, update) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageIntro('Save to Trip', place.name),
              DropdownButtonFormField<Trip>(
                key: const ValueKey('save_place_trip'),
                initialValue: chosen,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Existing trip'),
                items: [
                  for (final t in options)
                    DropdownMenuItem(
                      value: t,
                      child: Text(t.title, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (t) {
                  if (t != null) {
                    update(() {
                      chosen = t;
                      day = dayOnly(t.start);
                      saveError = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              DateField(
                label: 'Visit date',
                value: day,
                first: dayOnly(chosen.start),
                last: dayOnly(chosen.end),
                onChanged: (d) => update(() {
                  day = d;
                  saveError = null;
                }),
              ),
              const SizedBox(height: 8),
              TimeField(value: time, onChanged: (t) => update(() => time = t)),
              if (saveError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    saveError!,
                    style: TextStyle(color: Theme.of(sheet).colorScheme.error),
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const ValueKey('save_place_confirm'),
                onPressed: () {
                  final when = DateTime(
                    day.year,
                    day.month,
                    day.day,
                    time.hour,
                    time.minute,
                  );
                  if (store.addAttraction(chosen, place, when)) {
                    Navigator.pop(sheet, true);
                  } else {
                    update(
                      () => saveError =
                          'Already planned on this date, or trip unavailable.',
                    );
                  }
                },
                icon: const Icon(Icons.check),
                label: const Text('Add to itinerary'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet, false),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (saved == true && context.mounted) {
    toast(context, '${place.name} added to ${chosen.title}.');
  }
}

class NearbyGallery extends StatelessWidget {
  const NearbyGallery({
    super.key,
    required this.store,
    required this.destination,
    required this.onSelect,
  });
  final DemoStore store;
  final Destination destination;
  final ValueChanged<Destination> onSelect;
  @override
  Widget build(BuildContext context) {
    final near = nearbyPlaces(
      destination,
      destinations,
      hidden: store.hiddenDestinations,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Nearby places',
          action: near.isEmpty ? null : 'View all',
          onTap: () => openPage(
            context,
            NearbyScreen(store: store, destination: destination),
          ),
        ),
        Text(
          'Within 65 km • straight-line distance',
          style: TextStyle(fontSize: 11, color: Palette.subtle(context)),
        ),
        const SizedBox(height: 9),
        if (near.isEmpty)
          const EmptyState(
            Icons.explore_outlined,
            'No nearby places yet',
            'Try another destination or expand the catalogue.',
          )
        else
          SizedBox(
            height:
                142 +
                (MediaQuery.textScalerOf(context).scale(14) - 14)
                        .clamp(0.0, 50.0)
                        .toDouble() *
                    2,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: near.length,
              separatorBuilder: (c, i) => const SizedBox(width: 9),
              itemBuilder: (c, i) {
                final place = near[i];
                return SizedBox(
                  width: 116,
                  child: Panel(
                    onTap: () => onSelect(place.destination),
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DestinationArt(
                          destination: place.destination,
                          store: store,
                          height: 75,
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                place.destination.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                place.distance,
                                style: TextStyle(
                                  color: Palette.subtle(context),
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class NearbyScreen extends StatelessWidget {
  const NearbyScreen({
    super.key,
    required this.store,
    required this.destination,
  });
  final DemoStore store;
  final Destination destination;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Nearby places')),
      body: PageBody(
        children: [
          PageIntro(
            'Around ${destination.name}',
            'Approximate straight-line distances • within 65 km',
          ),
          for (final p in nearbyPlaces(
            destination,
            destinations,
            hidden: store.hiddenDestinations,
          )) ...[
            InfoRow(
              icon: Icons.place_outlined,
              title: p.destination.name,
              subtitle: '${p.distance} • ${p.destination.region}',
              onTap: () => openPage(
                context,
                DestinationDetails(store: store, destination: p.destination),
              ),
              trailing: IconButton(
                tooltip: 'Save ${p.destination.name} to trip',
                onPressed: () => savePlace(context, store, p.destination),
                icon: const Icon(Icons.bookmark_add_outlined),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (nearbyPlaces(
            destination,
            destinations,
            hidden: store.hiddenDestinations,
          ).isEmpty)
            const EmptyState(
              Icons.place_outlined,
              'No places nearby',
              'No other catalogue entries within this radius.',
            ),
        ],
      ),
    ),
  );
}

class MapScreen extends StatelessWidget {
  const MapScreen({
    super.key,
    required this.destination,
    this.trip,
    this.store,
  });
  final Destination destination;
  final Trip? trip;
  final DemoStore? store;
  @override
  Widget build(BuildContext context) => store?.isDemo == true
      ? _OfflineMapScreen(destination: destination, trip: trip, store: store)
      : LiveMapScreen(
          destination: destination,
          trip: trip,
          store: store,
          onSave: store == null
              ? null
              : (place) => savePlace(context, store!, place, preferred: trip),
          onPlan: store == null
              ? null
              : (place) => planAtPlace(context, store!, place),
        );
}

class _OfflineMapScreen extends StatefulWidget {
  const _OfflineMapScreen({required this.destination, this.trip, this.store});
  final Destination destination;
  final Trip? trip;
  final DemoStore? store;
  @override
  State<_OfflineMapScreen> createState() => _OfflineMapScreenState();
}

class _OfflineMapScreenState extends State<_OfflineMapScreen> {
  late Destination selected;
  final transform = TransformationController();
  ScrollController? detailsScroll;
  @override
  void initState() {
    super.initState();
    selected = widget.destination;
  }

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  void reset() => transform.value = (transform.value.clone()..setIdentity());
  void select(Destination d) {
    setState(() => selected = d);
    reset();
    if (detailsScroll?.hasClients ?? false) {
      detailsScroll!.jumpTo(0);
    }
  }

  void zoom(double multiplier, Offset center) {
    final next = (transform.value.getMaxScaleOnAxis() * multiplier)
        .clamp(1.0, 3.0)
        .toDouble();
    final scene = transform.toScene(center);
    transform.value = transform.value.clone()
      ..setIdentity()
      ..setEntry(0, 0, next)
      ..setEntry(1, 1, next)
      ..setEntry(0, 3, center.dx - scene.dx * next)
      ..setEntry(1, 3, center.dy - scene.dy * next);
  }

  Future<void> copyLink() async {
    await Clipboard.setData(
      ClipboardData(
        text:
            'https://www.google.com/maps/search/?api=1&query=${selected.lat},${selected.lng}',
      ),
    );
    if (mounted) toast(context, 'Google Maps link copied.');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final nearby = nearbyPlaces(
      selected,
      destinations,
      hidden: store?.hiddenDestinations ?? const <String>{},
    );
    final points = [selected, ...nearby.map((p) => p.destination)];
    final positions = plotPositions(selected, points.skip(1));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore the map'),
        actions: [
          IconButton(
            tooltip: 'Copy Google Maps link',
            onPressed: copyLink,
            icon: const Icon(Icons.link),
          ),
        ],
      ),
      bottomNavigationBar: store == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 9),
                child: FilledButton.icon(
                  key: const ValueKey('map_save'),
                  onPressed: () => savePlace(
                    context,
                    store,
                    selected,
                    preferred: widget.trip,
                  ),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save to Trip'),
                ),
              ),
            ),
      body: LayoutBuilder(
        builder: (context, box) {
          final mapHeight = box.maxHeight * .58;
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _CoordinateBackdrop(dark: dark)),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: mapHeight,
                child: InteractiveViewer(
                  transformationController: transform,
                  minScale: 1,
                  maxScale: 3,
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final span = math.max(
                        24.0,
                        math.min(c.maxWidth - 76, c.maxHeight * .67 - 40),
                      );
                      final origin = Offset(
                        c.maxWidth * .46,
                        c.maxHeight * .43,
                      );
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(painter: _CoordinateBackdrop(dark: dark)),
                          for (var i = points.length - 1; i >= 0; i--)
                            Positioned(
                              left:
                                  origin.dx +
                                  (positions[points[i].asset]!.x - .5) * span -
                                  (i == 0 ? 18 : 14),
                              top:
                                  origin.dy +
                                  (positions[points[i].asset]!.y - .5) * span -
                                  (i == 0 ? 18 : 14),
                              child: Semantics(
                                label: 'Map pin: ${points[i].name}',
                                button: true,
                                child: Tooltip(
                                  message: points[i].name,
                                  child: GestureDetector(
                                    key: ValueKey('pin-${points[i].asset}'),
                                    onTap: () => select(points[i]),
                                    child: Container(
                                      width: i == 0 ? 36 : 28,
                                      height: i == 0 ? 36 : 28,
                                      decoration: BoxDecoration(
                                        color: i == 0
                                            ? Palette.deep
                                            : Palette.surface(context),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: i == 0
                                              ? Colors.white
                                              : Palette.accent(context),
                                          width: 1.8,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: .15,
                                            ),
                                            blurRadius: 5,
                                          ),
                                        ],
                                      ),
                                      alignment: Alignment.center,
                                      child: i == 0
                                          ? const Icon(
                                              Icons.location_on,
                                              color: Colors.white,
                                              size: 23,
                                            )
                                          : Text(
                                              '$i',
                                              style: TextStyle(
                                                color: Palette.accent(context),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 67,
                top: 8,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Palette.surface(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OFFLINE COORDINATE MAP',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .5,
                            color: Palette.accent(context),
                          ),
                        ),
                        Text(
                          '${selected.name} • N ↑',
                          style: TextStyle(
                            color: Palette.subtle(context),
                            fontSize: 11,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Illustrative background',
                          style: TextStyle(
                            fontSize: 9,
                            color: Palette.subtle(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 10,
                child: Material(
                  color: Palette.surface(context),
                  borderRadius: BorderRadius.circular(15),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Reset map',
                        visualDensity: VisualDensity.compact,
                        onPressed: reset,
                        icon: const Icon(Icons.my_location, size: 19),
                      ),
                      IconButton(
                        tooltip: 'Zoom in',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => zoom(
                          1.25,
                          Offset(box.maxWidth * .46, mapHeight * .43),
                        ),
                        icon: const Icon(Icons.add, size: 21),
                      ),
                      IconButton(
                        tooltip: 'Zoom out',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => zoom(
                          .8,
                          Offset(box.maxWidth * .46, mapHeight * .43),
                        ),
                        icon: const Icon(Icons.remove, size: 21),
                      ),
                    ],
                  ),
                ),
              ),
              DraggableScrollableSheet(
                initialChildSize: .55,
                minChildSize: .34,
                maxChildSize: .96,
                builder: (context, controller) {
                  detailsScroll = controller;
                  return Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .14),
                          blurRadius: 15,
                        ),
                      ],
                    ),
                    child: ListView(
                      controller: controller,
                      padding: const EdgeInsets.fromLTRB(15, 10, 15, 20),
                      children: [
                        Center(
                          child: Container(
                            width: 34,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Palette.subtle(context),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                selected.name,
                                style: editorialTitle(context, size: 26),
                              ),
                            ),
                            if (store != null)
                              IconButton(
                                tooltip: 'Save destination',
                                onPressed: () {
                                  store.toggleFavorite(selected);
                                  setState(() {});
                                },
                                icon: Icon(
                                  store.favorites.contains(selected.name)
                                      ? Icons.bookmark
                                      : Icons.bookmark_border,
                                ),
                              ),
                          ],
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.place_outlined,
                              color: Palette.accent(context),
                              size: 16,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                selected.region,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Palette.subtle(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (store != null &&
                            installedPhotoAssets.contains(selected.asset))
                          ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: DestinationArt(
                              destination: selected,
                              store: store,
                              height: 88,
                            ),
                          ),
                        const SizedBox(height: 7),
                        Text(
                          selected.description,
                          style: const TextStyle(fontSize: 12, height: 1.4),
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => openPage(
                            context,
                            WeatherScreen(destination: selected, demo: true),
                          ),
                          child: const ForecastStrip(),
                        ),
                        if (store != null)
                          NearbyGallery(
                            store: store,
                            destination: selected,
                            onSelect: select,
                          ),
                        if (nearby.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Map pins • tap to explore',
                            style: TextStyle(
                              color: Palette.subtle(context),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            children: [
                              for (var i = 0; i < nearby.length; i++)
                                ActionChip(
                                  label: Text(
                                    '${i + 1} • ${nearby[i].destination.name}',
                                  ),
                                  onPressed: () =>
                                      select(nearby[i].destination),
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 9),
                        DropdownButtonFormField<Destination>(
                          key: ValueKey(selected.asset),
                          initialValue: selected,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Choose another destination',
                          ),
                          items: [
                            for (final d in destinations.where(
                              (d) =>
                                  d == selected ||
                                  !(store?.hiddenDestinations.contains(
                                        d.name,
                                      ) ??
                                      false),
                            ))
                              DropdownMenuItem(
                                value: d,
                                child: Text(
                                  d.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) select(v);
                          },
                        ),
                        if (store != null)
                          TextButton.icon(
                            onPressed: () =>
                                planAtPlace(context, store, selected),
                            icon: const Icon(Icons.add),
                            label: const Text('Plan a new trip'),
                          ),
                        OutlinedButton.icon(
                          onPressed: copyLink,
                          icon: const Icon(Icons.link),
                          label: const Text('Copy Google Maps link'),
                        ),
                        if (widget.trip != null) ...[
                          const SectionTitle('Planned stops'),
                          for (final a in widget.trip!.activities) ...[
                            InfoRow(
                              icon: Icons.place_outlined,
                              title: a.place,
                              subtitle: '${a.title} • ${shortDate(a.date)}',
                            ),
                            const SizedBox(height: 6),
                          ],
                        ],
                        const SizedBox(height: 10),
                        const DemoNote(
                          'Offline coordinate diagram. Background contours are decorative, not real terrain; no roads or routing are shown. Distances are straight-line estimates. Weather is sample data.',
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Organic decorative background behind actual coordinate-derived pins.
/// Contour shapes intentionally do not depict geographic features.
class _CoordinateBackdrop extends CustomPainter {
  const _CoordinateBackdrop({required this.dark});
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [const Color(0xFF2E4738), const Color(0xFF172D22)]
              : [const Color(0xFFE8EAD7), const Color(0xFFC3D6B5)],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipRect(rect);
    for (var i = 0; i < 7; i++) {
      final t = i / 7.0;
      final y = size.height * (.12 + t * .92);
      final path = Path()
        ..moveTo(-12, y)
        ..cubicTo(
          size.width * .12,
          y - size.height * .28,
          size.width * .27,
          y + size.height * .19,
          size.width * .47,
          y - size.height * .08,
        )
        ..cubicTo(
          size.width * .71,
          y - size.height * .36,
          size.width * .80,
          y + size.height * .22,
          size.width + 12,
          y - size.height * .12,
        );
      canvas.drawPath(
        path,
        Paint()
          ..color = (dark ? const Color(0xFF9DCAA3) : const Color(0xFF63896B))
              .withValues(alpha: .14)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CoordinateBackdrop oldDelegate) =>
      dark != oldDelegate.dark;
}

class ScenicWeather extends StatelessWidget {
  const ScenicWeather({
    super.key,
    required this.store,
    required this.destination,
    required this.onTap,
  });
  final DemoStore store;
  final Destination destination;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => store.isDemo
      ? Panel(
          padding: EdgeInsets.zero,
          onTap: onTap,
          child: ForestBanner(
            padding: const EdgeInsets.all(13),
            child: Row(
              children: [
                const Icon(
                  Icons.wb_cloudy_outlined,
                  color: Color(0xFFF2D69C),
                  size: 34,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '8°C',
                        style: TextStyle(
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        destination.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 7),
                const Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Partly cloudy',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'H: 10°  L: 2°',
                        style: TextStyle(color: Colors.white, fontSize: 11),
                      ),
                      Text(
                        'Sample forecast',
                        style: TextStyle(
                          color: Color(0xFFE0E9D8),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        )
      : LiveScenicWeather(destination: destination, onTap: onTap);
}
