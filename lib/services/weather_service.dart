import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// A forecast is never silently replaced with demo temperatures.
class WeatherFailure implements Exception {
  const WeatherFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.minimum,
    required this.maximum,
    required this.code,
    required this.rainChance,
  });

  /// Wall-clock date at the destination, represented without a timezone conversion.
  final DateTime date;
  final double minimum, maximum, rainChance;
  final int code;
  String get condition => weatherDescription(code);
}

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.temperature,
    required this.feelsLike,
    required this.humidity,
    required this.windKmh,
    required this.code,
    required this.observedAt,
    required this.fetchedAt,
    required this.timezone,
    required this.utcOffsetSeconds,
    required this.days,
  });

  final double temperature, feelsLike, humidity, windKmh;
  final int code, utcOffsetSeconds;
  final DateTime observedAt, fetchedAt;
  final String timezone;
  final List<ForecastDay> days;
  String get condition => weatherDescription(code);
  DateTime get localObservation =>
      observedAt.add(Duration(seconds: utcOffsetSeconds));
  DateTime get localFetchedAt =>
      fetchedAt.add(Duration(seconds: utcOffsetSeconds));

  String get packingAdvice {
    final rain = days.any((day) => day.rainChance >= 50);
    final cold = days.any((day) => day.minimum < 10);
    final hot = days.any((day) => day.maximum >= 30);
    final tips = <String>[
      if (cold) 'Carry warm layers for cooler mornings and evenings.',
      if (rain) 'Pack a waterproof layer; rain is possible.',
      if (hot) 'Bring drinking water, sunscreen and a sun hat.',
      if (windKmh >= 35) 'Carry a windproof layer and check local conditions.',
    ];
    return tips.isEmpty
        ? 'Pack comfortable layers and check the forecast again before leaving.'
        : tips.take(3).join(' ');
  }

  factory WeatherSnapshot.fromApi(
    Map<String, dynamic> json, {
    required DateTime fetchedAt,
  }) {
    final current = _map(json['current']);
    final daily = _map(json['daily']);
    final units = _map(json['current_units']);
    final dailyUnits = _map(json['daily_units']);
    if (units['temperature_2m'] != '°C' ||
        units['wind_speed_10m'] != 'km/h' ||
        dailyUnits['temperature_2m_max'] != '°C' ||
        dailyUnits['temperature_2m_min'] != '°C') {
      throw const WeatherFailure(
        'The weather service returned unexpected units.',
      );
    }
    final offset = _number(json['utc_offset_seconds'], -43200, 50400).toInt();
    final timezone = json['timezone'];
    if (timezone is! String || timezone.isEmpty || timezone.length > 80) {
      throw const WeatherFailure(
        'The weather service returned an invalid timezone.',
      );
    }
    final times = _list(daily['time']);
    final lows = _list(daily['temperature_2m_min']);
    final highs = _list(daily['temperature_2m_max']);
    final codes = _list(daily['weather_code']);
    final rain = _list(daily['precipitation_probability_max']);
    if (times.length < 5 ||
        [
          lows,
          highs,
          codes,
          rain,
        ].any((values) => values.length != times.length)) {
      throw const WeatherFailure(
        'The weather service returned an incomplete forecast.',
      );
    }
    final forecast = <ForecastDay>[];
    for (var i = 0; i < 5; i++) {
      final low = _number(lows[i], -100, 70);
      final high = _number(highs[i], -100, 70);
      if (low > high) {
        throw const WeatherFailure(
          'The weather service returned invalid temperatures.',
        );
      }
      final date = _unixTime(times[i]).add(Duration(seconds: offset));
      if (i > 0 && !date.isAfter(forecast.last.date)) {
        throw const WeatherFailure(
          'The weather service returned invalid forecast dates.',
        );
      }
      forecast.add(
        ForecastDay(
          date: date,
          minimum: low,
          maximum: high,
          code: _number(codes[i], 0, 99).toInt(),
          rainChance: _number(rain[i], 0, 100),
        ),
      );
    }
    return WeatherSnapshot(
      temperature: _number(current['temperature_2m'], -100, 70),
      feelsLike: _number(current['apparent_temperature'], -120, 90),
      humidity: _number(current['relative_humidity_2m'], 0, 100),
      windKmh: _number(current['wind_speed_10m'], 0, 500),
      code: _number(current['weather_code'], 0, 99).toInt(),
      observedAt: _unixTime(current['time']),
      fetchedAt: fetchedAt.toUtc(),
      timezone: timezone,
      utcOffsetSeconds: offset,
      days: List.unmodifiable(forecast),
    );
  }
}

class WeatherResult {
  const WeatherResult(
    this.weather, {
    this.isCached = false,
    this.isStale = false,
  });
  final WeatherSnapshot weather;
  final bool isCached, isStale;
  String get status => isStale
      ? 'Saved forecast · refresh unavailable'
      : isCached
      ? 'Recent forecast · saved on this device'
      : 'Live forecast';
}

abstract class WeatherCache {
  Future<Map<String, dynamic>?> read(String key);
  Future<void> write(String key, Map<String, dynamic> value);
}

class MemoryWeatherCache implements WeatherCache {
  final Map<String, Map<String, dynamic>> _records = {};
  @override
  Future<Map<String, dynamic>?> read(String key) async => _records[key];
  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    _records[key] = value;
  }
}

