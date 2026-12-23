import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../services/location_service.dart';
import '../services/weather_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/nearby.dart';
import '../widgets/common.dart';

IconData weatherIcon(int code) => switch (code) {
  0 || 1 => Icons.wb_sunny_outlined,
  2 => Icons.wb_cloudy_outlined,
  45 || 48 => Icons.foggy,
  71 || 73 || 75 || 77 || 85 || 86 => Icons.ac_unit,
  95 || 96 || 99 => Icons.thunderstorm_outlined,
  51 ||
  53 ||
  55 ||
  56 ||
  57 ||
  61 ||
  63 ||
  65 ||
  66 ||
  67 ||
  80 ||
  81 ||
  82 => Icons.water_drop_outlined,
  _ => Icons.cloud_outlined,
};

String _weatherTime(DateTime time) =>
    '${shortDate(time)} · ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

Future<void> _openLink(BuildContext context, Uri uri) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    /* Show a useful recovery action instead of an uncaught plugin error. */
  }
  if (context.mounted) {
    toast(context, 'The link could not be opened. Please try again.');
  }
}

class WeatherAttribution extends StatelessWidget {
  const WeatherAttribution({super.key});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: () => _openLink(context, Uri.parse('https://open-meteo.com/')),
      icon: const Icon(Icons.open_in_new, size: 14),
      label: const Text(
        'Weather: Open-Meteo · CC BY 4.0',
        style: TextStyle(fontSize: 11),
      ),
    ),
  );
}

class LiveWeatherScreen extends StatefulWidget {
  const LiveWeatherScreen({super.key, required this.destination, this.service});
  final Destination destination;
  final WeatherService? service;
  @override
  State<LiveWeatherScreen> createState() => _LiveWeatherScreenState();
}

class _LiveWeatherScreenState extends State<LiveWeatherScreen>
    with WidgetsBindingObserver {
  Timer? _refreshTimer;
  bool _active = true;
  bool get _foreground {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  WeatherResult? result;
  String? error;
  bool loading = true;
  int _request = 0;
  WeatherService get service => widget.service ?? WeatherService.shared;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(force: true);
    _refreshTimer = Timer.periodic(WeatherService.cacheLifetime, (_) {
      if (_active && _foreground && !loading) _load(force: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasActive = _active;
    _active =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    if (_active && !wasActive && !loading) _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active && !loading) {
      _load(force: true);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LiveWeatherScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination != widget.destination ||
        oldWidget.service != widget.service) {
      result = null;
      _load(force: true);
    }
  }

  Future<void> _load({bool force = false}) async {
    final request = ++_request;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final next = await service.fetch(
        widget.destination.lat,
        widget.destination.lng,
        forceRefresh: force,
      );
      if (mounted && request == _request) setState(() => result = next);
    } catch (failure) {
      if (mounted && request == _request) {
        setState(() {
          result = null;
          error = failure is WeatherFailure
              ? failure.message
              : 'Weather could not be loaded. Please retry.';
        });
      }
    } finally {
      if (mounted && request == _request) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final weather = result?.weather;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Weather forecast'),
        actions: [
          IconButton(
            tooltip: 'Refresh weather',
            onPressed: loading ? null : () => _load(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: PageBody(
        onRefresh: () => _load(force: true),
        children: [
          PageIntro(
            widget.destination.name,
            'Current conditions and the next five days.',
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: LinearProgressIndicator(),
            ),
          if (error != null) ...[
            EmptyState(
              Icons.cloud_off_outlined,
              'Weather unavailable',
              error!,
              action: 'Retry',
              onAction: () => _load(force: true),
            ),
            const SizedBox(height: 12),
          ],
          if (weather != null) ...[
            if (result!.isStale)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Showing a saved forecast',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'The latest update could not be reached. Saved ${_weatherTime(weather.localFetchedAt)} (${weather.timezone}).',
                      ),
                      TextButton(
                        onPressed: loading ? null : () => _load(force: true),
                        child: const Text('Try refreshing'),
                      ),
                    ],
                  ),
                ),
              ),
            ForestBanner(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    result!.status,
                    style: const TextStyle(
                      color: Color(0xFFE0E9D8),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 20,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${weather.temperature.round()}°C',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 49,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Icon(
                        weatherIcon(weather.code),
                        color: const Color(0xFFF2D69C),
                        size: 50,
                      ),
                    ],
                  ),
                  Text(
                    weather.condition,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Feels like ${weather.feelsLike.round()}°C',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(height: 15),
                  Wrap(
                    spacing: 20,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Wind ${weather.windKmh.round()} km/h',
                        style: const TextStyle(color: Colors.white),
                      ),
                      Text(
                        'Humidity ${weather.humidity.round()}%',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Conditions: ${_weatherTime(weather.localObservation)}',
                    style: const TextStyle(
                      color: Color(0xFFE0E9D8),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    'Fetched: ${_weatherTime(weather.localFetchedAt)}',
                    style: const TextStyle(
                      color: Color(0xFFE0E9D8),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    'Times at destination · ${weather.timezone}',
                    style: const TextStyle(
                      color: Color(0xFFE0E9D8),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Five-day forecast'),
            Panel(
              child: Column(
                children: [
                  for (var i = 0; i < weather.days.length; i++) ...[
                    _ForecastRow(day: weather.days[i]),
                    if (i < weather.days.length - 1) const Divider(height: 22),
                  ],
                ],
              ),
            ),
            const SectionTitle('What to pack'),
            InfoRow(
              icon: Icons.backpack_outlined,
              title: 'Suggestions from this forecast',
              subtitle: weather.packingAdvice,
            ),
            const SizedBox(height: 10),
            Text(
              'Forecasts can change. Check local advice before travelling in mountain areas.',
              style: TextStyle(color: Palette.subtle(context), fontSize: 12),
            ),
          ],
          const WeatherAttribution(),
        ],
      ),
    );
  }
}

class _ForecastRow extends StatelessWidget {
  const _ForecastRow({required this.day});
  final ForecastDay day;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(weatherIcon(day.code), color: Palette.accent(context), size: 24),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              shortDate(day.date),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            Text(
              day.condition,
              style: TextStyle(color: Palette.subtle(context), fontSize: 12),
            ),
            Text(
              'Rain chance ${day.rainChance.round()}%',
              style: TextStyle(color: Palette.subtle(context), fontSize: 11),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${day.maximum.round()}°',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          Text(
            '${day.minimum.round()}°',
            style: TextStyle(color: Palette.subtle(context), fontSize: 13),
          ),
        ],
      ),
    ],
  );
}

