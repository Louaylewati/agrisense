# AgriSense Mobile — Farmer App (Flutter)

The farmer-facing client of **AgriSense**, an AI-powered crop health monitoring
and advisory platform. A farmer photographs a symptomatic leaf, tags the crop and
region, receives an AI-assisted diagnosis with a confidence score and advisory,
can ask an agronomist about the case, and can follow every past submission.

This app is one of the five components of the capstone project:

| Component | Stack | Folder |
|---|---|---|
| ML classifier + inference API | PyTorch, FastAPI | `apps/ml` |
| Farmer mobile app | **Flutter** | `apps/mobile` |
| Backend REST API | Django REST Framework | *(next phase)* |
| Agronomist dashboard | Ionic | *(next phase)* |
| Cloud deployment | AWS (S3, RDS, EC2) | *(next phase)* |

---

## Table of contents

1. [What is implemented](#1-what-is-implemented)
2. [Screens](#2-screens)
3. [Architecture](#3-architecture)
4. [Project structure](#4-project-structure)
5. [Getting started](#5-getting-started)
6. [Running the app](#6-running-the-app)
7. [Connecting the real ML model](#7-connecting-the-real-ml-model)
8. [Demo mode vs backend mode](#8-demo-mode-vs-backend-mode)
9. [Offline and reliability behaviour](#9-offline-and-reliability-behaviour)
10. [Testing](#10-testing)
11. [Building an APK](#11-building-an-apk)
12. [Backend integration guide](#12-backend-integration-guide)
13. [Configuration reference](#13-configuration-reference)
14. [Security notes](#14-security-notes)
15. [Troubleshooting](#15-troubleshooting)

---

## 1. What is implemented

Mapped to the functional requirements in the cahier des charges:

| Requirement | Status | Where |
|---|---|---|
| **FR-MOB-1** — camera or gallery capture, crop and region tagging | Done; image existence and 15 MB guard added | `screens/review/request_review_screen.dart` |
| **FR-MOB-2** — local queue, no submission loss, sync retry on reconnection | Local-first persistence, automatic AI retry and manual **Retry AI analysis** done; backend sync not implemented | `services/review_controller.dart`, `services/api_client.dart` |
| **FR-MOB-3** — diagnosis result, confidence score, advisory text | Done, real model through `apps/ml/serve.py` | `screens/review/request_detail_screen.dart` |
| **FR-MOB-4** — history of submissions and outcomes per farmer | Done, filterable by status | `screens/review/history_screen.dart` |
| Farmer registration / login | Done (local accounts, per-user salt + SHA-256) | `screens/auth/`, `services/auth_controller.dart` |
| Profile page | Done (editable name, phone, region) | `screens/profile/profile_screen.dart` |
| Chat with admin / expert | UI and persistence done; replies are a clearly labelled local demo | `screens/chat/chat_screen.dart` |
| Hamburger navigation | Done | `widgets/app_drawer.dart` |

Additional behaviour:

- **Honest AI**: the app never invents a prediction. If the ML service is
  unreachable, or no photo is attached, the request is stored as `pending` and
  queued for expert review.
- **Transparent retry**: a pending case shows the last AI attempt and a
  **Retry AI analysis** button. On success the real diagnosis replaces the
  pending card; on failure the case stays queued with a clear message.
- **Safe uploads**: the app verifies the copied image exists and rejects files
  larger than 15 MB before submission, matching the inference service limit.
- **Static, curated advisory** per class (V1 requirement: advice is not
  LLM-generated).
- **Demo expert replies** are clearly labelled as simulated, and are disabled
  automatically as soon as a backend URL is configured.
- **Human-in-the-loop ready**: statuses `pending`, `diagnosed`, `reviewed`,
  `rejected` mirror the agronomist correction workflow of the web dashboard.

---

## 2. Screens

| Screen | Purpose |
|---|---|
| Splash | Restores the saved session and shows the brand while loading |
| Login / Sign up | Email + password, region selection, demo account shortcut |
| Dashboard | Greeting, quick stats, primary "Check a sick crop" action, recent requests |
| New sickness review | Camera/gallery photo, crop + region dropdowns, symptoms, submit |
| Request detail | Photo, status, AI class, confidence bar, class probabilities, advisory, expert note |
| History | All requests with status filters (All / Pending / Diagnosed / Reviewed / Rejected) |
| Expert chat | General conversation, or a case-specific thread from a request |
| Profile | Editable account details, connection info, sign out |
| Drawer | Dashboard, History, Chat, Profile, New review, About, Sign out |

The visual language is white + green Material 3, consistent with the ML demo
interface.

---

## 3. Architecture

```
┌──────────────────────────── Flutter app ────────────────────────────┐
│  Screens (presentation)                                             │
│      │  Provider / ChangeNotifier                                   │
│  Controllers (state)                                                │
│   AuthController          ReviewController                          │
│      │                         │                                    │
│  LocalStore (SharedPreferences)  MlService (HTTP)                   │
│      │                         │                                    │
│  JSON models              apps/ml/serve.py  ──►  src.infer.predict  │
│                                                    └─ best_model.pt  │
└─────────────────────────────────────────────────────────────────────┘
                              │
                    ApiClient (Django REST, next phase)
```

Key decisions:

1. **Local-first.** Every account, request and message is written to
   `SharedPreferences` before any network call. Closing the app or losing
   connectivity cannot lose a submission.
2. **Controllers own state.** `AuthController` and `ReviewController` extend
   `ChangeNotifier`; screens are thin and use `provider` to read/watch them.
3. **The ML model stays behind an HTTP boundary.** The Flutter code never
   imports Python or bundles model weights; it calls the FastAPI bridge, which
   wraps the unchanged `src.infer.predict`. This keeps the mobile client and the
   ML pipeline independently replaceable.
4. **No fake predictions.** A failed inference is a normal state (`pending`),
   not an error the farmer has to understand.

### Request lifecycle

```
photo + crop + region + symptoms
        │
        ▼
persist request locally  ──► status = pending
        │
        ├── ML service reachable ──► diagnosis attached ──► status = diagnosed
        │
        └── unreachable / no photo ──► queued for expert review
                                            │
                              agronomist (Ionic, next phase)
                                            ▼
                                   status = reviewed
```

---

## 4. Project structure

```
apps/mobile/
├── lib/
│   ├── main.dart                    # bootstrap: store init + controllers
│   ├── app.dart                     # providers, theme, auth gate
│   ├── core/
│   │   ├── app_config.dart          # dart-define config, crop/region lists
│   │   ├── theme.dart               # white + green Material 3 theme
│   │   ├── formatters.dart          # dates, relative time, status labels
│   │   └── validators.dart          # form validation
│   ├── models/
│   │   ├── app_user.dart
│   │   ├── diagnosis.dart           # ML contract + curated advisories
│   │   ├── review_request.dart      # statuses and JSON (de)serialisation
│   │   └── chat_message.dart
│   ├── services/
│   │   ├── local_store.dart         # typed SharedPreferences wrapper
│   │   ├── auth_controller.dart     # signup, login, session, profile
│   │   ├── review_controller.dart   # requests, chat threads, ML call
│   │   ├── ml_service.dart          # multipart POST to /predict
│   │   ├── image_store.dart         # copy photos into app documents
│   │   └── api_client.dart          # Django REST client skeleton
│   ├── widgets/
│   │   ├── brand_header.dart
│   │   ├── app_drawer.dart
│   │   ├── primary_button.dart
│   │   ├── labeled_dropdown.dart
│   │   ├── status_chip.dart
│   │   ├── request_card.dart
│   │   └── empty_state.dart
│   └── screens/
│       ├── splash_screen.dart
│       ├── auth/login_screen.dart
│       ├── auth/signup_screen.dart
│       ├── home/home_shell.dart
│       ├── home/dashboard_page.dart
│       ├── review/request_review_screen.dart
│       ├── review/request_detail_screen.dart
│       ├── review/history_screen.dart
│       ├── chat/chat_screen.dart
│       └── profile/profile_screen.dart
├── test/
│   ├── auth_controller_test.dart
│   ├── models_test.dart
│   ├── review_controller_test.dart
│   └── widget_test.dart
├── android/                         # generated scaffold + permissions
├── ios/                             # generated scaffold + Info.plist keys
└── pubspec.yaml
```

---

## 5. Getting started

### Prerequisites

| Tool | Version used | Notes |
|---|---|---|
| Flutter | 3.47.9 (stable) | Dart 3.13.7 |
| Android SDK | installed at `%LOCALAPPDATA%\Android\Sdk` | For Android builds |
| Java | 17+ | Gradle needs a modern JDK |
| Xcode | macOS only | For iOS builds |

Verify the toolchain:

```powershell
flutter --version
flutter doctor
flutter config --android-sdk "C:\Users\<you>\AppData\Local\Android\Sdk"
```

### Install dependencies

```powershell
cd apps/mobile
flutter pub get
```

---

## 6. Running the app

### Android emulator

```powershell
cd apps/mobile
flutter run
```

The app defaults to `http://10.0.2.2:8000` for the ML service, which is the
Android emulator alias for the host machine.

### Physical Android phone

1. Put the phone and the computer on the same Wi-Fi network.
2. Find the computer's LAN address (`ipconfig`, e.g. `192.168.1.20`).
3. Run:

```powershell
flutter run --dart-define=ML_ENDPOINT=http://192.168.1.20:8000
```

### iOS simulator

```powershell
flutter run --dart-define=ML_ENDPOINT=http://127.0.0.1:8000
```

### Without the ML service

Just run `flutter run`. The app still works end to end: submissions are stored
locally and marked `pending` for expert review.

---

## 7. Connecting the real ML model

The model is **not retrained or duplicated**. Start the existing inference
bridge from `apps/ml`:

```powershell
cd apps/ml
.\venv\Scripts\python.exe -m uvicorn serve:app --host 0.0.0.0 --port 8000
```

Check it:

```powershell
curl http://127.0.0.1:8000/health
```

Then launch the app with the matching endpoint. When a photo is submitted:

1. The app copies it into the app documents directory.
2. `MlService.predict` posts it as multipart field `file` to `/predict`.
3. The FastAPI bridge calls the unchanged `src.infer.predict`, which loads
   `artifacts/best_model.pt` (EfficientNet-B0, 128×128 input, 3 classes).
4. The response (`predicted_class`, `confidence`, `scores`, `inference_ms`,
   `model_version`) is stored with the request and rendered on the detail page.

If the service returns an error or is unreachable within 8 seconds, the request
is kept as `pending` and the farmer sees a clear message — never a fabricated
diagnosis.

---

## 8. Demo mode vs backend mode

The app has no hard dependency on a server, which makes it demonstrable offline
and on any phone:

| | Demo mode (current) | Prepared backend mode (not implemented) |
|---|---|---|
| Accounts | On-device, salted SHA-256 hashes | Django auth endpoints |
| Requests | `SharedPreferences` | Django REST + S3 images |
| Expert chat | Simulated replies, labelled in the UI | Real agronomist messages |
| AI | Real ML service if reachable, otherwise pending | Django orchestrates the ML service |

The app currently runs in **demo mode**. The `API_BASE_URL` define and
`ApiClient` describe the intended backend contract, but authentication,
submissions and chat are not yet wired to Django. The build-time configuration
is prepared for that future integration:

```powershell
flutter run `
  --dart-define=API_BASE_URL=https://api.agrisense.example `
  --dart-define=ML_ENDPOINT=https://ml.agrisense.example `
  --dart-define=DEMO_REPLIES=false
```

`DEMO_REPLIES` is automatically ignored when `API_BASE_URL` is set.

The demo account is created on first use:

- **Email:** `demo@agrisense.app`
- **Password:** `demo1234`

---

## 9. Offline and reliability behaviour

- A submission is persisted **before** any network request, so a crash, a killed
  app or a dead connection cannot lose it.
- Photos are copied out of the picker cache into the app documents directory, so
  history thumbnails keep working after the OS clears its cache.
- Every request carries a status, which is the sync state:
  - `pending` — waiting for the ML service or an agronomist,
  - `diagnosed` — AI result attached,
  - `reviewed` — an agronomist confirmed or corrected the case,
  - `rejected` — closed without a diagnosis.
- `ApiClient` defines the REST shape for the Django phase. It is **not wired**
  into authentication, submission or chat in this milestone. Wiring
  `ReviewController` to it is intentionally a small, isolated change: load
  remote requests on refresh, POST new ones, and retry all `pending` records on
  reconnection.
- **Automatic retry.** Requests that are `pending` with a photo are retried
  against the ML service:
  - every 45 seconds while the app is open,
  - when the app returns to the foreground,
  - on pull-to-refresh.
  A request created offline therefore becomes `diagnosed` as soon as the
  service is reachable, without the farmer resubmitting anything.
- **Manual retry.** The request detail page shows the pending card, the last AI
  attempt time and a **Retry AI analysis** button. The button is shown only when
  the request is pending, a photo exists and an ML endpoint is configured.
- **Image guard.** The review screen verifies the copied image exists and rejects
  files over 15 MB with a clear message before creating a request.

---

## 10. Testing

```powershell
cd apps/mobile
flutter analyze
flutter test
```

Current status: **0 analyzer issues, 27 tests passing**.

| Test file | Tests | Coverage |
|---|---:|---|
| `test/models_test.dart` | 5 | Diagnosis, request, user and chat serialisation |
| `test/auth_controller_test.dart` | 7 | Signup, duplicate email, login errors, demo login, profile update, session, logout |
| `test/review_controller_test.dart` | 8 | Diagnosis creation, offline queue, manual retry, automatic sync, chat, per-farmer isolation |
| `test/widget_test.dart` | 7 | Validators, signed-out screen, demo sign-in, history filters, pending retry card |

Actual validation on the Android emulator also confirmed the dashboard, review
form, diagnosis detail with a real AI result, and the case chat. See the root
[`README.md`](../../README.md#14-testing-and-validation) for the full validation
record.

---

## 11. Building an APK

```powershell
cd apps/mobile
flutter build apk --debug
# or, for a smaller release build:
flutter build apk --release --dart-define=ML_ENDPOINT=http://192.168.1.20:8000
```

Output: `build/app/outputs/flutter-apk/app-debug.apk` (or `app-release.apk`).

Install on a connected device:

```powershell
flutter install
```

The Android manifest already declares `INTERNET` and enables cleartext HTTP for
the local demo ML service. **Remove `android:usesCleartextTraffic="true"` and use
HTTPS before any production deployment.**

---

## 12. Backend integration guide

> **Not implemented in this milestone.** `ApiClient` documents the intended
> contract only; the app still runs on its local demo data layer.

`services/api_client.dart` documents the expected Django endpoints:

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/api/auth/register` | Create a farmer account |
| `POST` | `/api/auth/login` | Obtain a token |
| `GET/PATCH` | `/api/auth/me` | Read/update the profile |
| `POST` | `/api/submissions` | Create a submission (multipart image) |
| `GET` | `/api/submissions` | List the farmer's submissions |
| `GET` | `/api/submissions/<id>` | Submission + diagnosis |
| `GET/POST` | `/api/submissions/<id>/messages` | Case chat |

Suggested migration order:

1. Point `AuthController` at `/api/auth/*`; keep the local store as an offline
   cache of the session.
2. Add an `uploadPending()` method to `ReviewController` that walks `pending`
   requests, uploads the image, and replaces the local record with the server
   response.
3. Poll or refresh on app resume to pick up agronomist corrections
   (`reviewed` / `expertNote`).
4. Keep the ML endpoint behind Django (FR-BE-4) so the phone never needs a
   separate ML URL in production.

---

## 13. Configuration reference

All configuration is compile-time, via `--dart-define`:

| Define | Default | Meaning |
|---|---|---|
| `API_BASE_URL` | *(empty)* | Django REST base URL. Empty = local demo data. |
| `ML_ENDPOINT` | `http://10.0.2.2:8000` | ML inference base URL. Empty = skip AI. |
| `DEMO_REPLIES` | `true` | Simulated expert replies when no backend. |

Crops and regions live in `lib/core/app_config.dart` and can be extended
without touching the UI.

---

## 14. Security notes

This build is a **capstone demo**, not a production deployment:

- Passwords are salted and hashed with SHA-256, but stored on the device. A real
  deployment must use Django's password hashers and HTTPS-only transport.
- Cleartext HTTP is enabled for Android and iOS so the local ML service can be
  reached during the demo. Disable it in production.
- The demo chat replies are clearly labelled and must not be presented as real
  agronomist advice.
- AI output is decision support; the UI states that an agronomist can confirm or
  correct every diagnosis.

---

## 15. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `flutter: command not found` | Add `D:\flutter\bin` to `PATH`, or call `D:\flutter\bin\flutter.bat`. |
| `No pubspec.yaml file found` | Run the command from `apps/mobile`. |
| `Could not open the camera or gallery` | Check the OS permission prompt; on iOS the usage strings are already in `Info.plist`. |
| AI result always pending | The ML service is not running, the phone cannot reach the host, or the endpoint is wrong. Test `/health` from the phone's browser. |
| Android emulator cannot reach the host | Use `10.0.2.2`, not `localhost`. |
| Physical phone cannot reach the host | Use the LAN IP and allow port 8000 through the firewall. |
| Gradle build fails on Java | Use JDK 17–21 and set `JAVA_HOME`. |
| Kotlin build error: `different roots` | The Pub cache is on `C:` and the project on `D:`. `kotlin.incremental=false` is already set in `android/gradle.properties`; if it recurs, run `flutter clean` and rebuild. |
| `usesCleartextTraffic` warning | Expected for the local demo; use HTTPS in production. |

---

## License

Academic capstone project. Dataset and model details are documented in
`apps/ml/README.md`.
