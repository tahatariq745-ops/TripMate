# TripMate V8.3 — start here

V8.3 is a standalone clean Flutter source project, based on V8.2. It adds a sage-to-forest gradient splash, a new travel-pin logo and launcher icon, and a soft sage light-mode theme.

## Windows Command Prompt

Extract TripMate_V8_3_Final.zip into Downloads. Open Command Prompt:

```cmd
cd /d "%USERPROFILE%\Downloads\TripMate_V8_3"
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome --web-port 8080 --no-pub
```

If offline package resolution fails, use `flutter pub get` once while connected to the internet. Keep port 8080 for the existing web authentication redirect. Android does not use this laptop port.

## Android APK

Stop the running development app with q, then in the project folder:

```cmd
flutter build apk --debug --no-pub
explorer build\app\outputs\flutter-apk
```

Transfer app-debug.apk to the Android phone, not its SHA1 checksum file. An existing TripMate installation signed by another developer key can conflict. Confirm trip synchronization before uninstalling the old installation; removing it deletes local-only data and sessions. Your hosted account and synced trips remain on Supabase.

## What stays the same

No additional database migration or new API keys are required for an existing working V8.2 setup. Supabase URL/configuration, auth, migrations, cloud storage, Open-Meteo, OpenStreetMap, GPS, notifications, expenses, catalogue and bundled photographs are preserved. Google sign-in remains removed.

On Android 12+, the OS-managed launch screen uses the matching solid sage color with the centered new mark before Flutter renders the full gradient. Android supports the full native gradient on older launch paths. Check both the cold launch and the following app splash on the actual phone. The updated web and iOS launch images also match the new branding.
