# TripMate V8 — verification record

**Verification date:** 13 December 2026. **Build:** 8.0.0+8.

This release extends the working V7 Auth M01.1 project. Existing email sign-in, confirmation and recovery remain. V8 adds connected travel data, collaboration, transfer records, live weather/maps and Android reminder delivery. The original offline demo remains a separate entry path.

## Executed checks

| Check | Observed result |
| --- | --- |
| Environment | Flutter 3.47.7 / Dart 3.13.5 on Linux. |
| Dependencies | Resolution succeeded, including the bundled-font configuration. |
| Static analysis | **No issues found** on the final integrated source. |
| Flutter tests | **137 tests passed**, including the final two regression cases; runtime 1 minute 55 seconds. |
| Web release | **Successful** on the final source; 173.4 seconds. JavaScript release build and Wasm dry-run compilation succeeded. |
| Database migration | 29 test groups passed on PGlite 0.6.3 / PostgreSQL 19.0; migration applied twice. |
| Portable SQL smoke test | 27 assertions passed locally, with synthetic fixtures rolled back. |
| Windows updater logic | 14 checks passed using PowerShell 7 on Linux. Scripts target Windows PowerShell 5.1 syntax; actual Windows execution was not performed here. |
| Photographs | All 19 image assets are byte-identical to the V7 M01.1 baseline. |
| Fonts | Plus Jakarta Sans and DM Serif Display binaries and OFL licenses included; no runtime font download. |
| Live weather endpoint | Open-Meteo responded HTTP 200 with the expected Pakistan time zone, units and five-day fields. |
| Public auth settings | Supabase responded HTTP 200; email enabled and Google disabled when checked. |
| Android APK | **Built and verified** from final source; debug APK, Android 7.0+, three architectures. Signature/CRC/manifest/content checks passed. Physical-phone delivery is untested. |

Both final application builds succeeded. The Android package is a lab/debug build; store publication and physical-device acceptance are separate steps.

## Automated coverage

The Flutter suite covers existing sign-in, signup, confirmation, recovery and session restoration; Google provider checks and verified-session navigation; account-scoped local caches; offline edits and durable retry; stale account requests; per-request authorization pinning; independent shared/private/preference revisions; explicit conflict resolution; deleted/revoked trip access; invitation/member UI; and expense locks received without a shared revision change.

Money tests cover integer-paisa splits, participant-order rounding, balance conservation, confirmed-transfer adjustments and locked history. Weather/map tests cover response validation, cache freshness, failure/retry, permission states and saving a curated place to an existing trip. Reminder tests use a fake native bridge to verify schedule calculations, account changes, completion/deletion, permission requests and retry behavior.

Connected profile, invitations, trip editing, expense lists and reminders are tested at mobile widths, including **320 × 568** and **390 × 844**, dark mode and larger text. A final expense-list regression found a heading action overflowing at 1.6× text; a wrapping layout corrected it without reducing text size or relaxing the test.

Unit/widget tests deliberately use fake repositories/native bridges. They do not establish actual Google consent, hosted deployment, remote-device synchronization, GPS accuracy or operating-system notification delivery.

## Database checks and deployment status

Seven tables store shared trips, membership, personal records, preferences, invitations, settlements and activity history. All have row-level security. Validated authenticated RPCs perform writes; direct client table mutations are denied. Owners control settings, membership and deletion; members collaborate on itinerary, shared checklist and shared expenses. Personal expenses and reminders remain private.

SQL tests cover owners/members/outsiders, unconfirmed/anonymous accounts, denied writes, stale revisions, safe retries, private data isolation, invitation permissions, amount validation, deterministic splits, recipient-only transfer confirmation, overpayment rejection, expense locks and cascade deletion.

The migration shared for installation has SHA-256:

```text
07cc75debe904e05e8a7a8b6ce602fd678de01104a0d628d0e80c2422a263945
```

**Hosted status:** the user ran the supplied migration on 13 December 2026 and explicitly confirmed **“Success. No rows returned.”** This build session did not execute it or independently inspect the hosted tables. The connected Supabase account exposed only an older inactive Travelmate project, and read-only requests for the app's current project `bdexwvyxjjqmgzbclwgp` returned permission denied. No project was modified through the connector. The SQL installation step is complete based on that user confirmation. Run the real-account acceptance checks in `SETUP.md`.

Local PostgreSQL verification is not a claim about the hosted server version or Realtime configuration. The portable transactional smoke script is included for an optional hosted verification.

## Installer checks

Checks used a copy of the working M01.1 project in a path with spaces: installation; unchanged images/catalogue/lockfile; repeat application; exact rollback; later code/font edit protection; custom font preservation; refusal to overwrite unexpected edits; manifest/payload/restore checksum failures; symbolic-link and dangling-link rejection; and iOS callback configuration install/restore.

The backup stays outside the Flutter project. Source rollback does not delete hosted data. The updater preserves the existing lockfile until `flutter pub get` resolves new packages locally. Generated plugin registrants and machine-specific build settings are excluded from the payload.

## Checks requiring your accounts or phone

1. Run the two-account persistence, invitation, privacy and conflict checks in `SETUP.md` against the user-installed database.
2. Configure Google OAuth in Google Cloud and Supabase; complete a real sign-in/cancel/sign-out flow on Chrome and Android.
3. Add the native callback allow-list entry; test Android email confirmation/recovery.
4. On a physical Android phone, test a timed notification, activity edits, background arrival geofences, reboot and sign-out cancellation.
5. Exercise map tiles, GPS denial/retry, external directions and weather on the actual phone/network.
6. For public distribution, configure production redirects, suitable email delivery, a protected release signing key and required store permission declarations. No app-store publication is performed.

## Product boundaries

- Transfers acknowledge payments made outside TripMate; the app does not process money. Invitations appear inside the app and do not send email.
- Nearby places come from the curated catalogue with coordinate distances, not a live Places API. Directions open Google Maps.
- Live weather and tiles require connectivity. Saved weather is labelled; full offline map regions are not downloaded.
- Native scheduled/background arrival alerts are Android-only. Chrome and iOS retain reminder records without claiming Android notification delivery.
- Geofences need Google Play services and permissions; battery policy/force-stop can delay or prevent alerts. The reminder bridge uploads no continuous location trail.
- Initial sign-in and first cloud download require internet. Cached records are account-scoped and removed on explicit sign-out. The cache is not an encrypted vault.
- Current destinations use Pakistan calendar rules. International destinations would require an explicit destination time-zone model.
- Recent shared activity is visible in the app. Operational Auth/API/database logs remain in Supabase; no centralized crash service is configured.
- Existing photo attribution and the labelled Naran fallback are retained. No new licence is claimed for user-supplied photographs.

## Reproduce verification

```bat
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build web --release --no-pub
powershell -NoProfile -ExecutionPolicy Bypass -File ".\tools\Build-Android.ps1"
```

Optional database tests, with Node.js installed:

```bat
cd supabase\tests
npm ci
npm test
```

Read `docs/ARCHITECTURE.md` for the implementation map and `SETUP.md` for installation and real-account acceptance steps.
