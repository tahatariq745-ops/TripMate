# TripMate V7 — M01: email accounts

**M01.1 is now installed:** working password recovery is documented in `AUTH_M01_1.md`. The original installation commands below are for the first M01 update; use the M01.1 package instructions for the current recovery update.

This update connects the existing V7 interface to your Supabase project. It is the first backend milestone: real email registration, email confirmation, password sign-in, session restoration, sign-out, and account name/avatar metadata. Your travel screens, calculations, destinations, and photographs stay in place.

## What is connected now

- **Sign Up:** validates the form and calls Supabase Auth. With Confirm email enabled, the app shows **Check your email** and does not open the account until a session exists.
- **Sign In:** checks the email/password with Supabase. Incorrect passwords and unconfirmed addresses show readable messages.
- **Confirmation:** the SDK handles the confirmation callback; the screen also offers Back to sign in and a resend action with a 60-second cooldown.
- **Session:** the SDK retains the session in application/browser storage. The app listens for account changes. An expired saved session shows a refresh/retry screen rather than opening protected pages.
- **Sign out:** signs out of the current device/session, clears its temporary travel data, and removes the account's old navigation stack. A failed server-revocation request after local sign-out does not put the old account back on screen.
- **Profile:** name and avatar choice are saved as Supabase user metadata. Email is displayed read-only until we implement the separate secure email-change workflow.
- **Offline demo:** Explore demo remains separate from real accounts. Its sample trips never become a real user's trips.

## What still belongs to later milestones

Trips, expenses, itineraries, saved places, reminders, companions, and appearance settings are still kept in memory. **Travel changes clear on sign-out or app restart/page reload.** They are not uploaded to Supabase yet. The app tells signed-in users this on Home and Account.

Google sign-in, authenticated administrator roles, database tables with row-level security, trip synchronization, live weather, actual map services, and native notifications are later steps. The Google button is visibly unavailable in real-account mode. Password reset is connected by the M01.1 follow-up update; see `AUTH_M01_1.md`. No SQL needs to be run for email authentication: Supabase manages its own authentication users.

The original lab demonstration remains available through `lib/main_demo.dart`, including its explicitly labelled Google and administrator previews. It does not initialize Supabase or grant access to a real account.

## Apply to the existing Windows project

These commands are for **Command Prompt**, not a PowerShell prompt. If Flutter is running, press `q` in its terminal first. Save the update ZIP in Downloads.

```cmd
cd /d "%USERPROFILE%\Downloads\TripMate_V7"
powershell -NoProfile -Command "Expand-Archive -LiteralPath '%USERPROFILE%\Downloads\TripMate_V7_Auth_M01_Update.zip' -DestinationPath '%USERPROFILE%\Downloads\TripMate_V7_Auth_M01_Update' -Force"
powershell -NoProfile -ExecutionPolicy Bypass -File "%USERPROFILE%\Downloads\TripMate_V7_Auth_M01_Update\Apply-TripMate-Auth-M01.ps1" -ProjectPath "%USERPROFILE%\Downloads\TripMate_V7"
```

The installer verifies the update files, backs up each replaced file **outside** the project, and then copies only the listed code/tests/documentation. It adds `supabase_flutter: ^2.18.5` only if the dependency is missing. An existing compatible 2.x dependency is retained. It does not overwrite `pubspec.lock`, font settings, font assets, local photo settings, or image assets. It includes your already-configured public Supabase URL/key in a separate configuration file, so the earlier manual initialization in `main.dart` is superseded by the updated startup.

If it reports that the patch is already applied, proceed to verification. If it reports a missing or incompatible project, stop and copy that error rather than copying folders manually.

Then run these commands **one at a time** and stop if one reports an error:

```cmd
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome --web-port 8080 --no-pub
```

Do not run `flutter clean` or replace your project folder for this update. Your package cache can reuse the Supabase dependency you already installed.

## First real account test

Keep these Supabase settings that you already configured:

| Setting | Value |
| --- | --- |
| Email provider | Enabled |
| Allow new users to sign up | Enabled |
| Confirm email | Enabled |
| Site URL | `http://localhost:8080` |
| Redirect URL | `http://localhost:8080/**` |
| New password policy | At least 8 characters, uppercase, lowercase, number |

1. In the running app, choose Sign Up. Use your own full name, an email you can read, and a new password meeting the displayed requirements.
2. For the **first test with the default Supabase email service**, use the email belonging to your Supabase project owner account. The default service restricts delivery to organization team-member addresses and currently allows only two authentication emails per hour across the project. Ordinary friends' addresses will require custom SMTP in a separate step. Do not add app users as dashboard administrators to work around that restriction.
3. Choose **Create account**. Expect **Check your email**, rather than a signed-in dashboard.
4. Keep Flutter running on port 8080. Open the confirmation link in the **same Flutter-launched Chrome browser profile** used for registration. Flutter's debug Chrome can be separate from your usual Chrome. Copy the confirmation link into that debug browser if your email opens it elsewhere. Do not share the link or password in chat.
5. After confirmation, the app may open the account automatically. Otherwise use **Back to sign in** and enter the same email/password.
6. A new account should show your name and an empty trip list. You can still plan a trip to exercise the UI, but travel data is temporary in M01.
7. Open **Account → Edit profile**, change the name/avatar, and save. Refresh the page: the account identity should restore and the profile change should remain. Temporary trip data will clear on that reload.
8. Sign out. Try an incorrect password once: it should leave you on Sign In with an error. Then sign in with the correct password.
9. In Supabase **Authentication → Users**, verify that your account exists and has been confirmed. This account is separate from signing into the Supabase dashboard itself.

