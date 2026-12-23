import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/travel.dart';
import '../services/notification_service.dart';
import 'travel_sync.dart';

const destinations = [
  Destination(
    'Hunza',
    'Gilgit-Baltistan, Pakistan',
    'Mountains',
    'hunza',
    36.3167,
    74.65,
    'Snow-capped peaks, turquoise lakes and quiet mountain villages. Plan a visit to Karimabad, Baltit Fort or Attabad Lake.',
    credit: 'User-supplied Hunza preview; source pending verification.',
  ),
  Destination(
    'Skardu',
    'Gilgit-Baltistan, Pakistan',
    'Lakes',
    'skardu',
    35.2971,
    75.6333,
    'A landscape of high-altitude lakes and dramatic mountains. Explore Kachura and the surrounding valleys.',
    credit: 'Arif Esapzai / Pexels',
  ),
  Destination(
    'Murree',
    'Punjab, Pakistan',
    'Mountains',
    'murree',
    33.9070,
    73.3943,
    'A hillside escape with pine forests, viewpoints and cool mountain air.',
    credit: 'Farhan Aslam / Unsplash',
  ),
  Destination(
    'Islamabad',
    'Islamabad Capital Territory, Pakistan',
    'Cities',
    'islamabad',
    33.6844,
    73.0479,
    'A green capital city with parks, hiking trails, museums and the Margalla Hills.',
    credit: 'Wasif Mehmood / Pexels',
  ),
  Destination(
    'Gilgit',
    'Gilgit-Baltistan, Pakistan',
    'Cities',
    'gilgit',
    35.9208,
    74.3144,
    'A mountain city and a convenient stopping point on a northern Pakistan journey.',
    credit: 'Adnan Temur Barcha / Pexels',
  ),
  Destination(
    'Attabad Lake',
    'Gojal, Pakistan',
    'Lakes',
    'attabad',
    36.337,
    74.867,
    'A striking turquoise lake surrounded by the Karakoram mountains.',
    credit: 'Ijaz Rafi / Unsplash',
  ),
  Destination(
    'Fairy Meadows',
    'Gilgit-Baltistan, Pakistan',
    'Mountains',
    'fairy_meadows',
    35.386,
    74.578,
    'An alpine meadow near Nanga Parbat. Plan treks and check local access conditions before travelling.',
    credit: 'User-supplied preview; source and location pending verification.',
  ),
  Destination(
    'Deosai National Park',
    'Gilgit-Baltistan, Pakistan',
    'Mountains',
    'deosai',
    35.020,
    75.414,
    'High mountain plains and open landscapes. Access is seasonal and weather dependent.',
    credit: 'User-supplied preview; source and location pending verification.',
  ),
  Destination(
    'Baltit Fort',
    'Hunza, Pakistan',
    'Culture',
    'baltit',
    36.325,
    74.668,
    'Explore the heritage and architecture of Karimabad.',
    credit: 'User-supplied preview; source and location pending verification.',
  ),
  Destination(
    "Eagle's Nest",
    'Duikar, Hunza, Pakistan',
    'Mountains',
    'eagles_nest',
    36.3244,
    74.6907,
    'A hilltop viewpoint overlooking the Hunza Valley. Enjoy the panorama at sunrise or sunset.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Passu Cones',
    'Gojal, Hunza, Pakistan',
    'Mountains',
    'passu',
    36.49257,
    74.88073,
    'Distinctive jagged peaks viewed from the Karakoram Highway.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Khunjerab Pass',
    'Gilgit-Baltistan, Pakistan',
    'Mountains',
    'khunjerab',
    36.850383,
    75.428353,
    'A high mountain border pass. Check seasonal access before visiting.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Upper Kachura Lake',
    'Skardu, Pakistan',
    'Lakes',
    'upper_kachura',
    35.4467,
    75.4454,
    'An alpine lake surrounded by mountain slopes near Kachura village.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Shigar Fort',
    'Shigar, Pakistan',
    'Culture',
    'shigar',
    35.4229,
    75.7423,
    'A historic fort in the Shigar Valley with traditional Balti architecture.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Nathia Gali',
    'Khyber Pakhtunkhwa, Pakistan',
    'Mountains',
    'nathia_gali',
    34.06831,
    73.39273,
    'A hill station with forest trails and cool mountain weather.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Naran',
    'Kaghan Valley, Pakistan',
    'Mountains',
    'naran',
    34.9045,
    73.647,
    'A mountain town and starting point for exploring the Kaghan Valley.',
    credit: 'Faiz ur Rehman / Pexels',
  ),
  Destination(
    'Kalam, Swat',
    'Khyber Pakhtunkhwa, Pakistan',
    'Mountains',
    'kalam',
    35.48611,
    72.58458,
    'A riverside mountain town in the upper Swat Valley.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
  Destination(
    'Lahore',
    'Punjab, Pakistan',
    'Cities',
    'lahore',
    31.5204,
    74.3587,
    'Explore historic architecture, gardens and the old city.',
    credit: 'User-supplied photograph; photographer, license and exact location not independently verified.',
  ),
];

class DemoStore extends ChangeNotifier {
  DemoStore({bool seedDemo = true}) {
    if (seedDemo) {
      reset();
    } else {
      clearAccount();
    }
  }
  TravelSyncController? sync;
  NotificationService? notifications;
  bool isDemo = true;
  String? accountId;
  String name = 'Taha';
  String email = 'taha@example.com';
  String avatar = 'initials';
  bool onlinePhotos = false;
  bool darkMode = false;
  void setDarkMode(bool value) {
    darkMode = value;
    notifyListeners();
  }

  final List<Trip> trips = [];
  final Set<String> favorites = {};
  final Set<String> hiddenDestinations = {};
  int _counter = 0;
  final Random _random = Random.secure();
  String id() {
    final nonce = List.generate(
      12,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '${DateTime.now().microsecondsSinceEpoch}-$nonce-${_counter++}';
  }

  void refresh() => notifyListeners();

  /// Account switches clear memory before loading that account's private cache.
  void useAccount({
    required String id,
    required String name,
    required String email,
    required String avatar,
  }) {
    if (accountId != id || isDemo) {
      darkMode = false;
      trips.clear();
      favorites.clear();
      hiddenDestinations.clear();
    }
    isDemo = false;
    accountId = id;
    this.name = name;
    this.email = email;
    this.avatar = avatar;
    refresh();
  }

  void clearAccount() {
    trips.clear();
    favorites.clear();
    hiddenDestinations.clear();
    accountId = null;
    darkMode = false;
    isDemo = false;
    name = 'Traveller';
    email = '';
    avatar = 'initials';
    refresh();
  }

  void reset() {
    // Only the explicitly selected offline demo may seed sample records.
    if (accountId != null) return;
    isDemo = true;
    trips.clear();
    favorites.clear();
    hiddenDestinations.clear();
    name = 'Taha';
    email = 'taha@example.com';
    avatar = 'initials';
    onlinePhotos = false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.add(const Duration(days: 9));
    DateTime at(int day, int hour, [int minute = 0]) =>
        DateTime(start.year, start.month, start.day + day, hour, minute);
    final trip = Trip(
      id: 'hunza-demo',
      title: 'Hunza Adventure',
      destination: destinations[0],
      start: start,
      end: start.add(const Duration(days: 4)),
      budget: 3000000,
      group: true,
      members: [
        const Member('me', 'Taha'),
        const Member('abd', 'Abdullah'),
        const Member('mah', 'Mahad'),
      ],
      activities: [
        Activity(
          id: 'a1',
          title: 'Departure from Islamabad',
          date: at(0, 7),
          place: 'Islamabad',
          notes: 'Meet at the departure point 15 minutes early.',
        ),
        Activity(
          id: 'a2',
          title: 'Lunch stop',
          date: at(0, 13),
          place: 'Gilgit',
          notes: 'Take a break and refuel.',
        ),
        Activity(
          id: 'a3',
          title: 'Hotel check-in',
          date: at(1, 14),
          place: 'Karimabad',
        ),
        Activity(
          id: 'a4',
          title: 'Visit Attabad Lake',
          date: at(2, 10),
          place: 'Attabad Lake',
        ),
      ],
      expenses: [
        Expense(
          id: 'e1',
          title: 'Fuel & transport',
          category: 'Transport',
          amount: 600000,
          payer: 'me',
          participants: ['me', 'abd', 'mah'],
          date: today,
          personal: false,
        ),
        Expense(
          id: 'e2',
          title: 'Group lunch',
          category: 'Food',
          amount: 300000,
          payer: 'abd',
          participants: ['me', 'abd'],
          date: today,
          personal: false,
        ),
        Expense(
          id: 'e3',
          title: 'Travel snacks',
          category: 'Food',
          amount: 85000,
          payer: 'me',
          participants: ['me'],
          date: today,
          personal: true,
        ),
      ],
      tasks: [
        PackingTask('p1', 'Confirm accommodation', 'abd', done: true),
        PackingTask('p2', 'Arrange transport', 'me', done: true),
        PackingTask('p3', 'Save emergency contacts', 'mah', done: true),
        PackingTask('p4', 'Pack charging cables', 'me', done: true),
        PackingTask('p5', 'Check travel documents', 'me', done: true),
        PackingTask('p6', 'Check travel route', 'abd', done: true),
        PackingTask('p7', 'Pack warm clothes', 'me'),
        PackingTask('p8', 'Prepare first-aid kit', 'mah'),
      ],
      reminders: [
        TripReminder(
          id: 'r1',
          title: 'Departure for Hunza',
          kind: ReminderKind.dateTime,
          when: at(0, 6, 30),
        ),
        TripReminder(
          id: 'r2',
          title: 'Refuel the car',
          kind: ReminderKind.location,
          location: destinations[4],
        ),
        TripReminder(
          id: 'r3',
          title: 'Check in at hotel',
          kind: ReminderKind.activity,
          activityId: 'a3',
          minutesBefore: 30,
        ),
      ],
    );
    trips.add(trip);
    trips.add(
      Trip(
        id: 'solo-demo',
        title: 'Weekend in Murree',
        destination: destinations[2],
        start: today.add(const Duration(days: 24)),
        end: today.add(const Duration(days: 25)),
        budget: 1200000,
        group: false,
        tasks: [
          PackingTask('s1', 'Pack a jacket', 'me'),
          PackingTask('s2', 'Check route', 'me', done: true),
        ],
        expenses: [
          Expense(
            id: 's-exp',
            title: 'Bus ticket',
            category: 'Transport',
            amount: 220000,
            payer: 'me',
            participants: ['me'],
            date: today,
            personal: true,
          ),
        ],
      ),
    );
    notifyListeners();
  }

  void saveTrip(Trip trip) {
    if (!trips.contains(trip)) trips.add(trip);
    refresh();
  }

  bool addAttraction(Trip trip, Destination place, DateTime when) {
    if (!trips.contains(trip) ||
        trip.status == 'Completed' ||
        hiddenDestinations.contains(place.name)) {
      return false;
    }
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    if (day(when).isBefore(day(trip.start)) ||
        day(when).isAfter(day(trip.end))) {
      return false;
    }
    if (trip.activities.any(
      (a) => a.place == place.name && day(a.date) == day(when),
    )) {
      return false;
    }
    trip.activities.add(
      Activity(
        id: id(),
        title: 'Visit ${place.name}',
        date: when,
        place: place.name,
        notes: 'Saved from Explore',
      ),
    );
    refresh();
    return true;
  }

  void deleteTrip(Trip trip) {
    trips.remove(trip);
    refresh();
  }

  void toggleFavorite(Destination d) {
    if (!favorites.add(d.name)) favorites.remove(d.name);
    refresh();
  }
}
