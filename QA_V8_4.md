# TripMate V8.4 — final palette restoration

- Exact V8.2 theme recovered: page background #F7F5EF, surfaces #FFFDFA, border #DAD5C9, pale accent #E6EBD9; dark theme unchanged.
- V8.3 splash gradient, native splash artwork, launcher icon and startup behavior preserved.
- Android normal window background restored to #F7F5EF; the web browser theme colour matches the restored background while startup gradient remains.
- Offline dependency resolution with enforced lockfile: passed.
- Dart analyzer with fatal infos: no issues found.
- Flutter automated tests: 144 passed, zero failed. Includes updated palette assertions and existing gradient splash tests.
- All source behind authentication, API integration, cloud synchronization, and database migrations unchanged from V8.3.
- Physical device acceptance and native Android APK build are not performed for this version. Android 12+ initially shows a solid sage native splash before Flutter paints the gradient.
