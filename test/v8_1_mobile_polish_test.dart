import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/screens/explore.dart';
import 'package:tripmate/screens/live_map_weather.dart';
import 'package:tripmate/services/weather_service.dart';
import 'package:tripmate/theme/app_theme.dart';

import 'v8_weather_map_test.dart' show weatherFixture;

void main() {
  test('System bars contrast with both themes and scenic headers', () {
    final light = tripSystemBars(dark: false);
    final dark = tripSystemBars(dark: true);
    final photo = tripSystemBars(dark: false, photoHeader: true);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarColor, Palette.background);
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarColor, Palette.night);
    expect(photo.statusBarIconBrightness, Brightness.light);
    expect(photo.systemNavigationBarIconBrightness, Brightness.dark);
    expect(tripTheme().appBarTheme.systemOverlayStyle, light);
    expect(tripTheme(dark: true).appBarTheme.systemOverlayStyle, dark);
  });

  testWidgets('Scenic destination overrides only the status icon colour', (
    tester,
  ) async {
    final store = DemoStore();
    addTearDown(store.dispose);
    final destination = destinations.firstWhere((d) => d.asset == 'attabad');
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        builder: (_, child) => TripSystemBars(child: child!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => DestinationDetails(
                    store: store,
                    destination: destination,
                  ),
                ),
              ),
              child: const Text('Open destination'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open destination'));
    await tester.pumpAndSettle();
    final header = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
    expect(
      header.systemOverlayStyle?.statusBarIconBrightness,
      Brightness.light,
    );
    expect(
      header.systemOverlayStyle?.systemNavigationBarIconBrightness,
      Brightness.dark,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SliverAppBar), findsNothing);
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('Weather summary reads the newer cache when returning', (
    tester,
  ) async {
    var clock = DateTime.utc(2026, 12, 13, 6, 5);
    var requests = 0;
    final cache = MemoryWeatherCache();
    final service = WeatherService(
      client: MockClient((_) async {
        requests++;
        final fixture = weatherFixture();
        final current = fixture['current'] as Map<String, dynamic>;
        current['temperature_2m'] = requests < 3 ? 18.0 : 21.0;
        current['time'] = clock.millisecondsSinceEpoch ~/ 1000;
        return http.Response(jsonEncode(fixture), 200);
      }),
      cache: cache,
      clock: () => clock,
    );
    final destination = destinations.first;
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: LiveScenicWeather(
              destination: destination,
              service: service,
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => LiveWeatherScreen(
                    destination: destination,
                    service: service,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('18°C'), findsOneWidget);
    await tester.tap(find.textContaining('18°C'));
    await tester.pumpAndSettle();
    clock = clock.add(const Duration(minutes: 16));
    await tester.tap(find.byTooltip('Refresh weather'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('21°C'), findsOneWidget);
    expect(requests, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Weather refreshes on foreground resume and after 15 minutes', (
    tester,
  ) async {
    var clock = DateTime.utc(2026, 12, 13, 6, 5);
    var calls = 0;
    final service = WeatherService(
      cache: MemoryWeatherCache(),
      clock: () => clock,
      client: MockClient((_) async {
        calls++;
        final payload = weatherFixture();
        final current = payload['current'] as Map<String, dynamic>;
        current['temperature_2m'] = 17.0 + calls;
        current['time'] = clock.millisecondsSinceEpoch ~/ 1000;
        return http.Response(jsonEncode(payload), 200);
      }),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        theme: tripTheme(),
        home: Scaffold(
          body: LiveScenicWeather(
            destination: destinations.first,
            service: service,
            onTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('18°C'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('19°C'), findsOneWidget);
    clock = clock.add(WeatherService.cacheLifetime);
    await tester.pump(WeatherService.cacheLifetime);
    await tester.pumpAndSettle();
    expect(calls, 3);
    expect(find.textContaining('20°C'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
