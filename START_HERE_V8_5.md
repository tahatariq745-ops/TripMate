# TripMate V8.5 — Android splash visibility fix

The V8.4 visual design is unchanged. The Flutter gradient splash now starts its
2.2-second display interval after its first frame, does not shorten the interval
when Android requests reduced motion, and restarts the interval if a launch is
interrupted before completion. Android's native sage screen still appears first.
A normal return to an app that is already running does not replay startup.

## Windows Command Prompt

Extract TripMate_V8_5_Final.zip in Downloads, then:

```cmd
cd /d "%USERPROFILE%\Downloads\TripMate_V8_5"
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
explorer build\app\outputs\flutter-apk
```

If offline resolution fails, run flutter pub get while online. Install the new
app-debug.apk on the phone. Prefer updating the existing installation. If a
signature conflict prevents updating, verify cloud synchronization first;
uninstalling removes local data and signs out the device. No cloud setup changes.

## Cold-start check

Settings > Apps > TripMate > Force stop. Launch from the app icon again.
Expected: native solid sage logo, then Flutter gradient with TripMate text and
progress indicator, then the normal account/welcome screen. Do not just return
to an already-running app from Home. If the gradient still does not appear,
record the entire launch and send the recording with Android version.
