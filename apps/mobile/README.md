# AgriSense Mobile — Farmer App (Flutter)

The farmer-facing client of **AgriSense**. A farmer photographs a symptomatic leaf, tags the
crop and region, gets the model's diagnosis with a confidence score and treatment advice, sees
the agronomist's verdict once the case is reviewed, and talks to the agronomists about each case.

The app is a client of the Django API in `apps/backend` (contract: [`docs/API.md`](../../docs/API.md)).
The server stores the photos, runs the model in its worker and keeps every review and message,
so a farmer sees the same cases on any phone and agronomists answer from the web dashboard.

## Screens

| Screen | What it does |
| --- | --- |
| Sign in / Create account | Username-or-email sign-in; sign-up creates a farmer account. Server validation errors appear under their field. Agronomist and admin accounts are refused (and their session revoked): they work from the web dashboard |
| Dashboard | Greeting, "Check a crop", counts (submitted, analysing, reviewed), the three latest cases |
| Check a crop | Camera or gallery photo (downscaled on the phone, max 5 MB), crop and region from the server, symptoms |
| Submission | Photo, status, the model's diagnosis (class scores, advice), the agronomist's verdict and notes. Re-reads the case every 3 s while the model runs |
| My submissions | All cases with status filters (Analysing, Diagnosed, Reviewed, Closed) |
| Conversations / case chat | One thread per case with the agronomists; new replies arrive within 5 s. Closed cases are read-only |
| Profile | Account details, server address, sign out |

## Architecture

```
lib/
  main.dart                    Builds ApiClient → AuthController, SubmissionController
  app.dart                     Providers + auth gate (splash / sign-in / home)
  core/                        Config, theme, formatters, form validators
  models/                      AppUser, Submission, Diagnosis + Correction, ChatMessage, Crop, Region
  services/
    api_client.dart            HTTP + Bearer tokens, one-shot refresh on 401, readable errors
    token_store.dart           Tokens in Android Keystore / iOS Keychain (flutter_secure_storage)
    auth_controller.dart       Sign-in, sign-up, session restore, sign-out
    submission_controller.dart Cases, reference lists, uploads, chat calls
  screens/                     auth, home, review (form, detail, history), chat, profile
  widgets/                     Cards, status chip, AuthenticatedImage (private photos), …
```

**Authentication.** The app calls the mobile token endpoints (`/api/auth/token/…`), stores the
access/refresh pair in secure storage and sends `Authorization: Bearer <access>`. When a request
returns 401, `ApiClient` refreshes once (concurrent requests share that refresh) and replays it;
if the refresh is rejected too, the session ends and the app returns to sign-in. Signing out
revokes the refresh token on the server. The web dashboard keeps its httpOnly cookies.

**Photos are private.** Submission photos are served only to their farmer and the agronomists,
so `AuthenticatedImage` downloads them with the farmer's token and caches them in memory for the
session (cleared when the account changes).

**Diagnosis happens on the server.** An upload returns at once with status `submitted`; the
backend worker runs the model and the submission becomes `diagnosed`. If the model fails, the
worker retries for a few minutes and the case shows "Analysis delayed"; agronomists can re-run it.

## Running it

### In the browser

From the repository root, `npm run dev:all` starts Django, the worker, the dashboard and this app
at <http://localhost:5000> (talking to Django on port 8000). Allow the app's origin once in
`apps/backend/.env`: `CORS_EXTRA_ORIGINS=http://localhost:5000,http://127.0.0.1:5000`. On its own:
`npm run dev` at the root, then `flutter run -d web-server --web-port 5000
--dart-define=API_BASE_URL=http://localhost:8000` here. In a browser the tokens are kept in the
browser's storage; on a phone they stay in the Keystore/Keychain.

### On a phone or emulator

Prerequisites: Flutter 3.47 (Dart 3.13), an Android emulator or phone, and the backend running
(`npm run dev` at the repository root starts Django on port 8000 with the prediction worker).

```bash
cd apps/mobile
flutter pub get
flutter run                                   # Android emulator → http://10.0.2.2:8000
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000   # physical phone on your LAN
```

The server address is a build-time setting (`API_BASE_URL`, no trailing slash, no `/api`). Django
only answers host names listed in `ALLOWED_HOSTS`, so add the address the phone uses to
`apps/backend/.env`, e.g. `ALLOWED_HOSTS=localhost,127.0.0.1,10.0.2.2,192.168.1.20`. For a phone
on your LAN, also start Django on all interfaces: `./venv/bin/python manage.py runserver 0.0.0.0:8000`.
With the Docker stack, use port 8080 instead (nginx serves `/api`).

Sign up in the app to get a farmer account, or use the demo farmer from `apps/backend/.env`
(`FARMER_USERNAME` / `FARMER_PASSWORD`). Agronomists answer chats and review cases from the
dashboard at <http://localhost:4200>.

Android allows plain HTTP for development (`usesCleartextTraffic`); use HTTPS for any real
deployment.

## Testing

```bash
flutter analyze
flutter test
```

The tests run offline against a fake backend (`test/fake_backend.dart`, built on
`package:http`'s `MockClient`): API client (Bearer header, refresh and replay, session expiry,
DRF error parsing, multipart upload), controllers, models, and widget tests for sign-in, sign-up
errors, the detail screen waiting for the model, the agronomist verdict, chat and history filters.

`test/live_api_test.dart` runs the whole flow against a real server: sign-up, token refresh, upload,
diagnosis by the worker, chat with an agronomist, review, sign-out. It creates data, so point it
at a throwaway database:

```bash
flutter test test/live_api_test.dart \
  --dart-define=LIVE_API_URL=http://127.0.0.1:8000 \
  --dart-define=LIVE_AGRONOMIST=agronomist \
  --dart-define=LIVE_AGRONOMIST_PASSWORD=...
```

## Building an APK

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://your-server.example.com
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| "Cannot reach the AgriSense server" | Is Django running? On an emulator the host is `10.0.2.2`; on a phone use the computer's LAN IP and `runserver 0.0.0.0:8000` |
| Every request fails with HTTP 400 | Django rejected the host name: add it to `ALLOWED_HOSTS` |
| A case stays on "Analysing" | The prediction worker isn't running (`manage.py db_worker`, started by `npm run dev`) |
| "Analysis delayed" | The model checkpoint `apps/ml/artifacts/best_model.pt` is missing or failed to load; see the worker log |

The capstone project report written for the earlier, offline version of this app is in
[`PROJECT_REPORT.md`](PROJECT_REPORT.md).