class LiveScenicWeather extends StatefulWidget {
  const LiveScenicWeather({
    super.key,
    required this.destination,
    required this.onTap,
    this.service,
  });
  final Destination destination;
  final VoidCallback onTap;
  final WeatherService? service;
  @override
  State<LiveScenicWeather> createState() => _LiveScenicWeatherState();
}

class _LiveScenicWeatherState extends State<LiveScenicWeather>
    with WidgetsBindingObserver {
  late Future<WeatherResult> future;
  bool? _routeCurrent;
  Timer? _refreshTimer;

  void _load({bool force = false}) {
    future = (widget.service ?? WeatherService.shared).fetch(
      widget.destination.lat,
      widget.destination.lng,
      forceRefresh: force,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load(force: true);
    _refreshTimer = Timer.periodic(WeatherService.cacheLifetime, (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (_routeCurrent == true &&
          (lifecycle == null || lifecycle == AppLifecycleState.resumed)) {
        setState(() => _load(force: true));
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;
    // Re-read the cache after the user returns from the full forecast.
    // An expired cache triggers a fresh request.
    if (current && _routeCurrent == false) _load();
    _routeCurrent = current;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _routeCurrent == true) {
      setState(() => _load(force: true));
    }
  }

  @override
  void didUpdateWidget(covariant LiveScenicWeather oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.destination != widget.destination ||
        oldWidget.service != widget.service) {
      _load(force: true);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WeatherResult>(
    future: future,
    builder: (context, snapshot) {
      // FutureBuilder retains old data while a new destination loads. Do not
      // put that previous destination's measurements under the new place name.
      final result = snapshot.connectionState == ConnectionState.done
          ? snapshot.data
          : null;
      final weather = result?.weather;
      final title = weather == null
          ? (snapshot.hasError ? 'Weather unavailable' : 'Loading weather…')
          : '${weather.temperature.round()}°C · ${weather.condition}';
      return Panel(
        padding: EdgeInsets.zero,
        onTap: widget.onTap,
        child: ForestBanner(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                weather == null
                    ? Icons.cloud_outlined
                    : weatherIcon(weather.code),
                color: const Color(0xFFF2D69C),
                size: 31,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.destination.name,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Text(
                      result == null
                          ? (snapshot.hasError ? 'Tap to retry' : 'Open-Meteo')
                          : '${result.isStale
                                ? 'Saved · update unavailable'
                                : result.isCached
                                ? 'Recent · Open-Meteo'
                                : 'Live · Open-Meteo'} · Conditions ${weather!.localObservation.hour.toString().padLeft(2, '0')}:${weather.localObservation.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Color(0xFFE0E9D8),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white),
            ],
          ),
        ),
      );
    },
  );
}

/// External routing is explicit. No invented road path or driving distance is drawn.
Uri directionsUri(Destination destination, {Position? origin}) =>
    Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${destination.lat},${destination.lng}',
      if (origin != null) 'origin': '${origin.latitude},${origin.longitude}',
    });

