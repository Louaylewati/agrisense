# Flutter ↔ Django integration: what changed and what to do

This note is for whoever worked on the Flutter app and the ML model before these branches. It
covers:

1. [The steps to run after you pull](#1-steps-to-run-after-you-pull)
2. [What changed, branch by branch](#2-what-changed)
3. [How the mobile app talks to Django](#3-how-the-mobile-app-talks-to-django)
4. [The controllers](#4-the-controllers)
5. [Tests](#5-tests)

In short, the Flutter app no longer works offline with local data and a fake model. It is now a
real client of the Django API: same accounts, same submissions, same model (run by the backend
worker), and it can chat with the agronomists on the dashboard.

---

## 1. Steps to run after you pull

### 1.1 Back up the dataset first

`apps/ml/data/` is no longer tracked by git; section 2.4 explains why. When you pull, **git
deletes the tracked images from your working copy**. Before pulling, either copy the folder
somewhere safe:

```bash
cp -r apps/ml/data ~/agrisense-data-backup
```

or plan to download it again afterwards (step 1.3). `apps/ml/outputs/` is affected the same way:
back it up too if you care about your old training runs.

### 1.2 Get the code

The branches have to be merged in this order, because `feature/flutter-integration` is built on
top of `feature/chat`:

1. `feature/chat`: chat between farmers and agronomists
2. `feature/flutter-integration`: the mobile ↔ Django work and the repo cleanup

Once both are merged:

```bash
git checkout main
git pull
```

### 1.3 Put the dataset back

```bash
cp -r ~/agrisense-data-backup/* apps/ml/data/        # if you backed it up
# or
cd apps/ml && python scripts/get_data.py             # download it again
```

From now on, git ignores everything in `apps/ml/data/` and `apps/ml/outputs/` (only
`data/.gitkeep` is tracked), so nothing you put there gets committed by accident. The model
`apps/ml/artifacts/best_model.pt` **is still committed**, because the backend needs it. If you
train a better model, promote it there and commit it.

### 1.4 Backend

```bash
npm install                       # from the repo root
cd apps/backend
./venv/bin/pip install -r requirements.txt
```

In `apps/backend/.env`, make sure you have at least:

```dotenv
SECRET_KEY=any-long-random-string
DEBUG=True
# Add 10.0.2.2 for the Android emulator, your PC's LAN IP for a real phone
ALLOWED_HOSTS=localhost,127.0.0.1,10.0.2.2
# Needed only for the Flutter app running in a browser
CORS_EXTRA_ORIGINS=http://localhost:5000,http://127.0.0.1:5000

# Optional demo accounts, created on `npm run dev`
FARMER_USERNAME=farmer
FARMER_EMAIL=farmer@example.com
FARMER_PASSWORD=choose-a-password-of-12-or-more-characters
AGRONOMIST_USERNAME=agronomist
AGRONOMIST_EMAIL=agronomist@example.com
AGRONOMIST_PASSWORD=choose-a-password-of-12-or-more-characters
```

Then start everything from the repo root:

```bash
npm run dev        # migrations, Django :8000, prediction worker, dashboard :4200
```

The new migrations are applied automatically (`0004_message` for the chat).

### 1.5 Flutter app

```bash
cd apps/mobile
flutter pub get    # new dependency: flutter_secure_storage
flutter test       # 34 tests, all offline
```

Run it in one of three ways:

| Where | Command |
| --- | --- |
| Android emulator | `flutter run` (the default server address is `http://10.0.2.2:8000`) |
| Physical phone on your Wi-Fi | `flutter run --dart-define=API_BASE_URL=http://<your-PC-LAN-IP>:8000`, and start Django with `./venv/bin/python manage.py runserver 0.0.0.0:8000` |
| Browser | `npm run dev:all` from the root (app on <http://localhost:5000>), or `flutter run -d web-server --web-port 5000 --dart-define=API_BASE_URL=http://localhost:8000` |

Sign in with the demo `farmer`, or create an account in the app. Then:

1. Submit a leaf photo from the app.
2. Sign in as `agronomist` on the dashboard (<http://localhost:4200>).
3. Review the case and reply in its chat.

The app shows the verdict and the reply within a few seconds.

### 1.6 Files that disappear from your copy (on purpose)

The pull also deletes these generated files. Flutter and Gradle recreate them on the next
`flutter pub get` or build, so there's nothing to do:

- `android/local.properties`, `android/.gradle/`, `android/.kotlin/`, `android/*.iml`
- `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java`
- `ios/Flutter/Generated.xcconfig`, `ios/Flutter/ephemeral/`,
  `ios/Flutter/flutter_export_environment.sh`, `ios/Runner/GeneratedPluginRegistrant.*`

They contained paths from one particular machine, so they showed up as modified for everyone.
LaTeX build files in `report_agrisense/` (`.aux`, `.log`, `.toc`, …) are no longer tracked
either; the `.tex` sources, images and `Main.pdf` still are.

---

## 2. What changed

### 2.1 `feature/chat`: chat on each submission

- **Backend:** a new `Message` model (submission, sender, body, date). The endpoint is
  `GET/POST /api/submissions/<id>/messages/`:
  - `?after=<message id>` returns only newer messages, which makes polling cheap.
  - Only the farmer who owns the case and agronomists/admins can read or write.
  - Closed cases are read-only.
- **Dashboard:** a chat panel on the submission page that refreshes every 5 s, in English and
  Arabic.

### 2.2 `feature/flutter-integration`: backend

The dashboard signs in with **HttpOnly cookies**, which suit a browser but not a phone app. A
second sign-in method was added for the mobile app, **Bearer tokens**, without changing anything
for the web:

| Endpoint | What it does |
| --- | --- |
| `POST /api/auth/token/` | Sign in with `identifier` (username **or** email) and `password`. Returns `{access, refresh, user}` |
| `POST /api/auth/token/register/` | Create a **farmer** account (no other role is possible) and sign it in. Same response |
| `POST /api/auth/token/refresh/` | Trade a refresh token for a new pair. The old refresh token is blacklisted |
| `POST /api/auth/token/logout/` | Blacklist the refresh token (always returns 204) |

Where the code lives:

- `accounts/authentication.py`: `BearerJWTAuthentication` reads `Authorization: Bearer <access>`.
  It is listed in `DEFAULT_AUTHENTICATION_CLASSES` next to the cookie class, so **every existing
  endpoint** (submissions, crops, regions, messages, `/api/auth/me/`…) now works for both the
  dashboard and the app. Unlike the cookie class it does no CSRF check, which is safe because a
  browser never attaches a Bearer header to a request by itself.
- `accounts/views.py`:
  - The login logic was moved into a shared `sign_in()` helper, so the web and mobile logins
    have the same rules: email or username, and the django-axes lockout after 5 failures.
  - `token_pair()` creates the JWTs.
  - The four `Token*View` classes handle the endpoints above.
- `config/settings.py`:
  - Tokens last 10 minutes (access) and 1 day (refresh), with rotation and blacklisting.
  - The new `CORS_EXTRA_ORIGINS` setting lets the browser build of the app (port 5000) call the
    API.
- Tests: 8 new tests in `MobileTokenApiTests`; the backend has 65 tests in total.
- The full contract is in [`docs/API.md`](API.md).

### 2.3 `feature/flutter-integration`: Flutter app

**Removed** (they belonged to the offline demo):

| File | Replaced by |
| --- | --- |
| `local_store.dart`, `image_store.dart` | The server stores the submissions and the photos |
| `ml_service.dart` | The backend worker runs the real model on every upload |
| `review_controller.dart`, `review_request.dart` | `SubmissionController` and the `Submission` model |

The `crypto`, `shared_preferences` and `path_provider` packages went with them.
`flutter_secure_storage` was added.

**Added:**

- `services/api_client.dart`, `services/token_store.dart`, `services/auth_controller.dart` and
  `services/submission_controller.dart` (sections 3 and 4).
- `models/`: `AppUser`, `Crop`, `Region` (`reference.dart`), `Submission`, `Diagnosis` with
  `Correction` (the agronomist's verdict), and `ChatMessage`. Each has a `fromJson` that matches
  what the API returns.
- `widgets/`:
  - `AuthenticatedImage` loads private photos with the token.
  - `SubmissionCard` was renamed from `request_card`.
  - `ErrorBanner`, and a generic `LabeledDropdown<T>`.
- `screens/chat/conversations_screen.dart` (all threads) and `chat_screen.dart` (one case).
- `web/` folder, so the app also runs in a browser. `dart:io` was removed from the shared code;
  the photo preview uses bytes (`Image.memory`).
- `package.json`, so Turborepo knows the app: `npm run dev:all`, and `npm test` / `npm run build`
  include Flutter. Plain `npm run dev` skips it, so people without Flutter can still work.

**Rewritten:**

| Screen | Change |
| --- | --- |
| Login / sign-up | Call the token endpoints. Errors from the server appear under the right field |
| Dashboard | Shows real counts and the latest cases from the API |
| Check a crop (`request_review_screen`) | Loads crops and regions from the server, uploads the photo (5 MB max) |
| Submission detail (`request_detail_screen`) | Re-reads the case every 3 s until the model's diagnosis arrives, then shows the agronomist's verdict |
| History | The server's list, with status filters |
| Profile | Read-only account details, the server address, and sign-out |

**The app is for farmers only.** If an agronomist or admin signs in, the app refuses, revokes
their session and tells them to use the dashboard (`AuthController.farmersOnlyMessage`).

---

## 3. How the mobile app talks to Django

```
 Flutter app                                        Django (apps/backend)
 ───────────                                        ─────────────────────
 Screens ──► AuthController ──┐
                              ├──► ApiClient ──HTTP──►  /api/auth/token/…  (sign-in, refresh, logout)
 Screens ──► SubmissionController┘      │              /api/auth/me/
                                        │              /api/crops/  /api/regions/
                     TokenStore ◄───────┘              /api/submissions/            (list, upload)
           (Keystore / Keychain)                       /api/submissions/<id>/
                                                       /api/submissions/<id>/messages/
                                                       /media/…  (private photos)
                                                              │
                                                              ▼
                                                       db_worker runs best_model.pt
```

### Choosing the server

`lib/core/app_config.dart` reads `API_BASE_URL` at build time
(`--dart-define=API_BASE_URL=...`). It defaults to `http://10.0.2.2:8000`, which is how the
Android emulator reaches your PC's `localhost`. Leave off any trailing slash and `/api`. Django
answers only host names listed in `ALLOWED_HOSTS`; if the host is missing, every request fails
with HTTP 400.

### Signing in

Since the Firebase update, the phone no longer sends a password to Django:

1. `FirebaseIdentityService` signs the farmer in with Firebase Authentication (email/password or
   Google) and saves a small profile in Cloud Firestore (`users/{uid}`).
2. `AuthController` posts the Firebase ID token to `/api/auth/token/firebase/`.
3. Django verifies the token, finds or creates the farmer in PostgreSQL and answers
   `{access, refresh, user, created}`.
4. `ApiClient.saveTokens()` keeps both tokens in memory and in `SecureTokenStore` (Android
   Keystore / iOS Keychain; the browser's storage on web).
5. The user's role is checked: only farmers get in.

The Firebase project (`agrisense-262ea`), what is configured and the backend settings are in
[`apps/mobile/README.md`](../apps/mobile/README.md#firebase).

### Every request after that

`ApiClient` adds `Authorization: Bearer <access>`. On the server, `BearerJWTAuthentication`
turns it into `request.user`, and the existing permissions do the rest. For example, a farmer
only sees their own submissions, exactly as on the dashboard.

### When the access token expires (after 10 minutes)

1. The server answers **401**.
2. `ApiClient` posts the refresh token to `/api/auth/token/refresh/`, saves the new pair and
   **replays the original request**. The user notices nothing.
3. If several requests get 401 at the same time, they all wait for **one** refresh. This matters
   because the old refresh token is blacklisted after use, so a second refresh would fail.
4. If the refresh is rejected too (more than a day old, or revoked), the tokens are cleared,
   `onSessionExpired` fires, and `AuthController` sends the user back to sign-in with
   "Your session has expired".

### When the app starts

`AuthController.restoreSession()` reads the stored tokens and calls `/api/auth/me/`:

- If that works, the user goes straight to the home screen.
- If the phone is offline, the tokens are kept for the next launch.

### Uploading a photo

1. `SubmissionController.create()` sends a multipart POST to `/api/submissions/` with the
   `crop`, `region`, `description` and `image` fields.
2. Django saves it with status `submitted` and answers at once.
3. The **prediction worker** (`manage.py db_worker`) runs `apps/ml/artifacts/best_model.pt` and
   the status becomes `diagnosed`.
4. The detail screen polls `/api/submissions/<id>/` every 3 s until then.
5. When an agronomist reviews the case on the dashboard, the app shows the verdict.

### Photos

Submission photos are private: only the owner and agronomists may see them. A plain
`Image.network` would be refused, so `AuthenticatedImage` downloads the bytes through `ApiClient`
(with the token) and caches them for the session.

### Chat

The chat screen first loads the whole thread. Every 5 s it then asks only for messages newer than
the last one it has (`?after=<id>`). Sending a message is a POST with `{"body": "..."}`.

### Errors

`ApiClient` turns every failure into an `ApiException` with a message that can be shown to the
user:

- DRF's `detail` / `non_field_errors` become the main message.
- Errors on individual fields go into `fieldErrors`, so the sign-up form shows "This username is
  already taken." under the username field.
- If the server can't be reached or times out, the status is `0` (`isNetworkError`).

---

## 4. The controllers

Both are `ChangeNotifier`s. `main.dart` creates them around one shared `ApiClient`, and `app.dart`
hands them to the widget tree with `provider`. Screens read them with `context.watch<...>()` and
rebuild when they call `notifyListeners()`.

```dart
// main.dart
final ApiClient api = ApiClient(baseUrl: AppConfig.apiBaseUrl, tokens: SecureTokenStore());
final AuthController auth = AuthController(api);
final SubmissionController submissions = SubmissionController(api);
runApp(AgriSenseApp(auth: auth, submissions: submissions));
```

`app.dart` has an auth gate:

- While `auth.loading` → splash screen
- Not signed in → `LoginScreen`
- Signed in → `HomeShell`

### `AuthController` (`lib/services/auth_controller.dart`)

Owns **who is signed in**. Firebase calls go through an `IdentityService`, so tests use a fake.

| Member | Purpose |
| --- | --- |
| `user`, `isAuthenticated` | The signed-in `AppUser`, or null |
| `loading` | True while the stored session is being checked at startup |
| `busy` | True during sign-in, sign-up or a reset email |
| `failure` | An `AuthFailure` (reason + server error, if any) that the screens turn into text |
| `signInAvailable` | False when Firebase is not configured in this build |
| `restoreSession()` | At startup: stored tokens first, else a silent exchange of a live Firebase session |
| `signInWithEmail(email, password)`, `signInWithGoogle()` | Firebase sign-in, then the token exchange |
| `signUp(fullName:, email:, password:)` | Creates the Firebase account; the server creates the farmer |
| `sendPasswordReset(email)` | Firebase's reset email |
| `logout()` | Unregisters push, revokes the refresh token, signs out of Firebase |
| `clearError()` | Called when the user edits a form |

`_exchange()` posts the ID token, saves the tokens and checks the role. `_endSession()` revokes
and forgets the tokens; logout and the farmers-only refusal both use it.

### `SubmissionController` (`lib/services/submission_controller.dart`)

Owns **the farmer's cases** and the data for the forms.

| Member | Purpose |
| --- | --- |
| `submissions` | All the farmer's cases, newest first |
| `awaitingCount`, `diagnosedCount`, `reviewedCount`, `total` | The dashboard counters |
| `loading`, `loaded`, `submitting`, `error` | State for spinners and error banners |
| `load()` | Fetches every page of `/api/submissions/` |
| `loadReferenceData()` → `crops`, `regions` | Fetches the form's dropdown lists once |
| `create(...)` | Uploads a photo and puts the new case at the top of the list |
| `refresh(id)` | Re-reads one case (used while polling) and replaces it in the list |
| `messages(id, after:)`, `sendMessage(id, body)` | Chat |
| `imageBytes(url)` | Downloads a private photo |
| `clear()` | Forgets everything when the user signs out |

The controllers never build URLs with the host and never touch tokens; `ApiClient` does both.
To add a new API call, add a method to the right controller that calls
`_api.get/post/postMultipart`, and parse the result with a model's `fromJson`.

---

## 5. Tests

```bash
cd apps/mobile
flutter analyze
flutter test
```

- `test/fake_backend.dart` is a fake Django (built on `package:http`'s `MockClient`). Tests
  register answers with `backend.on('POST', '/api/auth/token/', ...)` and check what the app
  sent with `backend.requests`. No server is needed.
- The test files:
  - `api_client_test.dart`: the Bearer header, refresh and replay, session expiry, error
    parsing and uploads.
  - `controllers_test.dart`: both controllers, including the farmers-only rule.
  - `models_test.dart`: the `fromJson` parsing.
  - `widget_test.dart`: the screens.
- `test/live_api_test.dart` runs the whole flow against a **real** server: sign-up, upload,
  diagnosis, chat, review, sign-out. It creates data, so use a throwaway database. The
  `--dart-define` flags are in `apps/mobile/README.md`.

Backend tests: `cd apps/backend && ./venv/bin/python manage.py test`. `npm test` at the root runs
everything.

---

**More detail:** [`docs/API.md`](API.md) (every endpoint), [`apps/mobile/README.md`](../apps/mobile/README.md)
(running, building an APK, troubleshooting).
