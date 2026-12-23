import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'weather_service.dart' show validCoordinates;

enum LocationIssue { disabled, denied, permanentlyDenied, timeout, unavailable }

class LocationFailure implements Exception {
  const LocationFailure(this.issue, this.message);
  final LocationIssue issue;
  final String message;
  @override
  String toString() => message;
}

/// Injectable for tests. The application only requests a position after a tap.
abstract class LocationGateway {
  Future<bool> serviceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position> getPosition();
  Future<bool> openAppSettings();
  Future<bool> openLocationSettings();
}

class DeviceLocationGateway implements LocationGateway {
  @override
  Future<bool> serviceEnabled() => Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  @override
  Future<Position> getPosition() => Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    ),
  );
  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

class LocationService {
  LocationService({LocationGateway? gateway})
    : _gateway = gateway ?? DeviceLocationGateway();
  final LocationGateway _gateway;

  /// One foreground fix; this never starts background location tracking.
  Future<Position> currentPosition() async {
    try {
      if (!await _gateway.serviceEnabled()) {
        throw const LocationFailure(
          LocationIssue.disabled,
          'Location services are off. Turn on device location, then retry.',
        );
      }
      var permission = await _gateway.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _gateway.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationFailure(
          LocationIssue.permanentlyDenied,
          'Location access is blocked. Allow TripMate in app or browser site settings, then retry.',
        );
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.unableToDetermine) {
        throw const LocationFailure(
          LocationIssue.denied,
          'Location permission was not granted. You can still explore destinations or retry when ready.',
        );
      }
      final position = await _gateway.getPosition().timeout(
        const Duration(seconds: 22),
      );
      if (!validCoordinates(position.latitude, position.longitude)) {
        throw const LocationFailure(
          LocationIssue.unavailable,
          'The device returned an invalid position. Please retry.',
        );
      }
      return position;
    } on LocationFailure {
      rethrow;
    } on TimeoutException {
      throw const LocationFailure(
        LocationIssue.timeout,
        'A location could not be found in time. Move somewhere with a clear signal and retry.',
      );
    } on LocationServiceDisabledException {
      throw const LocationFailure(
        LocationIssue.disabled,
        'Location services are off. Turn on device location, then retry.',
      );
    } on PermissionDeniedException {
      throw const LocationFailure(
        LocationIssue.denied,
        'Location access was denied. Check app or browser site permissions.',
      );
    } catch (_) {
      throw const LocationFailure(
        LocationIssue.unavailable,
        'Location is unavailable. On the web, use HTTPS or localhost and allow location in site settings.',
      );
    }
  }

  Future<bool> openSettings({bool locationServices = false}) async {
    try {
      return locationServices
          ? await _gateway.openLocationSettings()
          : await _gateway.openAppSettings();
    } catch (_) {
      return false;
    }
  }
}
