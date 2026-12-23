# TripMate V8.1 — final presentation build

This is the full clean Flutter source, based on the uploaded working V8 project. You do not need to repeat the Supabase migration or authentication setup if your V8 account and saved trips already work. No database, OAuth-provider or API credential changes are required.

## Windows / Command Prompt

Extract the archive into Downloads. Open Command Prompt and run:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V8_1"
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome --web-port 8080 --no-pub
```

If the offline dependency restore fails, run `flutter pub get` with internet access, then continue. Stop the running Chrome debug app by pressing q before building the APK.

## Android APK

```bat
flutter build apk --debug --no-pub
explorer build\app\outputs\flutter-apk
```

Send app-debug.apk to your Android device and install it. If Android reports a signing conflict, keep your existing working app until your cloud data is verified and you are ready to replace it. The app ID is unchanged; a new APK built with the same signing key should install over the previous debug build. Allow install from the source you used (e.g. your file manager) only for this trusted APK. The debug APK is appropriate for a local lab demonstration, not a production Play Store release.

## Final changes

- Branded native launch screen and themed Flutter loading UI (no intentionally blank white startup).
- Better contrast and theme consistency, including Android system bars and scenic route transitions.
- Centered premium profile header and corrected About information.
- Bundled real Naran photograph, with credit; existing catalogue and all original photographs retained.
- Home weather summary now reads the refreshed cached conditions when returning from the forecast.
- New regression tests for theme/system bars, route transitions and weather refresh.
- All existing Supabase, maps, weather, reminders, trip creation, account and group features retained.
- Google sign-in configuration remains as previously deferred; use the working email account for the presentation.

Do not delete your old working project or APK before verifying this new build. Use the live account for data persistence and APIs; offline sample mode intentionally shows sample information. Internet is required for live authentication, cloud sync, weather and uncached map tiles. Android permissions are required for native reminder/location features.
