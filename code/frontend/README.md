# Thapar Auto: Flutter app

One Dart codebase for Android and the web (iOS builds too, untested).

- **Students:** live campus map, "Where to?", Shared (Rs 10/seat) or Private (Rs 40) rides, saved places, UPI payment, boarding OTP, driver card with call / share / SOS, ratings, history and receipts.
- **Captains (drivers):** online/offline switch, queue position, rider list with OTP entry, complete trip, earnings, UPI QR upload.

## Run

The backend in `../backend` must be running (`./gradlew bootRun`, port 8080).

```bash
flutter pub get
flutter run -d chrome                     # or: flutter build web --release
flutter build apk --release --dart-define=API_ORIGIN=http://<laptop-ip>:8080
```

On the web, `web/login.html` is the sign-in page (demo accounts plus password sign-in). `web/config.js` can point it at a deployed API; empty means `:8080` on the same host.

## Structure

| Path | Contents |
|---|---|
| `lib/screens/student/` | Home (map + booking), payment, live ride, My rides |
| `lib/screens/driver/` | Captain dashboard, sign-in |
| `lib/services/` | `ApiService` (REST), session, saved places, web routing |
| `lib/widgets/campus_map.dart` | OpenStreetMap map with stops, route and animated autos |
| `lib/theme/app_theme.dart` | Red/white theme |
| `test/` | API contract tests against JSON fixtures written by the backend's `ContractFixtureTest` |
