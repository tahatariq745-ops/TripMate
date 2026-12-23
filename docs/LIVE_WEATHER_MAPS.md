# Live weather, maps and foreground GPS

## What is connected

Signed-in TripMate screens request Open-Meteo forecasts for the selected catalogue destination and show real OpenStreetMap raster tiles. The catalogue still supplies the destination descriptions and the curated nearby attractions. Nearby results are not a claim that all businesses or attractions in an area have been searched.

Offline demo mode remains available for classroom previews. Its coordinate diagram and sample weather are explicitly labelled. The signed-in screens never substitute those sample temperatures for a failed API response.

## Files

| File | Responsibility |
| --- | --- |
| `lib/services/weather_service.dart` | HTTPS forecast request, response validation, weather descriptions, packing suggestions, device cache and recoverable failures. |
| `lib/services/location_service.dart` | One foreground location request, explicit permission handling and actionable failures. |
| `lib/screens/live_map_weather.dart` | Live forecast page, compact weather summary, actual map, markers, GPS control, selected destination, attribution and external directions. |
| `lib/screens/explore.dart` | Chooses live or demo screens, preserves catalogue/details/nearby UI and existing Save to Trip flow. |
| `lib/utils/nearby.dart` | Great-circle distances, 65 km radius filtering and nearest-first ordering for catalogue attractions. |
| `test/v8_weather_map_test.dart` | API parsing, cache expiry, failures, GPS permissions, directions and small-screen UI tests. |

## Weather behaviour

The API request asks for current temperature, apparent temperature, humidity, wind speed and weather code, plus five daily high/low temperatures, weather codes and precipitation probabilities. Units are Celsius and kilometres per hour. Unix timestamps are converted using the destination's returned UTC offset; the forecast page labels the destination timezone.

A successful response is cached on the device for 15 minutes. Cards for the same location share an in-flight request. Refresh bypasses the fresh cache. If a refresh fails, a saved forecast less than 24 hours old can still be shown, with an explicit saved-data warning and retrieval time. Older saved forecasts are not displayed as current weather. Bad coordinates, unsupported units, malformed arrays and invalid numeric values produce a retry state.

The visible weather credit links to Open-Meteo. The free endpoint currently supports educational/non-commercial use without an API key. Review the provider's current terms before a commercial or higher-volume release:

- https://open-meteo.com/en/docs
- https://open-meteo.com/en/terms

## Map and location behaviour

Map tiles use `https://tile.openstreetmap.org/{z}/{x}/{y}.png`. The native app identifies itself as `com.example.tripmate`; browsers supply their usual User-Agent and Referer. The flutter_map network provider uses its built-in HTTP-aware tile cache. Only the visible viewport is requested; TripMate does not offer bulk downloads or offline map-area downloads. OpenStreetMap attribution remains visible below the map, outside the scrolling details.

The GPS button requests permission only after a tap. TripMate obtains one foreground position and shows its timestamp and reported accuracy. It does not start background tracking through this service. Denied permission, permanently denied permission, disabled location services and timeout each have recovery guidance. Location on the web requires HTTPS or localhost and the browser's permission.

Selecting a pin, nearby attraction or destination dropdown updates the selected coordinates. Save to Trip uses the existing date/time itinerary flow. Nearby distances and distance from the device are straight-line estimates. Directions explicitly opens Google Maps; it does not draw an invented road route. A device origin is included only if the user has requested their location in that map screen.

References:

- https://operations.osmfoundation.org/policies/tiles/
- https://docs.fleaflet.dev/
- https://pub.dev/packages/geolocator

## Verification

The automated suite uses injected HTTP and location gateways, so no real user location or external API is needed to run tests. It covers destination-specific requests, five-day parsing, timezone conversion, cache reuse/expiry, rate limiting, incomplete data, permission denial, timeouts, directions URLs and 320 × 568 layouts at enlarged text in dark mode. Original offline-map tests still pass.

A separate live request to the Open-Meteo endpoint returned HTTP 200, the Asia/Karachi timezone, Celsius/kmh units and five forecast dates during implementation. Actual GPS permission behaviour, tile loading and the external Google Maps handoff still need a final device/browser check because automated tests deliberately avoid requesting the user's location.

On the laptop, use the project's usual `flutter run -d chrome --web-port 8080` command. Sign in, open a destination's weather page, refresh it, then open Map. Test pan/zoom, a different destination, Save to Trip, GPS permission denial and permission approval, and Directions. An Android device check is required for native location permissions.
