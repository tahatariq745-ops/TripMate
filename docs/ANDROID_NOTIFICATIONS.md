# Android builds and reminders

## What is implemented

The signed-in app sends its reminder plan to an Android bridge through
`lib/services/notification_service.dart`. The bridge lives in
`android/app/src/main/kotlin/com/example/tripmate/TripMateReminders.kt`.

- Date/time reminders use an absolute UTC timestamp with Android AlarmManager.
- Activity reminders use the activity time minus the selected lead time. Editing
  the activity, completing it, deleting the reminder, or signing out updates or
  cancels the saved Android plan.
- Arrival reminders use Google Play Services geofences. A reminder is active from
  the start of the trip through the end of its final day. Future trip areas are
  activated by a scheduled alarm. Android supports up to 100 active areas per app;
  when there are more, TripMate prioritizes the earliest trip end dates and shows a
  status message. The radius must be at least 100 metres.
- Reminder plans and delivery fingerprints are stored in the app's private
  Android preferences. Boot, app update, time changes and time-zone changes
  reschedule the remaining plan. A delivered reminder does not repeatedly fire
  when the same area is entered. Editing its trigger makes it a new delivery.
- Completed/deleted reminders and sign-out remove their pending alarms and
  geofences. Sign-out also removes TripMate's displayed reminder notifications.
- Permission prompts happen only after a person presses a settings button. There
  is no location or notification permission request at startup.

The web preview and iOS build retain reminder records but do not promise native
scheduled or background arrival notifications. The current native delivery
implementation is Android only. Foreground map location is separately available
on the platforms supported by the location package.

## Enable phone alerts

1. Sign in on an Android phone. Create a trip and open its Smart reminders page.
2. Tap **Allow phone notifications**. On Android 13 or later, allow the system
   notification request. If the system no longer asks after a denial, use
   **Android notification settings**.
3. For precise activity timing, use **Precise alarm settings** on Android 12 or
   later. Without this optional permission, Android's battery-friendly scheduling
   may delay an alert. TripMate continues to save and schedule the reminder.
4. For an arrival reminder, tap **Enable arrival alerts**, read the explanation,
   and allow precise location. Then use Android's app settings to select
   **Permissions → Location → Allow all the time**. The app explains why this
   background permission is needed before opening settings. A person may decline
   it and continue using the rest of the app.
5. Keep the phone's location service enabled. Arrival detection requires Google
   Play services. Android may deliver geofences several minutes after entering a
   zone; it is not an exact real-time tracker. Live location history is not sent
   to the TripMate database by this reminder bridge.

Phone manufacturers' battery policies, force-stopping an app, denying permissions,
or switching the phone off can prevent or delay delivery. Opening TripMate again
reconciles its saved plan. Missed date alerts are not replayed as a burst after the
app restarts. This is a travel convenience feature, not an emergency alarm.

## Build a lab APK on Windows

Install Android Studio with the Android SDK, command-line tools, SDK platform 36,
build tools 36, and the NDK version requested by Flutter. Android Studio's bundled
JDK is suitable when supported by the project's Gradle version. Run:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V8"
flutter doctor -v
flutter doctor --android-licenses
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\Build-Android.ps1"
```

The script runs dependency resolution, analysis, tests and a debug APK build. Its
result is `build\app\outputs\flutter-apk\app-debug.apk`. Copy that APK to a phone
and install it, or connect a phone with USB debugging enabled and run
`flutter install --debug`.

`-NoPub` skips package downloads when dependencies are already resolved.
`-SkipChecks` skips analysis and tests only when those checks have just been run.
The default APK is for lab/device testing and uses the local Android debug signing
key. It is not a Play Store release. The Android application ID remains
`com.example.tripmate` to preserve existing install identity.

The Supabase redirect allowlist must include:

```text
com.tripmate.app://login-callback/**
```

Both Android and iOS register the `com.tripmate.app` authentication URL scheme.
This setting is additional to the `http://localhost:8080/**` web development
redirect. Google provider credentials belong in the Supabase provider settings,
not inside the app or Android manifest.

## Your own signed release

Create and keep your own keystore outside the project archive. For example, run
the following command in a terminal where the JDK's `keytool` is on PATH; it asks
for the passwords interactively:

```bat
keytool -genkey -v -keystore "%USERPROFILE%\tripmate-upload-keystore.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Copy `android/key.properties.example` to `android/key.properties`, then fill in
your keystore path, alias and passwords locally. The Gradle build uses this file
only when it exists. The release configuration does not silently fall back to a
debug signing key. Keep the keystore and the real properties file out of shared
zips and source control. Then run:

```bat
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\Build-Android.ps1" -Release
```

Public distribution needs a physical-device test pass and the relevant store
permission declarations, including background location if arrival alerts are
offered. No Play Store submission is performed by the build script.

## Device acceptance checks

Automated Dart tests cover scheduling calculations, account separation, changes,
completion/deletion, failure retries, explicit permission requests and small-screen
layout. Those tests use a fake native bridge; they do not prove delivery on a
physical Android phone. Before submission, check:

1. A date reminder a few minutes ahead fires with the app closed; tap it to open
   TripMate. Repeat with exact alarm permission denied and note Android's delay.
2. An activity lead-time reminder updates after its activity is edited. Completing
   or deleting it prevents the pending alert.
3. With a trip covering today, set an arrival area outside your current position,
   permit precise/background location, and enter the area. Check one notification,
   no duplicate on re-entry, and no new alert after completion or sign-out.
4. Deny notification, precise-location and background-location permissions one at
   a time. The UI must explain missing delivery capability without blocking trip
   editing or claiming an alert has fired.
5. Reboot with a future reminder saved, then confirm it is restored. Check Android
   settings after a phone OS update or battery restriction change.
6. Sign out of one account and sign in to a different account. The old account's
   alarms must no longer appear.

## Primary implementation references

- [Android alarm scheduling](https://developer.android.com/develop/background-work/services/alarms)
- [Android geofencing](https://developer.android.com/develop/sensors-and-location/location/geofencing)
- [Background location permissions](https://developer.android.com/develop/sensors-and-location/location/permissions/background)
- [Notification runtime permission](https://developer.android.com/develop/ui/views/notifications/notification-permission)
- [GeofencingClient reference](https://developers.google.com/android/reference/com/google/android/gms/location/GeofencingClient)
- [Flutter Android deployment and signing](https://docs.flutter.dev/deployment/android)
