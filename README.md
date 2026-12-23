# TripMate V8.5

A Flutter travel-planning mobile application for Group 15, with the original cream/forest design and gradient startup and Pakistan destination catalogue.

**Existing V8 users:** start with [START_HERE_V8_5.md](START_HERE_V8_5.md). No new cloud setup is needed. Older setup and QA documents are retained for historical reference; Google sign-in is not offered in this edition.

## Features

- Email account creation, confirmation, sign-in, password recovery, sessions and profile metadata through Supabase.
- Email-only authentication (Google sign-in and sign-up options removed).
- Account-scoped saved trips, favourites and appearance; local offline drafts and explicit conflict review.
- Group invitations, accepted memberships, shared itinerary/checklists and private personal expenses/reminders.
- Integer-paisa expense splits, recipient-confirmed transfer records, historical expense locking and recent trip activity.
- Open-Meteo current conditions and five-day forecast, fetched on entry/resume, automatically refreshed every 15 minutes while visible; destination-local observation and fetch timestamps plus labelled offline cache.
- OpenStreetMap network tiles, manual map refresh, destination/nearby pins, permission-aware GPS, weather at the captured device position, and external directions.
- Android scheduled time/activity notifications and arrival geofences; clear browser/unsupported-platform messaging.
- 18 destinations, preserved bundled photographs, bundled OFL fonts, dark mode and compact mobile layouts.
- An explicit offline sample mode, separate from real account records.

## Run after setup

```sh
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome --web-port 8080 --no-pub
```

Tested toolchain: Flutter 3.47.7 / Dart 3.13.5. Do not run Flutter from the updater's `payload` directory.

## Technical documentation

- [Architecture and source map](docs/ARCHITECTURE.md)
- [Database and security](supabase/README.md)
- [RPC contract](supabase/API_CONTRACT.md)
- [Weather/maps](docs/LIVE_WEATHER_MAPS.md)
- [Android notifications/build](docs/ANDROID_NOTIFICATIONS.md)
- [Current verification report](QA_V8_5.md)
- [Photo credits](IMAGE_CREDITS.md)
- [Bundled font credits](docs/FONT_CREDITS.md)

The existing hosted migration remains unchanged. Device acceptance checks are still required. The app contains only the existing public Supabase client configuration; no service-role key, OAuth secret or signing key is included.
