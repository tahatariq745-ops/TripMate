# TripMate V8 — start here

**Your V7 email account and recovery flow are retained.** V8 adds cloud travel data, group collaboration, transfer records, real weather/maps and Android reminder delivery. Use the existing TripMate project when applying the small update package. A complete source ZIP is also supplied for a separate clean folder.

## 1. Install the source

### Recommended: update your existing V7 folder

Download `TripMate_V8_Update.zip` into Downloads. Open **Command Prompt** and run:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V7"
powershell -NoProfile -Command "Expand-Archive -LiteralPath '%USERPROFILE%\Downloads\TripMate_V8_Update.zip' -DestinationPath '%USERPROFILE%\Downloads\TripMate_V8_Update' -Force"
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\Downloads\TripMate_V8_Update\Apply-TripMate-V8.ps1" -ProjectPath "%USERPROFILE%\Downloads\TripMate_V7"
```

The installer checks the payload, creates a backup **outside** the Flutter project, preserves your photographs and existing font customization, and updates source/dependencies. If it reports a source file has unexpected edits, it stops before replacing project files. Do not delete your project to bypass this; keep those edits for review, or use the complete ZIP in a separate folder.

The update folder containing `payload` is not the app project. Open your actual project in VS Code:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V7"
code .
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
```

The first `pub get` downloads the new packages, so it needs internet. After successful installation, use `--no-pub` for analysis, tests and runs. This build was developed with Flutter 3.47.7 / Dart 3.13.5; the project requires Dart 3.13.5 or a compatible later 3.x SDK.

### Alternative: complete source ZIP

Extract `TripMate_V8_Complete.zip` to Downloads. The Flutter root is `Downloads\TripMate_V8` and contains `pubspec.yaml`, `lib`, `assets`, `android`, `web`, `test` and `supabase`. Run the same Flutter commands from that folder. Do not copy an update's `payload` folder as a new standalone app.

## 2. Install the database once

**Completed in this conversation:** on 13 December 2026 you confirmed “Success. No rows returned” after running the supplied script. **Skip to section 3.** The installation instructions below are retained for another project or a fresh setup.

The Supabase connector became available, but its account could access only an older inactive Travelmate project. The working app uses project `bdexwvyxjjqmgzbclwgp`; read-only checks for it returned permission denied. **The V8 migration was tested locally; the user confirmed its successful execution in the SQL Editor on 13 December 2026.** This build session could not independently inspect its hosted result and made no hosted changes through the connector. Use that exact current project for any remaining verification.

