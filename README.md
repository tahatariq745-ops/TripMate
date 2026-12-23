# TripMate — Your Smart Travel Companion

**Plan Better. Travel Together. Explore More.**

TripMate is a cross-platform travel planning mobile application developed using Flutter and Supabase. It provides travellers with a centralized platform to discover destinations, organize trips, collaborate with friends, manage expenses, explore interactive maps, and access live weather information.

The application focuses on tourism within Pakistan, combining a modern user interface with real-world API integration, cloud-based authentication, persistent data storage, and intelligent trip management.

**Version:** V8.5  
**Primary Platform:** Android  
**Development Preview:** Flutter Web (Chrome)  
**Project Type:** Mobile Computing Semester Project

---

## Project Information

| Information | Details |
|---|---|
| University | Air University, Islamabad |
| Course | Mobile Computing |
| Instructor | Ms. Roomana Maroof |
| Group Number | 15 |
| Project Name | TripMate |

### Group Members

| Name | Roll Number |
|---|---|
| Muhammad Taha Tariq | 2502077 |
| Muhammad Abdullah | 2504637 |
| Muhammad Mahad | 2502075 |

---

## Project Objective

Planning a trip often involves managing multiple applications for weather forecasts, navigation, budgeting, itineraries, and reminders.

TripMate addresses this problem by bringing these essential travel-related functionalities together within one mobile application.

The primary objectives are to:

- Simplify personal and group trip planning.
- Promote tourism and destination discovery within Pakistan.
- Improve coordination between travelling companions.
- Provide real-time weather and geographic information.
- Manage travel budgets and expenses efficiently.
- Securely store and synchronize user data across devices.

---

## Key Features

### 1. User Authentication

- Secure email-based registration and login.
- Email verification through Supabase Authentication.
- Password validation and password recovery.
- Persistent authentication sessions.
- User profile and account management.
- Secure sign-out functionality.

### 2. Destination Discovery

- Explore 18 curated travel destinations across Pakistan.
- High-quality bundled destination photographs.
- Destination descriptions and geographic information.
- Category-based browsing and search.
- Save favourite destinations.
- Discover nearby attractions and add them to existing trips.

### 3. Trip Planning

- Create individual and group trips.
- Step-by-step trip creation.
- Select destinations, travel dates, purpose, and budget.
- Organize activities using an itinerary.
- Monitor upcoming trips and trip progress.
- Create and manage packing checklists.

### 4. Group Collaboration

- Invite registered travellers to group trips.
- Accept or decline trip invitations.
- Manage trip participants.
- Collaboratively organize itineraries and packing tasks.
- Synchronize shared travel information through Supabase.
- View supported trip activity records.

### 5. Expense Management

- Record personal and shared travel expenses.
- Categorize expenses.
- Monitor planned budgets and recorded spending.
- Calculate individual contributions and outstanding balances.
- Split expenses between selected trip members.
- Record and confirm expense settlements.

All monetary calculations use integer paisa values to reduce rounding inconsistencies during expense splitting.

TripMate records settlements between users; it does not process actual bank transactions or transfer money.

### 6. Live Weather Integration

- Real-time weather information from Open-Meteo.
- Current destination temperature and weather conditions.
- Five-day weather forecast.
- Weather information for the selected destination or captured device location.
- Automatic weather refresh while the weather interface is visible.
- Clearly labelled cached weather information when connectivity is unavailable.

### 7. Interactive Maps and GPS

- Interactive maps powered by OpenStreetMap.
- Destination and attraction markers.
- Map zooming and navigation.
- Permission-based access to the device's GPS location.
- Nearby destination suggestions from the curated travel catalogue.
- External navigation and directions through Google Maps.
- Save selected attractions to a trip itinerary.

### 8. Smart Reminders

- Date-based and time-based reminders.
- Activity reminders.
- Location-based arrival reminders on supported Android devices.
- Native Android notifications.
- Permission-aware notification and location handling.