class LiveMapScreen extends StatefulWidget {
  const LiveMapScreen({
    super.key,
    required this.destination,
    this.trip,
    this.store,
    this.onSave,
    this.onPlan,
    this.locationService,
    this.weatherService,
    this.loadTiles = true,
  });
  final Destination destination;
  final Trip? trip;
  final DemoStore? store;
  final ValueChanged<Destination>? onSave, onPlan;
  final LocationService? locationService;
  final WeatherService? weatherService;

  /// Tests can render map geometry without requesting any network tiles.
  final bool loadTiles;
  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  late Destination selected;
  late final LocationService location =
      widget.locationService ?? LocationService();
  final map = MapController();
  final details = ScrollController();
  Position? position;
  LocationFailure? locationError;
  bool locating = false, tileError = false, mapReady = false;
  int tileGeneration = 0;
  @override
  void initState() {
    super.initState();
    selected = widget.destination;
  }

  @override
  void dispose() {
    map.dispose();
    details.dispose();
    super.dispose();
  }

  void _select(Destination destination) {
    setState(() => selected = destination);
    if (mapReady) map.move(LatLng(selected.lat, selected.lng), 11);
    if (details.hasClients) details.jumpTo(0);
  }

  void _zoom(double difference) {
    if (mapReady) {
      map.move(
        map.camera.center,
        (map.camera.zoom + difference).clamp(3.0, 18.0),
      );
    }
  }