1. Open [your TripMate SQL Editor](https://supabase.com/dashboard/project/bdexwvyxjjqmgzbclwgp/sql/new).
2. In Command Prompt, from your Flutter project, copy the entire migration to the clipboard:

```bat
powershell -NoProfile -Command "Get-Content -Raw '.\supabase\migrations\202612130001_tripmate.sql' | Set-Clipboard"
```

3. Paste into a **new SQL query**, then press **Run**. This creates the seven `tm_` tables, access policies, functions and indexes in one transaction. It does not delete existing accounts or unrelated tables. The same migration is safe to rerun.
4. In Table Editor, check for `tm_trips`, `tm_members`, `tm_private_data`, `tm_preferences`, `tm_invitations`, `tm_settlements` and `tm_activity_log`.
5. Run this read-only verification query in a separate SQL query:

```sql
select tablename, rowsecurity
from pg_tables
where schemaname = 'public' and tablename like 'tm\_%' escape '\'
order by tablename;
```

All seven rows should show `rowsecurity = true`. Do not turn it off to fix a client error.

`tm_load()` requires a signed-in user token. Running it directly in the SQL Editor without user claims intentionally returns `TM_AUTH_REQUIRED`; that is not a broken installation. The app supplies the user session correctly.

If the app says **Database setup needed**, install this migration and tap **Sync now**. Do not put a service-role key or database password into Flutter.

For a developer-level server test, `supabase/tests/hosted_smoke.sql` runs synthetic account/permission assertions inside a transaction and rolls back its fixtures. Read it before running. The app's first real-account test below is still required.

## 3. Keep the laptop redirect and add the Android redirect

In Supabase → **Authentication → URL Configuration**:

- Keep Site URL: `http://localhost:8080`
- Keep redirect: `http://localhost:8080/**`
- Add redirect: `com.tripmate.app://login-callback/**`

Save changes. The Android application already includes the matching callback configuration. The browser app returns to its current origin; the Android app returns to the app scheme. A future hosted web address must also be added to the Supabase allow-list.

For email confirmation/recovery in Chrome, open the link in the **same browser profile** where you requested it. PKCE stores a verifier there. For Android recovery, request the email from the Android app and let the email link reopen that app.

## 4. Enable Google sign-in

The live project's public auth settings showed **Google disabled** and **email enabled** during verification. The Flutter implementation is ready, but your Google/Supabase account configuration is still required.

Follow [docs/GOOGLE_SETUP.md](docs/GOOGLE_SETUP.md). It contains the exact Google Cloud and Supabase steps. The key distinction:

- Google's authorized redirect URI is `https://bdexwvyxjjqmgzbclwgp.supabase.co/auth/v1/callback`.
- Supabase's application redirect URLs are the localhost and Android URLs above.
- The Google client secret belongs in the **Supabase Google provider settings**, never in Dart code or the ZIP.
- While the Google app is in testing, add your group members as test users if required by the selected audience/configuration.

Google uses browser OAuth on Android and Chrome. It does not use a fake account chooser. Opening the browser does not mark a user signed in; only the verified returned session does. Until provider setup is complete, tapping Google shows an explanatory message and keeps email sign-in available.

## 5. Start the app

From your existing project:

```bat
cd /d "%USERPROFILE%\Downloads\TripMate_V7"
flutter run -d chrome --web-port 8080 --no-pub
```

If you chose the complete ZIP, change `TripMate_V7` to `TripMate_V8`. Keep port **8080** for your current redirect configuration. If another Flutter run is still open, press `q` in its terminal before starting this one.

Sign in with your existing confirmed email account. Your old V7 prototype trips were temporary; V8 starts with your actual cloud trips, or an empty state when none exist. It never uploads sample Taha/Abdullah/Mahad records into your real account. The explicit **offline demo** remains available separately for classroom demonstrations.

## 6. Check persistence and collaboration once

1. Create a small trip. Wait for **All changes saved** on the home/sync card.
2. Reload Chrome. The trip, saved places and appearance preference should remain.
3. Add an activity, a packing item, a personal expense and a reminder. Reload again.
4. Create a group trip. In **Members**, invite a friend's exact TripMate account email.
5. Your friend signs in on a different browser profile/device, opens **Trip invitations**, and accepts. Invitations are inside the app; no invitation email is sent.
6. Add a shared expense and verify both members see it. Your personal expense/reminder must remain private.
7. Record a real test transfer outside TripMate only if appropriate; for a classroom simulation label the note clearly. Sender records it, recipient confirms receipt. Check that balances reconcile and the covered expense becomes locked.
8. Make different edits to the same shared plan from two devices. The app should require **Review changes**, letting you compare and explicitly choose a version.
9. Disconnect internet, make an edit, then reconnect and tap **Sync now**. Keep the account signed in while changes are pending. Signing out explicitly removes local private drafts after confirmation.

The app refreshes shared updates through Supabase change notifications and checks periodically while open. It does not claim instantaneous offline collaboration. It keeps last-saved records on the device, but an initial sign-in and a first data download need internet.

## 7. Weather, map and GPS

No weather or OSM map key is needed for this educational build.

- Open a destination's weather screen. It requests actual Open-Meteo current conditions and five days, displays timestamps/attribution and offers retry.
- Weather has a 15-minute cache and can display explicitly labelled saved data up to 24 hours old when offline. It never invents a fresh forecast when a request fails.
- Maps display actual OpenStreetMap tiles, pins and the existing curated nearby attractions. Directions open Google Maps. Nearby catalogue distances are not road travel times.
- Tap **My location** to request GPS permission. No startup location prompt is required. Chrome uses localhost's permitted local-development context; a deployed web app needs HTTPS for location permission.
- Map tiles need connectivity; the app does not download full offline regions. The destination photos and fonts are bundled and remain available offline.

Open-Meteo's public service and OSM's standard tiles have usage policies. The supplied configuration is appropriate to a small educational demonstration, not an unlimited traffic/commercial hosting commitment. See [docs/LIVE_WEATHER_MAPS.md](docs/LIVE_WEATHER_MAPS.md) for attribution and service references.

## 8. Android reminders and APK

See [docs/ANDROID_NOTIFICATIONS.md](docs/ANDROID_NOTIFICATIONS.md) for the actual Android implementation, permission steps and build details.

Date/time and activity reminders are scheduled through Android. Arrival reminders use background geofencing and require appropriate location permissions and Google Play services. Enable these through the reminder screen; the app explains the request before opening system settings. Completing/deleting a reminder, deleting its trip or signing out updates/cancels its scheduled alerts.

Chrome and iOS keep reminder records but do not provide the Android notification bridge. Web testing alone does not prove phone notification delivery. A physical Android check is required for notification permission, exact-alarm availability, force-stop/battery behavior and arrival geofences.

The separately supplied `TripMate_V8_Android_Debug.apk` is already compiled and signed for lab/device testing. It supports Android 7.0 or later and includes arm64, 32-bit ARM and x86-64. Its 177.1 MB size includes debug runtimes and all three architectures. It is not a Play Store release. Transfer it to your phone and open it to install, approving installation from your chosen file/download app when Android asks.

To build on your laptop once Android Studio/SDK and Java are set up:

```bat
flutter doctor -v
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\Build-Android.ps1"
```

Use `flutter devices` then `flutter run -d DEVICE_ID --no-pub` for a connected phone. A store release needs your own protected signing key and the release settings documented in the Android guide. This delivery does not publish anything to an app store.

## 9. Accounts and logs

- Shared trip history: **Trip → Activity**. The server records the latest shared actions shown by the app, without private expense/reminder contents.
- Auth users and sign-in events: Supabase **Authentication → Users/Logs**.
- API/database troubleshooting: Supabase **Logs Explorer**. Error messages in the mobile app intentionally avoid tokens, raw SQL and secret credentials.
- Email delivery to users outside the project's allowed development recipients may require custom SMTP in Supabase. Do not repeatedly resend confirmation emails when the provider is limiting them. See [Supabase SMTP guidance](https://supabase.com/docs/guides/auth/auth-smtp). Google OAuth can be tested once its provider is configured without building a separate password-email delivery service.
- Before public distribution, complete provider setup, production SMTP if using public email signup, release signing and a two-account physical-device acceptance run. The detailed QA report separates implemented code from checks requiring your accounts/devices.

## 10. Project files and rollback

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) to understand which file implements each feature, and [QA_REPORT.md](QA_REPORT.md) for verification evidence. The `supabase` folder explains tables, policies and RPCs.

The updater prints an external backup path and a rollback command. Use that copy of `Restore-TripMate.ps1` to restore source. It refuses to overwrite files changed after installation. Source rollback does not delete your hosted tables or cloud trips; no destructive database rollback script is included.
