# TripMate V8.2 — live weather, map and email-only authentication

This is the complete Flutter project sourced from the previous V8.1. The same Supabase URL, publishable key, database migration, email authentication, stored trips, original Android package ID, splash resources, photographs and fonts are preserved. No SQL query or Google Cloud configuration is needed.

## Build on your Windows laptop

Extract the archive into Downloads, then open Command Prompt:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V8_2"
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
explorer build\app\outputs\flutter-apk
```

If offline dependency restoration fails, run `flutter pub get` instead. Transfer only app-debug.apk to your Android phone. Build on the same laptop/debug-signing key as the installed version to allow an in-place update; if Android reports a signature conflict, verify cloud synchronization and retain your old working APK before uninstalling. Uninstalling deletes local drafts, permissions and scheduled notifications, not the hosted database.

## Live service behaviour

- Sign in using the existing email/password. The offline demo intentionally remains separate and displays examples.
- The weather card and full forecast request current conditions for the selected destination when opened; if the app is resumed while visible, the weather is fetched again. Visible forecasts refresh every 15 minutes. Refresh manually in the forecast or pull down. The provider's observation timestamp is different from the fetch timestamp; both are labelled in the full forecast. Open-Meteo provides model-based conditions rather than an exact second-by-second weather sensor.
- The map loads real OpenStreetMap tiles. Use the location button to request a GPS fix and view the separate weather at your location. Use Refresh map to retry visible tiles and refresh a previously captured GPS position. No location permission is requested until you choose to use location. Standard tile HTTP caching is respected.
- On network failure, a saved weather result is explicitly labelled, with the last update time, or an unavailable state is shown. Map errors offer a retry. Trip data synchronization is independent of these public services.
- The Google login button, signup button and demo Google preview are removed. The app blocks new Google OAuth launches; the existing Supabase project/provider configuration has not been changed. Google Maps directions remain available (they do not require Google authentication).
- Splash screen resources and visual styling from V8.1 are unchanged.

## Phone acceptance checklist

1. Cold launch: check the branded Android splash.
2. Sign in and confirm a previously synced trip is shown after restarting.
3. Open the weather forecast; check current conditions and the fetch timestamp, then refresh.
4. Return from the forecast; check that the home weather card updates.
5. Open Map, pan/zoom, choose a destination, tap Use my location, and allow permission if requested. Scroll to see Weather at your location.
6. Refresh the map after moving or after reconnecting to internet.
7. Confirm Sign In and Sign Up have no Google button; test email sign-up/recovery as needed.
8. Test loss of internet: a stale forecast or an unavailable message is expected, not fake live data.