  Future<void> _locate({bool recenter = true}) async {
    if (locating) return;
    setState(() {
      locating = true;
      locationError = null;
    });
    try {
      final next = await location.currentPosition();
      if (!mounted) return;
      setState(() => position = next);
      if (mapReady && recenter) {
        map.move(
          LatLng(next.latitude.clamp(-85.05, 85.05), next.longitude),
          13,
        );
      }
    } on LocationFailure catch (failure) {
      if (mounted) setState(() => locationError = failure);
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> _settings() async {
    if (kIsWeb) {
      toast(
        context,
        'Open the site settings beside the browser address bar and allow Location, then retry.',
      );
      return;
    }
    final opened = await location.openSettings(
      locationServices: locationError?.issue == LocationIssue.disabled,
    );
    if (!opened && mounted) {
      toast(
        context,
        'Open your device settings, allow location for TripMate, then retry.',
      );
    }
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(
      ClipboardData(
        text:
            'https://www.google.com/maps/search/?api=1&query=${selected.lat},${selected.lng}',
      ),
    );
    if (mounted) toast(context, 'Map link copied.');
  }

  void _tileFailed() {
    if (tileError || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !tileError) setState(() => tileError = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    if (store == null) return _build(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final store = widget.store;
    if (!validCoordinates(selected.lat, selected.lng)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Explore the map')),
        body: const PageBody(
          children: [
            EmptyState(
              Icons.location_off_outlined,
              'Location unavailable',
              'This saved destination has invalid coordinates. Choose a destination from Explore.',
            ),
          ],
        ),
      );
    }
    // Include the exact saved object first. A cloud trip may contain an older
    // catalogue label, so its dropdown must not rely on reference identity or
    // an exact match with today's bundled metadata.
    final catalogue = <Destination>[
      selected,
      ...destinations.where(
        (d) =>
            d.asset != selected.asset &&
            !(store?.hiddenDestinations.contains(d.name) ?? false),
      ),
    ];
    final nearby = nearbyPlaces(selected, catalogue);
    final actualPosition = position;
    final devicePlace = actualPosition == null
        ? null
        : Destination(
            'Your location',
            'Device GPS',
            'Current location',
            'device_location',
            actualPosition.latitude,
            actualPosition.longitude,
            'Weather at your captured GPS position.',
          );
    final km = actualPosition == null
        ? null
        : Geolocator.distanceBetween(
                actualPosition.latitude,
                actualPosition.longitude,
                selected.lat,
                selected.lng,
              ) /
              1000;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore the map'),
        actions: [
          IconButton(
            tooltip: 'Recenter destination',
            onPressed: () => _select(selected),
            icon: const Icon(Icons.location_searching),
          ),
          IconButton(
            tooltip: 'Refresh map',
            onPressed: () {
              setState(() {
                tileError = false;
                tileGeneration++;
              });
              if (position != null && !locating) _locate(recenter: false);
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Copy Google Maps link',
            onPressed: _copyLink,
            icon: const Icon(Icons.link),
          ),
        ],
      ),
      bottomNavigationBar: widget.onSave == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: FilledButton.icon(
                  key: const ValueKey('map_save'),
                  onPressed: () => widget.onSave!(selected),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save to Trip'),
                ),
              ),
            ),
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            SizedBox(
              height: math.max(145, math.min(330, constraints.maxHeight * .44)),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: map,
                    options: MapOptions(
                      initialCenter: LatLng(selected.lat, selected.lng),
                      initialZoom: 11,
                      minZoom: 3,
                      maxZoom: 18,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onMapReady: () => mapReady = true,
                    ),
                    children: [
                      if (widget.loadTiles)
                        TileLayer(
                          key: ValueKey('tiles-$tileGeneration'),
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.example.tripmate',
                          maxNativeZoom: 19,
                          // Only the visible viewport is requested; the provider honours
                          // HTTP caching headers. There is no bulk/offline download feature.
                          panBuffer: 0,
                          errorTileCallback: (_, _, _) => _tileFailed(),
                        ),
                      MarkerLayer(
                        markers: [
                          for (final destination in catalogue)
                            Marker(
                              point: LatLng(destination.lat, destination.lng),
                              width: 44,
                              height: 48,
                              alignment: Alignment.topCenter,
                              child: Semantics(
                                label: 'Map pin: ${destination.name}',
                                button: true,
                                selected: destination.asset == selected.asset,
                                child: IconButton(
                                  key: ValueKey('pin-${destination.asset}'),
                                  tooltip: destination.name,
                                  onPressed: () => _select(destination),
                                  icon: Icon(
                                    Icons.location_on,
                                    color: destination.asset == selected.asset
                                        ? Palette.red
                                        : Palette.deep,
                                    size: destination.asset == selected.asset
                                        ? 41
                                        : 32,
                                  ),
                                  style: IconButton.styleFrom(
                                    backgroundColor: Colors.white.withValues(
                                      alpha: .91,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (actualPosition != null)
                            Marker(
                              point: LatLng(
                                actualPosition.latitude.clamp(-85.05, 85.05),
                                actualPosition.longitude,
                              ),
                              width: 30,
                              height: 30,
                              child: const Tooltip(
                                message: 'Your location',
                                child: Icon(
                                  Icons.my_location,
                                  color: Color(0xFF1769AA),
                                  size: 28,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    left: 10,
                    right: 62,
                    top: 10,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        color: Palette.surface(context),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          child: Text(
                            widget.loadTiles
                                ? '${selected.name} · OpenStreetMap'
                                : 'Map tiles disabled for preview',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Material(
                      color: Palette.surface(context),
                      borderRadius: BorderRadius.circular(13),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Use my location',
                            onPressed: locating ? null : _locate,
                            visualDensity: VisualDensity.compact,
                            icon: locating
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.my_location, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Zoom in',
                            onPressed: () => _zoom(1),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.add, size: 20),
                          ),
                          IconButton(
                            tooltip: 'Zoom out',
                            onPressed: () => _zoom(-1),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.remove, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Kept outside the scrolling detail panel, fully visible at all times.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: Palette.surface(context),
                      child: InkWell(
                        onTap: () => _openLink(
                          context,
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            '© OpenStreetMap contributors',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 11,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: details,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 22),
                children: [
                  if (tileError) ...[
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Some map tiles could not be loaded.',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Text(
                            'Check your connection. Destination pins remain available.',
                            style: TextStyle(fontSize: 12),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              tileError = false;
                              tileGeneration++;
                            }),
                            child: const Text('Reload map'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (locationError != null) ...[
                    Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            locationError!.message,
                            style: const TextStyle(fontSize: 13),
                          ),
                          Wrap(
                            spacing: 12,
                            children: [
                              TextButton(
                                onPressed: locating ? null : _locate,
                                child: const Text('Retry location'),
                              ),
                              TextButton(
                                onPressed: _settings,
                                child: const Text('Permission settings'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          selected.name,
                          key: const ValueKey('selected_map_destination'),
                          style: editorialTitle(context, size: 26),
                        ),
                      ),
                      if (store != null)
                        IconButton(
                          tooltip: 'Save destination',
                          onPressed: () => store.toggleFavorite(selected),
                          icon: Icon(
                            store.favorites.contains(selected.name)
                                ? Icons.bookmark
                                : Icons.bookmark_border,
                          ),
                        ),
                    ],
                  ),
                  Text(
                    selected.region,
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '${selected.lat.toStringAsFixed(4)}, ${selected.lng.toStringAsFixed(4)}',
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 11,
                    ),
                  ),
                  if (km != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        '${km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km'} from your location · straight line',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (actualPosition != null)
                    Text(
                      '${actualPosition.accuracy.isFinite && actualPosition.accuracy > 0 ? 'Location accuracy ±${actualPosition.accuracy.round()} m' : 'Location accuracy unavailable'} · captured ${_weatherTime(actualPosition.timestamp.toLocal())}',
                      style: TextStyle(
                        color: Palette.subtle(context),
                        fontSize: 10,
                      ),
                    ),
                  const SizedBox(height: 9),
                  OutlinedButton.icon(
                    onPressed: () => _openLink(
                      context,
                      directionsUri(selected, origin: position),
                    ),
                    icon: const Icon(Icons.directions_outlined),
                    label: const Text('Directions in Google Maps'),
                  ),
                  Text(
                    'Road routes open in Google Maps. Nearby distances below are straight-line estimates.',
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 12),
                  LiveScenicWeather(
                    destination: selected,
                    service: widget.weatherService,
                    onTap: () => openPage(
                      context,
                      LiveWeatherScreen(
                        destination: selected,
                        service: widget.weatherService,
                      ),
                    ),
                  ),
                  if (devicePlace != null) ...[
                    const SizedBox(height: 12),
                    const SectionTitle('Weather at your location'),
                    LiveScenicWeather(
                      destination: devicePlace,
                      service: widget.weatherService,
                      onTap: () => openPage(
                        context,
                        LiveWeatherScreen(
                          destination: devicePlace,
                          service: widget.weatherService,
                        ),
                      ),
                    ),
                  ],
                  const SectionTitle('Nearby places'),
                  Text(
                    'Curated attractions within 65 km',
                    style: TextStyle(
                      color: Palette.subtle(context),
                      fontSize: 11,
                    ),
                  ),
                  if (nearby.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No other catalogue destinations within this radius. Choose another destination below.',
                      ),
                    ),
                  for (final place in nearby)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.place_outlined),
                      title: Text(place.destination.name),
                      subtitle: Text(
                        '${place.distance} · ${place.destination.category}',
                      ),
                      onTap: () => _select(place.destination),
                      trailing: const Icon(Icons.chevron_right),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Destination>(
                    key: ValueKey('map_destination_${selected.asset}'),
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Choose a destination',
                    ),
                    items: [
                      for (final destination in catalogue)
                        DropdownMenuItem(
                          value: destination,
                          child: Text(
                            destination.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (next) {
                      if (next != null) _select(next);
                    },
                  ),
                  if (widget.onPlan != null)
                    TextButton.icon(
                      onPressed: () => widget.onPlan!(selected),
                      icon: const Icon(Icons.add),
                      label: const Text('Plan a new trip'),
                    ),
                  if (widget.trip != null &&
                      widget.trip!.activities.isNotEmpty) ...[
                    const SectionTitle('Planned stops'),
                    for (final activity in widget.trip!.activities)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: InfoRow(
                          icon: Icons.place_outlined,
                          title: activity.place,
                          subtitle:
                              '${activity.title} · ${shortDate(activity.date)}',
                        ),
                      ),
                  ],
                  TextButton(
                    onPressed: () => _openLink(
                      context,
                      Uri.parse('https://www.openstreetmap.org/fixthemap'),
                    ),
                    child: const Text('Report an OpenStreetMap issue'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
