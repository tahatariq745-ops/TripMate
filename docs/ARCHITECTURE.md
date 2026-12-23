# TripMate V8 implementation guide

TripMate is a Flutter mobile application. Chrome shows a constrained phone preview; Android is the native delivery target. The cream/forest interface, destination photographs, catalogue and existing trip features are retained.

## Source map

| Concern | Main files | What they do |
| --- | --- | --- |
| Startup and navigation | `lib/main.dart`, `lib/main_demo.dart` | Initialize Supabase, route verified accounts/recovery, isolate demo mode, load account data and schedule reminders. |
| Account UI | `lib/screens/welcome.dart`, `auth_recovery.dart`, `dashboard.dart` | Sign in/up, confirmation, password recovery, profile metadata and Google button. |
| Account logic | `lib/auth/auth_controller.dart`, `supabase_auth_repository.dart`, `password_recovery_state.dart`, `google_provider_settings.dart` | Verify SDK sessions, handle PKCE redirects and recovery, preflight Google provider availability and protect late account requests. |
| App model | `lib/models/travel.dart`, `lib/data/demo_store.dart` | Trip, destination, member, itinerary, packing, expense, reminder and transfer models; UI notifications. `DemoStore` retains its old name for compatibility but holds real account records in connected mode. |
| Serialization | `lib/data/travel_codec.dart` | Convert local `me` into the real account UUID, keep personal records separate, preserve calendar dates and UTC instants, compare canonical documents. |
| Persistence | `lib/data/travel_cache.dart`, `travel_sync.dart`, `cloud_repository.dart` | Account-scoped local cache, revision-checked synchronization, explicit conflict review, authenticated RPC calls and change subscriptions. |
| Collaboration | `lib/screens/cloud_features.dart` | Sync status, local/server conflict review, invitations, member management and recent shared activity. |
| Money | `lib/utils/expense_math.dart`, `lib/screens/expenses.dart`, `transfers.dart` | Integer-paisa equal splits, personal/shared separation, suggested repayments, recorded transfer confirmation and locked expense history. |
| Live conditions | `lib/services/weather_service.dart`, `location_service.dart`, `lib/screens/live_map_weather.dart`, `explore.dart` | Open-Meteo forecasts/cache, permission-aware GPS, OpenStreetMap tiles, curated destination markers and external directions. |
| Reminders | `lib/services/notification_service.dart`, `lib/screens/reminders.dart`, `android/app/src/main/kotlin/com/example/tripmate/TripMateReminders.kt` | Time/activity notifications, arrival geofences, permissions, persisted deduplication and restoration after reboot. |
| Database | `supabase/migrations/202612130001_tripmate.sql` | Tables, RLS, validated RPCs, revision checks, invitation/settlement rules and server-written activity logs. |
| Fonts | `assets/fonts`, `lib/theme/font_config.dart`, `pubspec.yaml` | Bundled Plus Jakarta Sans and DM Serif Display with their OFL licenses; no runtime font request. |

## Data path

An edit updates the existing UI model and queues a device-cache write. Sync fetches the latest account snapshot, checks revisions, sends changed shared/private/preferences documents and then refreshes server-owned metadata. A server change triggers a fresh authorized fetch; a periodic pull is the fallback. A failed connection retains the local draft. Concurrent changes require the user to choose a reviewed version; they are never merged by silently replacing a member's plan.

Trip dates are calendar dates. Activity/reminder timestamps are UTC instants on the wire and are shown in the device's local time. The current destination catalogue is in Pakistan, and server itinerary-date validation uses Asia/Karachi. Use the Pakistan device time zone when demonstrating these trips. International destination support would need a destination time-zone field and corresponding date-entry UI.

The SDK owns authentication token persistence. Trip cache files contain travel records, not passwords or copied tokens. An account switch clears the model before loading the next account's cache. Explicit sign-out removes the current account's local travel cache and OS reminders; it keeps already-synced server records. If unsynced work remains, sign-out asks before discarding it. Device storage is app/browser storage, not a separately encrypted vault; use your own device/browser profile.

## Collaboration rules

The creator is the organizer. Organizers may edit trip settings, invite/remove members and delete trips. Accepted members may collaborate on itinerary activities, packing tasks and shared expenses. Invitations match the signed-in account's confirmed email and expire after seven days; they are in-app invitations, not outgoing emails. A member referenced by shared money records or assigned tasks cannot be removed without resolving those references.

Shared changes are visible to current members. Personal expenses, reminders and preferences are private. A publicly editable profile field cannot grant administrator access. The old sample admin console is confined to explicit demo mode. Operational account/authentication logs are available to the project owner in the Supabase dashboard; the mobile app shows only that trip's shared activity history.

## Financial arithmetic

An amount is stored in paisa (Rs. 12.34 is integer 1234). Equal splitting uses integer division and assigns remaining paisa in the saved participant order. This keeps the sum of shares exactly equal to the expense. Adding a new group member never changes the participants of older expenses.

The expense balance is paid minus share. A confirmed outgoing transfer adds to that person's balance and subtracts from the recipient's balance. Pending/rejected transfers do not count. The server rejects overpayments and requires the recipient to confirm receipt (or directly record received money). Confirmed transfers store the IDs of the expenses they covered; those historical expenses are locked. New expenses remain editable until they are covered by a later confirmation. TripMate records payments made elsewhere; it does not transfer money.

## Live-service boundaries

- Weather is actual API data or an explicitly dated cached response. Only explicit offline demo mode uses a sample forecast. Forecasts are not a guarantee of safe travel conditions.
- The embedded map displays actual OSM tiles. Nearby suggestions are the curated Pakistan catalogue with existing relationships and calculated distances. This is not a nationwide business/places search service. Directions open Google Maps; there is no fake route line claiming road navigation.
- Android notifications and geofences need the permissions shown in the reminder screen. Web keeps reminder data but does not claim background phone notifications. No remote push-notification or email-delivery service is included.
- Shared-travel storage is PostgreSQL. The destination photos and fonts remain bundled assets; a separate Supabase Storage bucket is unnecessary for the current app, which has no user media-upload feature.

## Developer verification

`flutter analyze --no-pub` checks Dart analysis. `flutter test --no-pub` runs the original app/auth regressions and the V8 service, synchronization, permissions, money and small-screen tests. The database suite uses real PostgreSQL in PGlite and checks SQL authorization independently of fake Dart repositories. See `QA_REPORT.md` for actual results and explicit hosted/phone checks that remain.
