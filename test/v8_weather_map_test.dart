import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tripmate/data/demo_store.dart';
import 'package:tripmate/models/travel.dart';
import 'package:tripmate/screens/live_map_weather.dart';
import 'package:tripmate/services/location_service.dart';
import 'package:tripmate/services/weather_service.dart';
import 'package:tripmate/theme/app_theme.dart';

final _now = DateTime.utc(2026, 12, 13, 6, 5);
final _hunza = destinations.firstWhere((d) => d.asset == 'hunza');
final _attabad = destinations.firstWhere((d) => d.asset == 'attabad');

Map<String, dynamic> weatherFixture() => {
  'timezone': 'Asia/Karachi',
  'utc_offset_seconds': 18000,
  'current_units': {'temperature_2m': '°C', 'wind_speed_10m': 'km/h'},
  'daily_units': {'temperature_2m_min': '°C', 'temperature_2m_max': '°C'},
  'current': {
    'time': DateTime.utc(2026, 12, 13, 6).millisecondsSinceEpoch ~/ 1000,
    'temperature_2m': 18.3,
    'apparent_temperature': 16.7,
    'relative_humidity_2m': 52,
    'weather_code': 2,
    'wind_speed_10m': 8.4,
  },
  'daily': {
    'time': [
      for (var i = 0; i < 5; i++)
        DateTime.utc(
              2026,
              12,
              12,
              19,
            ).add(Duration(days: i)).millisecondsSinceEpoch ~/
            1000,
    ],
    'weather_code': [2, 3, 61, 0, 1],
    'temperature_2m_min': [4, 5, 3, 5, 6],
    'temperature_2m_max': [20, 19, 17, 21, 22],
    'precipitation_probability_max': [5, 20, 75, 0, 5],
  },
};