Background notifications and arrival alerts depend on Android permissions, device settings, and operating system limitations.

### 9. Cloud Storage and Synchronization

- Persistent user accounts and saved trips.
- Cloud-based storage using Supabase PostgreSQL.
- Synchronization of shared trip information.
- Account-specific preferences and personal records.
- Local caching for temporary connectivity limitations.
- Revision-based conflict detection for concurrent trip changes.

### 10. User Interface and Experience

- Mobile-first responsive layouts.
- Native and animated Flutter splash screens.
- Modern cream, forest-green, and gold colour palette.
- Light and dark appearance modes.
- Smooth navigation and screen transitions.
- Custom bundled fonts.
- Form validation and user-friendly error messages.
- Offline sample mode for exploring the application's functionality.

---

## Technology Stack

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform application development |
| Dart | Primary programming language |
| Kotlin | Native Android notification integration |
| Supabase | Backend-as-a-Service |
| PostgreSQL | Relational and JSONB database storage |
| Supabase Authentication | Registration, login and session management |
| Supabase Realtime | Shared data synchronization |
| Provider | Application state management |
| Open-Meteo API | Live weather and forecasts |
| OpenStreetMap | Interactive map data |
| Flutter Map | Map rendering and interaction |
| Geolocator | GPS and location permissions |
| Shared Preferences | Local settings and caching |
| Git and GitHub | Version control and team collaboration |

---

## System Architecture

TripMate follows a client-server architecture in which the Flutter application communicates with Supabase for authentication and persistent data management. External services provide live weather and map information.

```mermaid
flowchart TD
    A[TripMate Flutter Mobile App] --> B[Application State and Services]
    B --> C[Supabase Authentication]
    B --> D[Supabase Database and Realtime]
    B --> E[Open-Meteo Weather API]
    B --> F[OpenStreetMap]
    B --> G[Native Android Notifications]
    B --> H[Local Cache and Preferences]
    D --> I[(PostgreSQL Database)]
    C --> I
```

The application separates presentation, application logic, data management, and external service integration to improve maintainability and organization.

---

## Database Design

TripMate uses a hybrid relational and JSONB approach within PostgreSQL.

| Table | Purpose |
|---|---|
| `auth.users` | Registered user accounts managed by Supabase Authentication |
| `tm_trips` | Trip information, itineraries, packing tasks, and shared expenses |
| `tm_members` | Trip membership and user roles |
| `tm_private_data` | Private expenses and reminders |
| `tm_preferences` | User preferences and favourite destinations |
| `tm_invitations` | Group trip invitations |
| `tm_settlements` | Recorded expense settlements |
| `tm_activity_log` | Server-recorded trip activity events |

JSONB documents are used to store interconnected trip information, while relational tables maintain user relationships, access permissions, and collaboration records.

The database supports persistent storage, authorized data retrieval, server-side validation, and synchronization between participating users.

---

## Security

TripMate incorporates several security mechanisms:

- Supabase-managed email authentication.
- Email verification before authorized account activities.
- Password validation and password recovery.
- Secure session management through the Supabase SDK.
- HTTPS communication with the cloud backend.
- PostgreSQL Row Level Security (RLS).
- User-specific access to personal records.
- Membership-based access to shared trip information.
- Server-side validation of supported database operations.
- Separation of public client configuration and privileged backend credentials.

Passwords are managed by Supabase Authentication rather than being stored directly by the Flutter application's trip database.

---

## Project Structure

```text
TripMate/
|
+-- android/                 Native Android configuration
+-- ios/                     iOS platform configuration
+-- assets/
|   +-- images/              Destination photographs
|   +-- fonts/               Bundled typography
|
+-- lib/
|   +-- auth/                Authentication logic
|   +-- config/              Backend configuration
|   +-- data/                Data storage and synchronization
|   +-- models/              Application data models
|   +-- screens/             Application screens
|   +-- services/            Weather, location and notifications
|   +-- theme/               Colours, fonts and styling
|   +-- utils/               Utilities and expense calculations
|   +-- widgets/             Reusable UI components
|   +-- main.dart            Application entry point
|
+-- supabase/
|   +-- migrations/          Database schema and security policies
|   +-- tests/               Database verification
|
+-- test/                    Flutter automated tests
+-- docs/                    Technical documentation
+-- tools/                   Supporting development scripts
+-- web/                     Flutter web configuration
+-- pubspec.yaml             Dependencies and asset configuration
+-- pubspec.lock             Dependency version lock
+-- README.md                Project documentation
```