Session retention depends on the same application/browser storage remaining available. Refreshing an existing Chrome tab differs from quitting Flutter and launching a new temporary Chrome profile. A fresh debug profile may require signing in again even though session persistence is correctly implemented.

This milestone's confirmation callback is configured for the Chrome preview. Android can use email/password for an already confirmed account; native confirmation deep links will be configured with the next authentication step. We have not added Android/iOS deep-link settings in this update.

## If an account action fails

| Message or symptom | Next action |
| --- | --- |
| Email or password incorrect | Check the credentials; a Supabase dashboard login does not automatically create an app account. |
| Confirm your email | Use the inbox link, then sign in. Resend only if needed. |
| Email address not authorized / delivery restricted | First test with the project owner email. Custom SMTP is needed for other application users. |
| Project email limit reached | Wait before another signup/resend. Repeated clicks consume the same shared limit. |
| Confirmation link cannot finish signing in | Use the original browser profile. If the email is already confirmed, return to Sign In and use the password. Otherwise request a new confirmation link after the cooldown. |
| Request taking longer than expected | Keep the page open. A slow request may still complete; the app prevents a second authentication mutation while the original is unfinished. |
| Restoring your account | Connect to the internet and retry, or sign out of the device. An expired token is not treated as a usable session. |
| Port 8080 in use | Quit the earlier Flutter run before launching another. Keep the configured port instead of changing it at random. |
| A Flutter analysis/test error | Stop and send the **first error block**, including its filename and line. Do not only send the final “Some tests failed” line. |

## Where the implementation lives

| File | Responsibility |
| --- | --- |
| `lib/config/supabase_config.dart` | Public project URL/key and confirmation redirect. Optional `--dart-define` overrides are supported. |
| `lib/main.dart` | Initializes the SDK, restores account state, chooses the authenticated/demo/welcome screen, and removes old routes when the account changes. |
| `lib/auth/auth_repository.dart` | Small account model, result/error types, and interface used by real auth and test fakes. |
| `lib/auth/supabase_auth_repository.dart` | Actual `signUp`, `signInWithPassword`, `resend`, `refreshSession`, `signOut`, and metadata-update SDK calls. Translates server errors into safe UI text. |
| `lib/auth/auth_controller.dart` | Listens to session events and errors; manages expired-session retry and local-signout behavior. |
| `lib/screens/welcome.dart` | Existing onboarding, sign-in/signup forms, validation, loading state, confirmation view, and resend cooldown. |
| `lib/screens/dashboard.dart` | Account sign-out, profile editing, and the clear temporary-data notice. |
| `lib/data/demo_store.dart` | Existing in-memory travel state; now separates sample data from each real account and clears state at account boundaries. It stores no passwords or auth tokens. |
| `lib/main_demo.dart` | Explicit offline lab preview entry point. |
| `test/m01_*_test.dart` | New authentication, session, account-isolation, profile, and small-screen tests using fakes. |

In your own words for a viva: “The Flutter form first validates the input. It then sends the email and password to Supabase Auth through a separate repository. Supabase decides whether the credentials are correct. Our controller listens for a session and only then opens the signed-in screens. During signup, a returned user without a session means email confirmation is still needed, so we show the confirmation page. We clear the previous user's temporary travel data on sign-out or account change.”

Passwords are sent to Supabase Auth for verification; the Flutter travel store does not save them. The SDK stores the session needed to keep the user signed in. The publishable key identifies the client application; it is not an administrator key. Never put a service-role/secret key in the mobile app.

## Optional original lab preview

```cmd
flutter run -d chrome --web-port 8080 --no-pub -t lib/main_demo.dart
```

Quit the real app first so the port is free. The preview's Google/admin actions are labelled demos and do not create real accounts.

## Rollback

The installer prints the complete path to an external backup and a ready-to-run restore command. Run **that backup's** `Restore-TripMate.ps1` if you need to return to the pre-update code. The restore script refuses to overwrite source that you edited after installation. It does not remove your photographs/fonts or erase your Supabase account. Run `flutter pub get` after restoring.

## Technical references

- Supabase Flutter initialization: https://supabase.com/docs/reference/dart/initializing
- Email signup and null-session confirmation: https://supabase.com/docs/reference/dart/auth-signup
- Email/password login: https://supabase.com/docs/reference/dart/auth-signinwithpassword
- Session event/error handling: https://supabase.com/docs/reference/dart/auth-onauthstatechange
- v2 restoration behavior: https://supabase.com/docs/reference/dart/upgrade-guide
- PKCE browser/device requirement: https://supabase.com/docs/guides/auth/sessions/pkce-flow
- Default email service restrictions: https://supabase.com/docs/guides/auth/auth-smtp

The implementation targets **supabase_flutter 2.18.5**. The repository's GitHub main branch may describe a newer prerelease API, so this code uses the stable v2 `AuthResponse` and `AuthState.event/session` API. No live account was created during automated validation.