http.Response _response() => http.Response(
  jsonEncode(weatherFixture()),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
WeatherService goodWeather() => WeatherService(
  client: MockClient((_) async => _response()),
  cache: MemoryWeatherCache(),
  clock: () => _now,
);

Position fakePosition({double latitude = 36.3167, double longitude = 74.65}) =>
    Position(
      latitude: latitude,
      longitude: longitude,
      timestamp: _now,
      accuracy: 8,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

class FakeLocationGateway implements LocationGateway {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  int requests = 0, fixes = 0;
  Object? error;
  Position result = fakePosition();
  @override
  Future<bool> serviceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return requestedPermission;
  }

  @override
  Future<Position> getPosition() async {
    fixes++;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<bool> openAppSettings() async => true;
  @override
  Future<bool> openLocationSettings() async => true;
}

void main() {
  group('Open-Meteo weather and device cache', () {
    test('requests the selected coordinate and parses five days in destination time', () async {
      Uri? called;
      final service = WeatherService(
        client: MockClient((request) async {
          called = request.url;
          return _response();
        }),
        cache: MemoryWeatherCache(),
        clock: () => _now,
      );
      final result = await service.fetch(_hunza.lat, _hunza.lng);
      expect(called!.host, 'api.open-meteo.com');
      expect(
        called!.queryParameters['latitude'],
        _hunza.lat.toStringAsFixed(6),
      );
      expect(called!.queryParameters['forecast_days'], '5');
      expect(called!.queryParameters['timeformat'], 'unixtime');
      expect(result.isStale, isFalse);
      expect(result.isCached, isFalse);
      expect(result.weather.temperature, 18.3);
      expect(result.weather.days, hasLength(5));
      expect(result.weather.localObservation.hour, 11);
      expect(result.weather.days.first.date.day, 13);
      expect(result.weather.days.last.rainChance, 5);
      expect(result.weather.packingAdvice, contains('warm layers'));
      expect(result.weather.packingAdvice, contains('waterproof'));
    });

    test('fresh cached forecasts avoid another request and force refresh bypasses cache', () async {
      var calls = 0;
      final service = WeatherService(
        client: MockClient((_) async {
          calls++;
          return _response();
        }),
        cache: MemoryWeatherCache(),
        clock: () => _now,
      );
      await service.fetch(_hunza.lat, _hunza.lng);
      final cached = await service.fetch(_hunza.lat, _hunza.lng);
      expect(calls, 1);
      expect(cached.isCached, isTrue);
      expect(cached.isStale, isFalse);
      await service.fetch(_hunza.lat, _hunza.lng, forceRefresh: true);
      expect(calls, 2);
    });

    test('concurrent cards share one request for the same location', () async {
      var calls = 0;
      final pending = Completer<http.Response>();
      final service = WeatherService(
        client: MockClient((_) {
          calls++;
          return pending.future;
        }),
        cache: MemoryWeatherCache(),
        clock: () => _now,
      );
      final first = service.fetch(_hunza.lat, _hunza.lng);
      final second = service.fetch(_hunza.lat, _hunza.lng);
      pending.complete(_response());
      await Future.wait([first, second]);
      expect(calls, 1);
    });

    test('network failure uses an explicitly stale saved forecast, capped at 24 hours', () async {
      var now = _now;
      var online = true;
      final cache = MemoryWeatherCache();
      final service = WeatherService(
        client: MockClient((_) async {
          if (!online) throw http.ClientException('offline');
          return _response();
        }),
        cache: cache,
        clock: () => now,
      );
      await service.fetch(_hunza.lat, _hunza.lng);
      online = false;
      now = now.add(const Duration(minutes: 16));
      final stale = await service.fetch(_hunza.lat, _hunza.lng);
      expect(stale.isStale, isTrue);
      expect(stale.status, contains('refresh unavailable'));
      expect(stale.weather.fetchedAt, _now);
      // Another destination must never receive Hunza's cache entry.
      await expectLater(
        service.fetch(_attabad.lat, _attabad.lng),
        throwsA(isA<WeatherFailure>()),
      );
      now = _now.add(const Duration(hours: 25));
      await expectLater(
        service.fetch(_hunza.lat, _hunza.lng),
        throwsA(isA<WeatherFailure>()),
      );
    });

    test('invalid coordinates, malformed forecast and impossible values fail safely', () async {
      var calls = 0;
      final service = WeatherService(
        client: MockClient((_) async {
          calls++;
          return _response();
        }),
        cache: MemoryWeatherCache(),
      );
      await expectLater(
        service.fetch(double.nan, 74),
        throwsA(isA<WeatherFailure>()),
      );
      await expectLater(service.fetch(91, 74), throwsA(isA<WeatherFailure>()));
      expect(calls, 0);
      final incomplete = weatherFixture();
      (incomplete['daily'] as Map)['temperature_2m_min'] = [1];
      expect(
        () => WeatherSnapshot.fromApi(incomplete, fetchedAt: _now),
        throwsA(isA<WeatherFailure>()),
      );
      final invalid = weatherFixture();
      (invalid['current'] as Map)['temperature_2m'] = 1000;
      expect(
        () => WeatherSnapshot.fromApi(invalid, fetchedAt: _now),
        throwsA(isA<WeatherFailure>()),
      );
      final units = weatherFixture();
      (units['current_units'] as Map)['temperature_2m'] = '°F';
      expect(
        () => WeatherSnapshot.fromApi(units, fetchedAt: _now),
        throwsA(isA<WeatherFailure>()),
      );
      expect(weatherDescription(19), 'Conditions unavailable');
    });

    test('rate limiting without saved data returns actionable error, not sample data', () async {
      final service = WeatherService(
        client: MockClient((_) async => http.Response('', 429)),
        cache: MemoryWeatherCache(),
      );
      await expectLater(
        service.fetch(_hunza.lat, _hunza.lng),
        throwsA(
          isA<WeatherFailure>().having(
            (e) => e.message,
            'message',
            contains('few minutes'),
          ),
        ),
      );
    });
  });

  group('Foreground GPS permission handling', () {
    test(
      'asks for permission only when needed, then obtains a single fix',
      () async {
        final gateway = FakeLocationGateway()
          ..permission = LocationPermission.denied;
        final service = LocationService(gateway: gateway);
        final position = await service.currentPosition();
        expect(position.latitude, 36.3167);
        expect(gateway.requests, 1);
        expect(gateway.fixes, 1);
      },
    );
    test(
      'disabled services and permanent denial never obtain a position',
      () async {
        final disabled = FakeLocationGateway()..enabled = false;
        await expectLater(
          LocationService(gateway: disabled).currentPosition(),
          throwsA(
            isA<LocationFailure>().having(
              (e) => e.issue,
              'issue',
              LocationIssue.disabled,
            ),
          ),
        );
        expect(disabled.requests, 0);
        expect(disabled.fixes, 0);
        final denied = FakeLocationGateway()
          ..permission = LocationPermission.deniedForever;
        await expectLater(
          LocationService(gateway: denied).currentPosition(),
          throwsA(
            isA<LocationFailure>().having(
              (e) => e.issue,
              'issue',
              LocationIssue.permanentlyDenied,
            ),
          ),
        );
        expect(denied.requests, 0);
        expect(denied.fixes, 0);
      },
    );
    test('declined permission, timeout and invalid position have distinct recovery states', () async {
      final gateway = FakeLocationGateway()
        ..permission = LocationPermission.denied
        ..requestedPermission = LocationPermission.denied;
      final service = LocationService(gateway: gateway);
      await expectLater(
        service.currentPosition(),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.denied,
          ),
        ),
      );
      expect(gateway.fixes, 0);
      gateway.permission = LocationPermission.whileInUse;
      gateway.error = TimeoutException('test timeout');
      await expectLater(
        service.currentPosition(),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.timeout,
          ),
        ),
      );
      gateway.error = null;
      gateway.result = fakePosition(latitude: 150);
      await expectLater(
        service.currentPosition(),
        throwsA(
          isA<LocationFailure>().having(
            (e) => e.issue,
            'issue',
            LocationIssue.unavailable,
          ),
        ),
      );
    });
    test('directions use the selected destination and only an explicitly supplied origin', () {
      expect(
        directionsUri(_attabad).queryParameters['destination'],
        '${_attabad.lat},${_attabad.lng}',
      );
      expect(
        directionsUri(_attabad).queryParameters.containsKey('origin'),
        isFalse,
      );
      expect(
        directionsUri(
          _attabad,
          origin: fakePosition(),
        ).queryParameters['origin'],
        '36.3167,74.65',
      );
    });
  });

  void phone(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  Widget host(Widget child) => MaterialApp(
    theme: tripTheme(dark: true),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: child!,
    ),
    home: child,
  );

  testWidgets(
    'live weather scrolls at 320 pixels with larger text and attribution',
    (tester) async {
      phone(tester);
      await tester.pumpWidget(
        host(LiveWeatherScreen(destination: _hunza, service: goodWeather())),
      );
      await tester.pumpAndSettle();
      expect(find.text('18°C'), findsOneWidget);
      expect(find.text('Sample forecast'), findsNothing);
      await tester.ensureVisible(find.text('Weather: Open-Meteo · CC BY 4.0'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'weather retry recovers without fabricated fallback temperatures',
    (tester) async {
      phone(tester);
      var online = false;
      final service = WeatherService(
        client: MockClient(
          (_) async => online ? _response() : http.Response('', 503),
        ),
        cache: MemoryWeatherCache(),
        clock: () => _now,
      );
      await tester.pumpWidget(
        host(LiveWeatherScreen(destination: _hunza, service: service)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Weather unavailable'), findsOneWidget);
      expect(find.text('8°C'), findsNothing);
      online = true;
      await tester.ensureVisible(find.text('Retry'));
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('18°C'), findsOneWidget);
      expect(find.text('Weather unavailable'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'live map keeps attribution and save visible, asks GPS only after a tap',
    (tester) async {
      phone(tester);
      final gateway = FakeLocationGateway()
        ..permission = LocationPermission.deniedForever;
      Destination? saved;
      final savedDestination = Destination(
        'Hunza Valley (saved name)',
        _hunza.region,
        _hunza.category,
        _hunza.asset,
        _hunza.lat,
        _hunza.lng,
        _hunza.description,
      );
      await tester.pumpWidget(
        host(
          LiveMapScreen(
            destination: savedDestination,
            loadTiles: false,
            weatherService: goodWeather(),
            locationService: LocationService(gateway: gateway),
            onSave: (place) => saved = place,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.fixes, 0);
      expect(gateway.requests, 0);
      expect(
        find.text('© OpenStreetMap contributors').hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('map_save')).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Use my location'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Location access is blocked'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('map_save')));
      expect(saved?.asset, 'hunza');
      await tester.scrollUntilVisible(
        find.widgetWithText(ListTile, _attabad.name),
        240,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.widgetWithText(ListTile, _attabad.name)),
        alignment: .4,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, _attabad.name));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('selected_map_destination')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('selected_map_destination')),
            )
            .data,
        _attabad.name,
      );
      await tester.tap(find.byKey(const ValueKey('map_save')));
      expect(saved?.asset, 'attabad');
      expect(
        find.text('© OpenStreetMap contributors').hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Map refresh updates GPS and weather uses the captured coordinates',
    (tester) async {
      phone(tester);
      final gateway = FakeLocationGateway()
        ..result = fakePosition(latitude: 33.6844, longitude: 73.0479);
      final requested = <Uri>[];
      final service = WeatherService(
        client: MockClient((request) async {
          requested.add(request.url);
          return _response();
        }),
        cache: MemoryWeatherCache(),
        clock: () => _now,
      );
      await tester.pumpWidget(
        host(
          LiveMapScreen(
            destination: _hunza,
            locationService: LocationService(gateway: gateway),
            weatherService: service,
            loadTiles: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(gateway.fixes, 0);
      await tester.tap(find.byTooltip('Use my location'));
      await tester.pumpAndSettle();
      expect(gateway.fixes, 1);
      await tester.scrollUntilVisible(
        find.text('Weather at your location'),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(
        requested.any(
          (uri) =>
              uri.queryParameters['latitude'] == '33.684400' &&
              uri.queryParameters['longitude'] == '73.047900',
        ),
        isTrue,
      );
      gateway.result = fakePosition(latitude: 33.7, longitude: 73.05);
      await tester.tap(find.byTooltip('Refresh map'));
      await tester.pumpAndSettle();
      expect(gateway.fixes, 2);
      expect(gateway.requests, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