---

## Installation and Setup

### Prerequisites

Install the following software before running TripMate:

- Flutter SDK
- Dart SDK, included with Flutter
- Git
- Visual Studio Code or Android Studio
- Android SDK for native Android builds
- Google Chrome for web development preview

The project requires a Flutter SDK compatible with the Dart version specified in `pubspec.yaml`.

### 1. Clone the Repository

```bash
git clone https://github.com/tahatariq745-ops/TripMate.git
```

### 2. Open the Project Directory

```bash
cd TripMate
```

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Check the Flutter Environment

```bash
flutter doctor -v
```

### 5. Run the Application

For the Chrome development preview:

```bash
flutter run -d chrome --web-port 8080
```

For a connected Android device:

```bash
flutter devices
flutter run
```

An internet connection is required for authentication, cloud synchronization, and live external services.

---

## Building the Android APK

To generate an Android APK for demonstration and testing:

```bash
flutter build apk --debug
```

The generated APK will be available at:

```text
build/app/outputs/flutter-apk/app-debug.apk
```

This APK can be transferred to a compatible Android phone for installation and demonstration.

The debug APK is intended for academic and development testing rather than Google Play Store distribution.

---

## Backend Configuration

The Supabase client configuration is located in:

```text
lib/config/supabase_config.dart
```

The application uses a Supabase project URL and publishable client key.

Existing TripMate users do not need to recreate the database or rerun the database installation migration.

For an independent deployment, configure a separate Supabase project, its authentication settings, authorized redirect URLs, and the supplied database migration.

Never include database passwords, service-role keys, private signing keys, or other privileged credentials in the repository.

---

## Testing and Quality Assurance

TripMate includes automated tests covering supported application functionality, including:

- Authentication and form validation.
- Application navigation.
- Splash screen behavior.
- Responsive mobile layouts.
- Light and dark modes.
- Trip management.
- Expense calculation and splitting.
- Data serialization and synchronization.
- Weather response processing.
- GPS and location permission handling.

Run static analysis:

```bash
flutter analyze
```

Run automated tests:

```bash
flutter test
```

Native Android permissions, external API availability, and notification delivery should additionally be verified on a physical device.

---

## Future Enhancements

Potential future improvements include:

- International destination catalogue.
- Additional languages.
- Google and other social authentication providers.
- Hotel and transport booking integration.
- AI-assisted itinerary recommendations.
- Advanced route planning.
- Expanded offline map capabilities.
- Public application store distribution.

---

## References and Credits

- Flutter: https://flutter.dev/
- Dart: https://dart.dev/
- Supabase: https://supabase.com/
- PostgreSQL: https://www.postgresql.org/
- Open-Meteo: https://open-meteo.com/
- OpenStreetMap: https://www.openstreetmap.org/
- Flutter Map: https://docs.fleaflet.dev/
- GitHub: https://github.com/

Destination photograph acknowledgements are documented in `IMAGE_CREDITS.md`, and bundled font credits are available in `docs/FONT_CREDITS.md`.

---

## Acknowledgements

We would like to thank our instructor, Ms. Roomana Maroof, for her guidance throughout the Mobile Computing course.

TripMate was developed as a semester project to demonstrate practical understanding of mobile application development, user interface design, database management, authentication, API integration, cloud synchronization, and collaborative software development.

---

**Developed by Group 15 — Air University, Islamabad**

**TripMate | Plan Better. Travel Together. Explore More.**