class DeviceWeatherCache implements WeatherCache {
  @override
  Future<Map<String, dynamic>?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString('tripmate.weather.v1.$key');
    return text == null ? null : _map(jsonDecode(text));
  }

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tripmate.weather.v1.$key', jsonEncode(value));
  }
}

class WeatherService {
  WeatherService({
    http.Client? client,
    WeatherCache? cache,
    DateTime Function()? clock,
  }) : _client = client ?? http.Client(),
       _cache = cache ?? DeviceWeatherCache(),
       _clock = clock ?? DateTime.now;

  static final shared = WeatherService();
  static const cacheLifetime = Duration(minutes: 15);
  static const staleLimit = Duration(hours: 24);
  final http.Client _client;
  final WeatherCache _cache;
  final DateTime Function() _clock;
  final Map<String, Future<WeatherResult>> _inFlight = {};

  Future<WeatherResult> fetch(
    double latitude,
    double longitude, {
    bool forceRefresh = false,
  }) {
    if (!validCoordinates(latitude, longitude)) {
      return Future.error(
        const WeatherFailure('This destination has invalid coordinates.'),
      );
    }
    final key =
        '${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)}';
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final result = _fetch(latitude, longitude, key, forceRefresh);
    _inFlight[key] = result;
    // Use then(onError:) rather than an unobserved whenComplete error future.
    result.then<void>(
      (_) => _inFlight.remove(key),
      onError: (Object _, StackTrace _) {
        _inFlight.remove(key);
      },
    );
    return result;
  }

  Future<WeatherResult> _fetch(
    double latitude,
    double longitude,
    String key,
    bool forceRefresh,
  ) async {
    final now = _clock().toUtc();
    WeatherSnapshot? cached;
    try {
      final record = await _cache.read(key);
      if (record != null) {
        final fetched = DateTime.parse(record['fetched_at'] as String).toUtc();
        final age = now.difference(fetched);
        if (!age.isNegative && age <= staleLimit) {
          cached = WeatherSnapshot.fromApi(
            _map(record['payload']),
            fetchedAt: fetched,
          );
          if (!forceRefresh && age < cacheLifetime) {
            return WeatherResult(cached, isCached: true);
          }
        }
      }
    } catch (_) {
      // Corrupt or unavailable device storage must not prevent a live request.
    }
    try {
      final response = await _client
          .get(forecastUri(latitude, longitude))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw WeatherFailure(
          response.statusCode == 429
              ? 'The weather service is busy. Try again in a few minutes.'
              : 'Weather is temporarily unavailable. Check your connection and retry.',
        );
      }
      final payload = _map(jsonDecode(response.body));
      final fetchedAt = _clock().toUtc();
      final weather = WeatherSnapshot.fromApi(payload, fetchedAt: fetchedAt);
      try {
        await _cache.write(key, {
          'fetched_at': fetchedAt.toIso8601String(),
          'payload': payload,
        });
      } catch (_) {
        // A quota/storage failure does not invalidate a successfully fetched forecast.
      }
      return WeatherResult(weather);
    } catch (error) {
      if (cached != null) {
        return WeatherResult(cached, isCached: true, isStale: true);
      }
      if (error is WeatherFailure) rethrow;
      throw const WeatherFailure(
        'Weather could not be loaded. Check your connection and retry.',
      );
    }
  }
}

Uri forecastUri(double latitude, double longitude) =>
    Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(6),
      'longitude': longitude.toStringAsFixed(6),
      'current': 'temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
      'forecast_days': '5',
      'timezone': 'auto',
      'timeformat': 'unixtime',
      'temperature_unit': 'celsius',
      'wind_speed_unit': 'kmh',
    });

bool validCoordinates(double latitude, double longitude) =>
    latitude.isFinite &&
    longitude.isFinite &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180;

String weatherDescription(int code) => switch (code) {
  0 => 'Clear sky',
  1 => 'Mostly clear',
  2 => 'Partly cloudy',
  3 => 'Overcast',
  45 || 48 => 'Foggy',
  51 || 53 || 55 => 'Drizzle',
  56 || 57 => 'Freezing drizzle',
  61 || 63 || 65 => 'Rain',
  66 || 67 => 'Freezing rain',
  71 || 73 || 75 || 77 => 'Snow',
  80 || 81 || 82 => 'Rain showers',
  85 || 86 => 'Snow showers',
  95 || 96 || 99 => 'Thunderstorms',
  _ => 'Conditions unavailable',
};

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const WeatherFailure(
    'The weather service returned an incomplete response.',
  );
}

List<dynamic> _list(Object? value) {
  if (value is List) return value;
  throw const WeatherFailure(
    'The weather service returned an incomplete forecast.',
  );
}

double _number(Object? value, double minimum, double maximum) {
  if (value is num && value.isFinite && value >= minimum && value <= maximum) {
    return value.toDouble();
  }
  throw const WeatherFailure(
    'The weather service returned an invalid measurement.',
  );
}

DateTime _unixTime(Object? value) => DateTime.fromMillisecondsSinceEpoch(
  (_number(value, 946684800, 4102444800) * 1000).round(),
  isUtc: true,
);
