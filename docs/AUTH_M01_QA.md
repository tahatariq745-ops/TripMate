# TripMate V7 Auth M01 — validation report

Historical report for the original M01 patch. The current password-recovery follow-up results are in `AUTH_M01_1_QA.md`.

Validated: 12 December 2026.

## Results

| Check | Result |
| --- | --- |
| `flutter analyze --no-pub` | PASS — No issues found |
| `flutter test --no-pub --reporter expanded` | PASS — 51 tests passed |
| Existing V7 regression cases | PASS — all 25 retained |
| New M01 authentication cases | PASS — 26 added |
| `flutter build web --no-pub` | PASS — release output built in `build/web` |
| Web compiler's Wasm compatibility dry run | PASS; a full Wasm deployment was not tested |
| Photographs | All 19 bundled image assets match the original V7 ZIP byte-for-byte |
| Expense math, trip models/forms/planner, map/nearby preview, theme/photo configuration | Relevant unchanged files match the original ZIP byte-for-byte |
| PowerShell apply/restore syntax | PASS using PowerShell 7.7.1 parser |
| Installer behavior in temporary project copies | PASS — preservation, idempotence, dependency insertion, rollback, conflict handling, and corrupt-payload rejection |

Test runtime: Flutter **3.47.7**, Dart **3.13.5**, `supabase_flutter` **2.18.5**, `gotrue` **2.27.3**, and `provider` **6.1.5+1**. The test environment was Linux. PowerShell scripts use syntax compatible with Windows PowerShell 5.1, but the final Windows application/install run remains a laptop check. The updater preserves the laptop's existing `pubspec.lock` and compatible dependency declaration.

## New test coverage

### `m01_auth_ui_test.dart` — 8 tests

- Registration input validation before a request is sent.
- Confirmation view for signup without a session; no premature entry to the account.
- Sign-in accepts an existing password without enforcing the newer signup policy.
- Incorrect credentials produce readable inline errors.
- Busy forms prevent duplicate submission.
- Unconfirmed login, resend, cooldown, and resend failure handling.
- Google/admin preview controls cannot bypass real authentication.
- Completing a request after disposing the form is handled safely.
- Dark layouts and confirmation scrolling at 320 × 568 and 390 × 844, with 1.3 text scale.

Several related assertions are grouped in the same test; the file contains eight executed cases.

### `m01_repository_test.dart` — 7 tests

- Actual adapter behavior with fake SDK interfaces; no network client is constructed.
- Signup response with user but no session requires confirmation.
- Sign-in requires a session; password whitespace is preserved.
- A timed-out mutation remains locked until its underlying future finishes.
- Expired sessions and account metadata are projected into the app model.
- Confirmation resend uses signup type and the configured callback.
- Profile updates send display metadata only; sign-out uses local scope.
- SDK errors and auth-stream errors become safe, human-readable failures.

### `m01_session_test.dart` — 9 tests

- Startup callback guidance survives an initial signed-out event.
- Pending confirmation does not authenticate the user.
- Expired-session refresh failure, retry, and recovery.
- Stream errors do not become uncaught exceptions.
- Local sign-out remains signed out if server revocation fails.
- Error mapping does not expose raw server response text.
- Restored accounts start without samples; same-user refresh/profile update keeps temporary drafts.
- Sign-out removes nested account routes and prevents data leaking to the next user.
- Live demo data is isolated; the real administrator route cannot open demo admin login.

### `m01_profile_test.dart` — 2 tests

- Real-account email is read-only; async name/avatar saving preserves existing temporary trips and favorites.
- A failed profile save at 320 × 568 in dark mode keeps the editor usable and preserves the old account values.

## Installer checks

Temporary copies of the original project were used to check these behaviors:

1. Existing compatible Supabase dependency, custom font declaration, font file, font configuration, photographs, local-photo manifest, lockfile, and expense math remain unchanged.
2. Reapplying the same update is a no-op and does not create another backup.
3. Backups are created beside the project, outside Dart's analysis scope.
4. Rollback restores the exact original file bytes and removes only files newly added by this update.
5. A missing Supabase dependency is inserted without replacing the rest of the YAML.
6. Rollback refuses to overwrite a file edited after installation.
7. A payload whose hash does not match the manifest is rejected before project changes.

## What has not been claimed

- Automated authentication tests use fakes. No real account was registered, no confirmation email was sent, and no live profile was modified during validation.
- Real hosted email delivery, confirmation links, and the project's current dashboard configuration still need the single-account laptop test in `AUTH_M01.md`.
- No Android APK/iOS build or native deep-link test was performed for this milestone. The release web build and Flutter widget tests passed.
- Database persistence, Google OAuth, password recovery, live weather/map services, and native notifications are not implemented by this patch.
- No claim of production readiness is made. Authentication is the first backend milestone; travel data remains temporary until its database milestone.
