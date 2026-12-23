# V8.2 verification — 20 December 2026

- Flutter SDK 3.47.7 / Dart 3.13.5, verified official SDK archive.
- Restored the existing dependency lockfile without edits.
- Dart analysis with fatal infos: no issues found.
- Full Flutter test suite: 141 passed, zero failed.
- Added foreground resume and 15-minute weather refresh regression, and map GPS coordinates / refresh tests.
- Replaced obsolete Google-button tests with email-only form assertions; retained existing OAuth adapter unit tests as historical compatibility checks.
- Live provider probe: Open-Meteo forecast API returned HTTP 200, current fields (15-minute interval), Asia/Karachi timezone and five days for Hunza. A single OpenStreetMap tile returned HTTP 200 with a valid PNG. This verifies endpoint access from the testing environment, not phone connectivity or permanent provider availability.
- V8.1 native splash and all Android resources, database SQL/configuration, email auth repository/controller, photos, bundled fonts and dependency lockfile unchanged.
- Existing Google OAuth server settings were not modified; the app hides the option and blocks new OAuth launches.

No complete updated APK build or physical Android acceptance was performed here. Build on the existing Windows laptop and follow START_HERE_V8_2.md to confirm the actual phone, account persistence, map tiles, GPS and live weather. Older QA documents refer to previous versions.
