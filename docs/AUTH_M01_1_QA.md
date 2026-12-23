# TripMate V7 Auth M01.1 — password recovery validation

Validated: 12 December 2026.

## Completed app checks

| Check | Result |
| --- | --- |
| Flutter analyzer | PASS — no issues found |
| Complete Flutter test suite | PASS — 76 tests |
| Original V7 tests | PASS — all 25 retained |
| Original M01 authentication tests | PASS — all 26 retained |
| New recovery tests | PASS — 25 added |
| Release web build | PASS — `flutter build web --no-pub` |
| Web compiler Wasm compatibility dry run | PASS — a separate full Wasm runtime deployment was not tested |
| Destination photographs | PASS — all 19 image files match the original V7 bytes |
| Travel behavior preservation | PASS — expense calculations, models, planner, trip workspace, Explore, themes, and local photo configuration remain byte-identical |

Environment: Flutter 3.47.7, Dart 3.13.5, supabase_flutter 2.18.5, gotrue 2.27.3, provider 6.1.5+1. The update adds no dependencies and does not replace the laptop's pubspec.yaml or lockfile.

## Recovery cases covered

The request form validates email, avoids duplicate submissions, uses neutral success wording, enforces a 60-second resend cooldown, and handles backend errors. The new-password form validates password policy and matching, preserves exact password text, handles save failures, and supports cancellation/sign-out.

Both new screens were exercised at 320 × 568 with text scale 1.3, dark mode, and a 230-pixel keyboard inset. Scrolling reaches the lower actions without an overflow. Existing regression tests also exercise the larger mobile viewport and the V7 navigation/calculations.

State tests require a real SDK recovery event or an unexpired matching saved record. They cover exact user/session binding, malformed or stale storage, session refresh, account changes, one-hour expiry, failed storage, serialized writes, late reads, and duplicate callback replay. No token or password is stored in the recovery UI record.

Controller/navigation tests cover required recovery authorization, completion notice and sign-out, late responses after another account or session is active, removal of protected routes, and a failed recovery link in a browser already signed in to another account. Adapter tests verify the recovery email redirect, intended SDK methods, exact password submission, and rejection of stale account responses.

## Installer verification

The PowerShell installer checks payload hashes and the expected M01 source before it changes files. The installer suite validates apply, preservation of untouched files, backup outside the project, idempotence, exact/repeated rollback, refusal to overwrite later edits, corrupt payload rejection, source conflicts, new-file collisions, missing M01 prerequisites, and folder/file collisions.

The final payload is tested with PowerShell 7.7.1 on Linux disposable project copies. The script uses Windows PowerShell 5.1-compatible syntax, but execution on the user's Windows laptop remains part of installation.

## Live verification still required

No real reset email was sent, no user's password was changed, and no live sign-in was attempted by the development environment. The owner must request the reset email, open it in the original Flutter Chrome profile, save a new password, and sign in. Email delivery and server-side policy are outside fake-based unit/widget tests.

No Android APK/iOS build or native deep-link test was performed here. This milestone supports the existing localhost:8080 Chrome preview and maintains the Flutter UI. Google authentication, persistent trip storage, live weather/maps, and notifications remain later milestones.

## Reproduce

```cmd
cd /d "%USERPROFILE%\Downloads\TripMate_V7"
flutter analyze --no-pub
flutter test --no-pub
flutter run -d chrome --web-port 8080 --no-pub
```
