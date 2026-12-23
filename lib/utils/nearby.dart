import 'dart:math' as math;

import '../models/travel.dart';

// Distances are great-circle approximations, not driving distances.
double distanceKm(Destination a, Destination b) {
  final lat1 = a.lat * math.pi / 180, lat2 = b.lat * math.pi / 180;
  final dLat = lat2 - lat1, dLng = (b.lng - a.lng) * math.pi / 180;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
  return 6371.0 * 2 * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

class NearbyPlace {
  const NearbyPlace(this.destination, this.km);
  final Destination destination;
  final double km;
  String get distance => km < 1
      ? '${(km * 1000).round()} m'
      : '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
}

List<NearbyPlace> nearbyPlaces(
  Destination selected,
  Iterable<Destination> catalogue, {
  Set<String> hidden = const {},
  double radiusKm = 65,
}) {
  return catalogue
      .where((d) => d.asset != selected.asset && !hidden.contains(d.name))
      .map((d) => NearbyPlace(d, distanceKm(selected, d)))
      .where((p) => p.km <= radiusKm)
      .toList()
    ..sort((a, b) => a.km.compareTo(b.km));
}

// Coordinate-derived, north-up plotting positions in a local equirectangular projection.
// No roads, boundaries or terrain are implied by this offline diagram.
Map<String, ({double x, double y})> plotPositions(
  Destination center,
  Iterable<Destination> others,
) {
  final all = [center, ...others];
  final cosLat = math.cos(center.lat * math.pi / 180);
  final offsets = [
    for (final d in all)
      (x: (d.lng - center.lng) * cosLat, y: -(d.lat - center.lat)),
  ];
  double extent = .035;
  for (final p in offsets) {
    extent = math.max(extent, math.max(p.x.abs(), p.y.abs()));
  }
  return {
    for (var i = 0; i < all.length; i++)
      all[i].asset: (
        x: .5 + .39 * offsets[i].x / extent,
        y: .5 + .39 * offsets[i].y / extent,
      ),
  };
}
