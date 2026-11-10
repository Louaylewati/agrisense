# AgriSense — Flutter Farmer Application

**AI-assisted crop disease diagnosis and expert advisory for smallholder farmers.**

AgriSense lets a farmer photograph a symptomatic leaf, submit it with the crop and
region, and receive an AI-assisted diagnosis with a confidence score and a curated
treatment advisory. Every submission is stored locally, so the farmer can review
past cases and continue working when the AI service is temporarily unavailable.
A case can also be discussed in the built-in chat, which currently runs as a
clearly labelled local demo.

This repository contains the **Flutter mobile application** at approximately
**70% of its planned scope**. The Django backend, Ionic agronomist dashboard, AWS
deployment and CI/CD infrastructure are separate workstreams and are **not**
implemented in this deliverable.

| Item | Value |
|---|---|
| Application | AgriSense farmer mobile app |
| Version | `0.7.0+1` |
| Framework | Flutter / Dart |
| AI service | Existing FastAPI bridge over the EfficientNet-B0 classifier |
| Milestone | ~70% of the Flutter application scope |
| Platform validated | Android emulator (`Medium_Phone_API_36.1`, API 36.1) |
| Last validation | 4 November 2026 |

---

## 1. Project Title and Overview

**Project title:** AgriSense — AI-powered crop health monitoring and advisory

AgriSense is a final-year Computer Science Engineering capstone project. The
complete platform is intended to connect three actors:

1. **Farmers** who need a fast, accessible first opinion on a crop problem.
2. **Agronomists** who confirm, correct and annotate AI diagnoses.
3. **Administrators** who monitor regional disease trends.

This deliverable implements the farmer-facing Flutter client. It covers the
complete core journey — account creation, dashboard, leaf photo capture,
submission, real AI inference, diagnosis details, history and local persistence.
The remaining 30% is documented as a phased roadmap in
[section 11](#11-remaining-development-roadmap--30).

The app is deliberately honest about its boundaries:

- It does **not** fabricate an AI diagnosis. If inference is unavailable, the case
  is queued for expert review and can be retried.
- It does **not** claim to have a live agronomist backend. Chat replies are
  simulated on-device and labelled as such.
- It does **not** claim backend integration. `ApiClient` is a prepared REST
  adapter, but authentication, submissions and chat still use local storage.

---

## 2. Project Objectives

| Objective | Outcome in this milestone |
|---|---|
| Give farmers a simple way to report a crop problem | Camera/gallery capture, crop and region tagging, symptom notes |
| Provide an immediate AI-assisted first opinion | Real HTTP call to the existing EfficientNet-B0 inference API |
| Make the result understandable | Predicted class, confidence bar, class probabilities, curated advisory, model version and inference time |
| Never lose a submission | Local-first persistence before any network call |
| Support poor or intermittent connectivity | Pending queue, automatic retry, manual retry and clear status messages |
| Let the farmer review past cases | Per-farmer history with status filters and a detail page |
| Keep the app demonstrable without a backend | On-device demo accounts, sessions, requests and chat |
| Preserve a clean, explainable architecture | Provider-based controllers, typed models, reusable widgets, no unnecessary dependencies |
| Document the remaining work honestly | 30% roadmap with priorities, tasks and expected outcomes |

---

## 3. Main Features

### Implemented and working

- Splash screen and session restore.
- Farmer sign-up and sign-in with local salted password hashes.
- Demo account shortcut (`demo@agrisense.app` / `demo1234`).
- Editable farmer profile: name, phone and region.
- Dashboard with greeting, region, request statistics and recent requests.
- Hamburger drawer navigation to every module.
- Camera and gallery image selection.
- Image copied into the app documents directory for durable access.
- Image validation: existence check and 15 MB upload guard.
- Crop, region and optional symptom tagging.
- Submission persisted locally before inference.
- Real AI diagnosis through the FastAPI inference bridge.
- Diagnosis detail page with class, confidence, probabilities, advisory,
  inference time and model version.
- Diagnosis history with status filters: All, Pending, Diagnosed, Reviewed,
  Rejected.
- Pending-diagnosis retry: automatic every 45 seconds, on app resume and on
  pull-to-refresh, plus a manual **Retry AI analysis** button.
- Local persistence of users, sessions, requests, images and chat messages.
- Per-user data isolation.
- General chat and per-case chat with locally simulated expert replies, clearly
  labelled as demo mode.
- Consistent white-and-green Material 3 design system.
- Reusable widgets: buttons, cards, status chips, dropdowns, empty states,
  drawer and brand header.
- Tooltips and semantic labels on the main icon-only actions.

### Partially implemented or demo-only

- Expert chat: the UI and persistence are complete, but replies are simulated.
- Offline synchronisation: AI diagnosis retries work, but there is no background
  worker, connectivity listener or Django synchronisation.
- History: status filters work; search, crop/region/date filters, sorting and
  export are not implemented.
- Profile: profile editing works; password change, avatar, language and
  notification settings are not implemented.
- Accessibility: key actions have labels, but there is no full screen-reader,
  dynamic-type, contrast or RTL audit.
- Testing: 27 automated tests pass, but there are no integration, golden or
  performance tests.

### Prepared but not active

- `lib/services/api_client.dart` documents the intended Django REST contract.
  It is **not wired** into authentication, submission or chat.
- `lib/core/app_config.dart` exposes `API_BASE_URL`; the app continues to use its
  local data layer because no backend is part of this deliverable.

---

## 4. Technology Stack

### Flutter application

| Technology | Version / role |
|---|---|
| Flutter | 3.47.9 stable (validated toolchain) |
| Dart | 3.13.7 |
| Material 3 | Application design system |
| `provider` | `ChangeNotifier` state injection |
| `shared_preferences` | Local JSON persistence for users, sessions, requests and chat |
| `image_picker` | Camera and gallery selection |
| `path_provider` | Durable image storage in the app documents directory |
| `http` + `http_parser` | Multipart request to the ML inference API |
| `crypto` | Per-user salt and SHA-256 password hashing for the local demo |
| `flutter_test` | Unit and widget tests |
| `flutter_lints` | Static analysis rules |

No new runtime dependency was added for this milestone. The improvements reuse
the existing stack.

### AI service (existing, unchanged contract)

| Technology | Role |
|---|---|
| Python / FastAPI | `apps/ml/serve.py` exposes `/health` and `/predict` |
| PyTorch | EfficientNet-B0 inference |
| Uvicorn | Local ASGI server on port 8000 |

### Explicitly excluded from this deliverable

Django backend development, AWS, cloud deployment, DevOps, Terraform, CI/CD
infrastructure and the Ionic dashboard. None of those components were modified.

---

## 5. Application Architecture

The Flutter app uses a small layered architecture:

- **Screens** render UI and delegate actions.
- **Controllers** own application state and business rules.
- **Services** handle persistence and the ML HTTP call.
- **Models** define typed JSON-serialisable data.

```text
┌──────────────────────────── Flutter application ────────────────────────────┐
│                                                                             │
│  Screens                                                                    │
│   Splash · Login · Signup · Dashboard · Review · Detail · History · Chat    │
│   Profile · Drawer                                                          │
│        │  context.watch / context.read                                      │
│        ▼                                                                    │
│  Controllers (ChangeNotifier)                                               │
│   AuthController                         ReviewController                   │
│   · signup / login / session              · create / load requests           │
│   · profile update / logout               · pending retry / sync             │
│        │                                  · chat threads                     │
│        ▼                                       ▼                            │
│  LocalStore (SharedPreferences)          MlService (HTTP multipart)          │
│   · users, session                        · POST /predict                    │
│   · requests, chat messages               · 8-second timeout                 │
│        │                                       │                            │
│  ImageStore (app documents directory)          │                            │
│                                                ▼                            │
│                                   apps/ml/serve.py                          │
│                                   FastAPI + PyTorch                         │
│                                   EfficientNet-B0                           │
└─────────────────────────────────────────────────────────────────────────────┘
```

### Request lifecycle

```text
photo + crop + region + symptoms
        │
        ▼
persist request locally (status = pending)
        │
        ├── ML service reachable ──► diagnosis attached ──► status = diagnosed
        │
        └── unavailable / no photo ──► queued for expert review
                                            │
                              automatic retry (45 s / resume / refresh)
                                            │
                              manual "Retry AI analysis" button
                                            │
                              success ──► status = diagnosed
                              failure ──► stays pending, clear message
```

### State and data isolation

`ReviewController.load()` filters requests by the signed-in farmer's id. Chat
threads are namespaced per user (`general_<userId>`), so two accounts on the same
device do not see each other's data.

### Configuration boundary

Environment-specific values are compile-time `--dart-define` values in
`lib/core/app_config.dart`. The Flutter code never imports Python or bundles model
weights; the model remains behind the HTTP boundary.

---

## 6. Project Directory Structure

Actual repository structure for this deliverable:

```text
agrisense/
├── README.md                        # this document
├── apps/
│   ├── ml/                          # existing AI pipeline and inference bridge
│   │   ├── src/                     # data, model, train, eval, infer, utils
│   │   ├── scripts/                 # dataset preparation
│   │   ├── tests/                   # ML test suite
│   │   ├── app.py                   # Streamlit demo
│   │   ├── serve.py                 # FastAPI /health + /predict
│   │   ├── requirements.txt
│   │   └── README.md                # ML documentation
│   └── mobile/                      # Flutter farmer application
│       ├── lib/
│       │   ├── main.dart            # bootstrap: store init + controllers
│       │   ├── app.dart             # providers, theme, auth gate
│       │   ├── core/
│       │   │   ├── app_config.dart  # version, endpoints, crop/region lists
│       │   │   ├── formatters.dart  # dates, relative time, status labels
│       │   │   ├── theme.dart       # white + green Material 3 theme
│       │   │   └── validators.dart  # form validation
│       │   ├── models/
│       │   │   ├── app_user.dart
│       │   │   ├── chat_message.dart
│       │   │   ├── diagnosis.dart   # ML contract + curated advisories
│       │   │   └── review_request.dart
│       │   ├── services/
│       │   │   ├── api_client.dart  # prepared Django REST adapter (inactive)
│       │   │   ├── auth_controller.dart
│       │   │   ├── image_store.dart
│       │   │   ├── local_store.dart
│       │   │   ├── ml_service.dart
│       │   │   └── review_controller.dart
│       │   ├── widgets/
│       │   │   ├── app_drawer.dart
│       │   │   ├── brand_header.dart
│       │   │   ├── empty_state.dart
│       │   │   ├── labeled_dropdown.dart
│       │   │   ├── primary_button.dart
│       │   │   ├── request_card.dart
│       │   │   └── status_chip.dart
│       │   └── screens/
│       │       ├── splash_screen.dart
│       │       ├── auth/
│       │       │   ├── login_screen.dart
│       │       │   └── signup_screen.dart
│       │       ├── home/
│       │       │   ├── dashboard_page.dart
│       │       │   └── home_shell.dart
│       │       ├── review/
│       │       │   ├── history_screen.dart
│       │       │   ├── request_detail_screen.dart
│       │       │   └── request_review_screen.dart
│       │       ├── chat/chat_screen.dart
│       │       └── profile/profile_screen.dart
│       ├── test/
│       │   ├── auth_controller_test.dart
│       │   ├── models_test.dart
│       │   ├── review_controller_test.dart
│       │   └── widget_test.dart
│       ├── android/                 # Android scaffold and permissions
│       ├── ios/                     # iOS scaffold and usage strings
│       ├── pubspec.yaml
│       └── README.md                # detailed mobile documentation
└── ...
```

---

## 7. AI Model Integration

### How the app reaches the model

```text
Flutter ReviewController
        │
        │ File(imagePath)
        ▼
MlService.predict()
        │  multipart/form-data, field "file", 8-second timeout
        ▼
POST http://<host>:8000/predict
        │
        ▼
apps/ml/serve.py
        │  calls the unchanged src.infer.predict
        ▼
EfficientNet-B0 + artifacts/best_model.pt
```

The Flutter application does **not** contain model weights and does **not**
retrain or replace the model. It calls the existing FastAPI bridge.

### Endpoint contract used by the app

`POST /predict` returns:

```json
{
  "predicted_class": "Healthy",
  "confidence": 0.7461,
  "class_id": 0,
  "scores": {
    "Healthy": 0.7461,
    "Powdery": 0.0764,
    "Rust": 0.1776
  },
  "model_version": "best_model-20261011-7b3b5f9e",
  "arch": "efficientnet_b0",
  "inference_ms": 106.3
}
```

The app maps this payload in `Diagnosis.fromMl` and attaches a curated advisory
from `Diagnosis.advisoryFor`. Advice is static and class-based; it is not
LLM-generated.

### Actual validation results

Recorded during this milestone against the running local service:

| Check | Actual result |
|---|---|
| `GET /health` | `status: ok`, `loaded: true` |
| Architecture | `efficientnet_b0` |
| Classes | `Healthy`, `Powdery`, `Rust` |
| Input size | `128 × 128` |
| Model version | `best_model-20261011-7b3b5f9e` |
| Device | CPU |
| Health-reported average inference | 14.59 ms |
| `POST /predict` sample | `Healthy`, confidence `0.7461`, inference `106.3 ms` |
| Emulator diagnosis shown | `Healthy · 99.3% confidence`, model `best_model-20261011-7b3b5f9e` |

### Failure behaviour

- Network error, non-200 response, malformed payload or timeout: the request stays
  `pending` and the farmer sees a clear notice.
- The request can be retried automatically or with the manual retry button.
- No fallback prediction is generated.

---

## 8. Flutter Application Modules

| Module | Files | Responsibility |
|---|---|---|
| Bootstrap | `main.dart`, `app.dart` | Initialise storage, create controllers, install providers, choose login or home |
| Authentication | `screens/auth/*`, `services/auth_controller.dart` | Signup, login, demo account, session restore, logout |
| Profile | `screens/profile/profile_screen.dart` | Edit name, phone and region; show statistics and connection info |
| Home shell | `screens/home/home_shell.dart` | Drawer navigation, periodic retry timer, app-resume retry |
| Dashboard | `screens/home/dashboard_page.dart` | Greeting, stats, recent requests, primary review action |
| Review submission | `screens/review/request_review_screen.dart` | Camera/gallery, image guard, crop, region, symptoms, submit |
| Review detail | `screens/review/request_detail_screen.dart` | Photo, status, diagnosis card, pending retry card, expert note, case chat entry |
| History | `screens/review/history_screen.dart` | Newest-first list, status filters, pull-to-refresh, empty states |
| Chat | `screens/chat/chat_screen.dart` | General and per-case threads, local persistence, labelled demo replies |
| Review state | `services/review_controller.dart` | Request creation, persistence, retry, sync, counts, chat |
| Auth state | `services/auth_controller.dart` | Local accounts, salted hashes, session, profile updates |
| Persistence | `services/local_store.dart`, `services/image_store.dart` | SharedPreferences JSON and durable image copies |
| ML client | `services/ml_service.dart` | Multipart inference call and response mapping |
| Prepared REST adapter | `services/api_client.dart` | Documented Django contract; not wired into the UI |
| Design system | `core/theme.dart`, `widgets/*` | Colours, typography, buttons, cards, chips, dropdowns, drawer, empty states |
| Configuration | `core/app_config.dart` | Version, ML endpoint, API URL, demo replies flag, crop and region lists |

### Screens

| Screen | Purpose |
|---|---|
| Splash | Restore the saved session while showing the brand |
| Login / Sign up | Local account access and demo shortcut |
| Dashboard | Farmer overview and primary action |
| New sickness review | Photo, crop, region, symptoms and submission |
| Request detail | Diagnosis or pending state, advisory, expert note, case chat |
| History | All requests with status filters |
| Expert chat | General or case-specific local conversation |
| Profile | Editable account details and sign out |

---

## 9. Implemented Features — 70%

This milestone represents approximately **70% of the planned Flutter
application scope**. The percentage refers to the mobile client, not to the
entire multi-component platform.

| Area | Completion | Evidence |
|---|---|---|
| Authentication and session | Complete for local demo | Signup, login, duplicate-email and wrong-password handling, session restore, logout |
| Farmer profile | Complete for planned V1 fields | Editable name, phone and region, persisted |
| Dashboard and navigation | Complete | Greeting, statistics, recent requests, drawer routes |
| Camera and gallery | Complete | `image_picker`, camera/gallery sheet, durable image copy |
| Image validation | Complete for this milestone | Existence check and 15 MB guard with clear messages |
| Submission | Complete | Crop, region, symptoms, local persistence before inference |
| AI integration | Complete | Real HTTP call to the existing model, tested end to end |
| Diagnosis display | Complete | Class, confidence, probabilities, advisory, inference time, model version |
| History and detail | Complete for V1 | Status filters, newest-first list, full detail page |
| Local persistence | Complete | Users, sessions, requests, images and chat stored on device |
| Offline queue | Complete for AI retry | Pending status, automatic retry, manual retry, clear notices |
| Chat UI and persistence | Complete as local demo | General and case threads, simulated replies clearly labelled |
| Design system | Complete | Material 3 theme and reusable widgets |
| Accessibility basics | Partial but improved | Tooltips and semantic labels on key icon actions |
| Automated tests | Expanded | 27 passing tests across models, auth, review state and widgets |
| Documentation | Complete for this milestone | This README and the mobile README aligned with reality |

### What changed in this milestone

- Added an injectable `DiagnosisPredictor` to `ReviewController`, preserving the
  real `MlService.predict` default while making offline behaviour testable.
- Added `retryDiagnosis`, retry state and last-attempt tracking.
- Added a pending-diagnosis card with a manual **Retry AI analysis** button and
  success/failure feedback.
- Surfaced the controller's specific offline notice on the detail page.
- Added image existence and 15 MB size validation before submission.
- Added a send-message tooltip in chat.
- Bumped the application version to `0.7.0+1`.
- Added model, authentication, review-controller and widget tests.
- Rewrote the project documentation to match the real implementation.

---

## 10. Partially Implemented Features

These features have a working foundation but do not yet meet the full planned
scope. They are **not** claimed as complete.

| Feature | Working now | Missing |
|---|---|---|
| Expert communication | Local general and case threads, persisted messages, labelled simulated replies | Real agronomist accounts, server delivery, real-time updates, attachments, unread counts, delivery states |
| Offline synchronisation | Pending queue, automatic AI retry, manual retry, last-attempt display | Connectivity listener, background worker, exponential backoff, retry limits, visible queue, server sync, conflict handling |
| Diagnosis history | Newest-first list and status filters | Search, crop/region/date filters, sorting, summary statistics, CSV/PDF export |
| Farmer profile | Name, phone, region, statistics, sign out | Password change, avatar, language, notification settings |
| Accessibility | Tooltips and semantic labels on key actions | Full screen-reader audit, dynamic type, contrast and tap-target audit, RTL support |
| Testing | 27 unit and widget tests | Integration tests, golden tests, API contract tests, performance profiling |
| Backend readiness | `ApiClient` documents the REST contract | Wiring authentication, submissions and chat to Django |
| Notifications | In-app status and snackbars | Push notifications and deep links |

---

## 11. Remaining Development Roadmap — 30%

The roadmap contains only genuine future work. Basic versions of history,
offline retry and chat already exist; the roadmap describes their advanced
replacements, not features that are already complete.

### Phase 1 — Advanced offline synchronisation and reliability (P1)

**Why:** Retry currently works only while the app is open and only for AI
diagnosis.

- Add connectivity awareness.
- Add a background sync worker for pending diagnoses and future server uploads.
- Add exponential backoff and retry limits.
- Show a visible sync queue with per-item status.
- Handle duplicate submissions and conflict resolution.
- Add a manual "sync all" action.

**Outcome:** Submissions and diagnoses recover reliably after connectivity loss
or app termination. **Indicative effort:** 2–3 weeks.

### Phase 2 — Real expert communication and notifications (P1)

**Why:** Chat is a local simulation; the app cannot yet reach a real agronomist.

- Replace simulated replies with REST/WebSocket chat when a backend exists.
- Add delivery states, unread counts and typing indicators.
- Support image attachments in chat.
- Add push notifications for diagnosis ready, expert reply and status change.
- Add deep links from notifications to the relevant case.

**Outcome:** Farmers can communicate with an agronomist and receive timely
updates. **Indicative effort:** 3–4 weeks.

### Phase 3 — Advanced diagnosis history and insights (P2)

**Why:** History currently supports status filters only.

- Search by crop, region, symptoms or expert note.
- Filter by crop, region, date range and status.
- Sort by date, confidence or status.
- Add summary statistics and trend views.
- Export history as CSV or PDF.

**Outcome:** Farmers can find and analyse past cases efficiently.
**Indicative effort:** 2 weeks.

### Phase 4 — Additional farmer-oriented features (P2)

**Why:** The review flow is complete, but day-to-day follow-up is missing.

- Treatment reminders and follow-up scheduling.
- Mark treatment as completed and record the outcome.
- Offline advisory and crop-guide library.
- Multi-farm/plot profiles with geo-tagging.
- Image-quality guidance before capture (blur and lighting checks).
- Share a diagnosis as text or image.

**Outcome:** The app supports the farmer after diagnosis, not only during
submission. **Indicative effort:** 3 weeks.

### Phase 5 — AI capabilities and model evolution (P2/P3)

**Why:** The current model supports three classes and requires a reachable
service.

- Expand crops and disease classes.
- Add "not a leaf" and low-confidence rejection.
- Add confidence thresholds and clearer uncertainty messaging.
- Add on-device inference with TensorFlow Lite for offline diagnosis.
- Add model versioning, prediction feedback and a retraining workflow.
- Improve preprocessing and robustness.

**Outcome:** Broader, more robust and eventually offline-capable diagnosis.
**Indicative effort:** 3–4 weeks.

### Phase 6 — UI/UX, accessibility and localisation (P3)

**Why:** The UI is polished but English-only and not fully accessibility-audited.

- Arabic and French localisation, including RTL layouts.
- Dynamic type and large-text support.
- Screen-reader labels and focus order.
- Contrast and tap-target audit.
- Dark mode.
- Onboarding and improved empty/error states.

**Outcome:** The app is usable by a wider farmer audience.
**Indicative effort:** 2–3 weeks.

### Phase 7 — Testing, performance and final documentation (P3)

**Why:** Current tests cover a small part of the app.

- Widget and integration tests for the full farmer journey.
- Golden tests for key screens.
- API contract tests with the ML service.
- Performance profiling: startup, image loading, list scrolling and memory.
- Image caching and lazy-loading improvements.
- Final screenshots, user manual and academic report material.

**Outcome:** A stable, measurable and presentation-ready application.
**Indicative effort:** 2–3 weeks.

### Priority summary

| Priority | Workstream | Expected outcome |
|---|---|---|
| P1 | Background sync and reliability | No lost submissions; reliable recovery |
| P1 | Real chat and push notifications | Real expert communication |
| P2 | Advanced history and farmer follow-up | Better analysis and post-diagnosis support |
| P2 | AI expansion and on-device inference | Broader, offline-capable diagnosis |
| P3 | Localisation, accessibility, performance | Wider usability and final polish |

---

## 12. Installation and Configuration

### Prerequisites

| Tool | Version used | Notes |
|---|---|---|
| Flutter | 3.47.9 stable | Dart 3.13.7 |
| Android SDK | Installed | Required for Android builds |
| Java | 17+ | Gradle requires a modern JDK |
| Xcode | macOS only | Required for iOS builds |
| Python | 3.10+ | Only for the existing ML service |

Verify the Flutter toolchain:

```powershell
flutter --version
flutter doctor
```

### Install Flutter dependencies

```powershell
cd apps/mobile
flutter pub get
```

### Configure the ML endpoint

Defaults:

| Define | Default | Meaning |
|---|---|---|
| `ML_ENDPOINT` | `http://10.0.2.2:8000` | ML inference base URL; empty disables AI |
| `API_BASE_URL` | *(empty)* | Prepared Django base URL; empty keeps local demo mode |
| `DEMO_REPLIES` | `true` | Simulated expert replies when no backend is configured |

- **Android emulator:** the default `10.0.2.2` maps to the host machine.
- **Physical Android phone:** pass the computer's LAN address.
- **iOS simulator:** pass `http://127.0.0.1:8000`.

Example:

```powershell
flutter run --dart-define=ML_ENDPOINT=http://192.168.1.20:8000
```

No API keys or secrets are required for the local demo.

---

## 13. How to Run the Application

### 1. Start the existing ML service

```powershell
cd apps/ml
.\venv\Scripts\python.exe -m uvicorn serve:app --host 0.0.0.0 --port 8000
```

Health check:

```powershell
curl http://127.0.0.1:8000/health
```

If the ML service is not running, the Flutter app still works: submissions are
stored locally and queued for expert review.

### 2. Run the Flutter app

```powershell
cd apps/mobile
flutter pub get
flutter run
```

### 3. Demo account

- **Email:** `demo@agrisense.app`
- **Password:** `demo1234`
- Or tap **Try the demo account** on the login screen.

### 4. Suggested demonstration flow

1. Sign in with the demo account.
2. Open the dashboard and the hamburger drawer.
3. Tap **Check a sick crop**.
4. Choose a leaf photo from the gallery or camera.
5. Select crop and region, add optional symptoms.
6. Submit and show the real AI class, confidence, probabilities and advisory.
7. Open **History**, test the status filters and reopen the case.
8. Open the case chat and send a message; note the labelled demo reply.
9. Edit the profile and confirm it persists after reopening.
10. Stop the ML service, submit a new photo, show the pending state, restart the
    service and tap **Retry AI analysis** to show the diagnosis appear.

---

## 14. Testing and Validation

### Static analysis

```powershell
cd apps/mobile
flutter analyze
```

Actual result:

```text
Analyzing mobile...
No issues found!
```

### Automated tests

```powershell
cd apps/mobile
flutter test
```

Actual result:

```text
+27: All tests passed!
```

| Test file | Tests | Coverage |
|---|---:|---|
| `test/models_test.dart` | 5 | `Diagnosis`, `ReviewRequest`, `AppUser`, `ChatMessage` serialisation and advisory mapping |
| `test/auth_controller_test.dart` | 7 | Signup, duplicate email, login errors, demo login, profile update, session restore, logout |
| `test/review_controller_test.dart` | 8 | Diagnosis creation, offline queue, manual retry success/failure, automatic sync, chat persistence, per-farmer isolation |
| `test/widget_test.dart` | 7 | Validators, signed-out screen, demo sign-in, history filtering, pending retry card |

### Build

```powershell
cd apps/mobile
flutter build apk --debug
```

Actual result:

```text
√ Built build\app\outputs\flutter-apk\app-debug.apk
```

APK path:

```text
apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

### Runtime validation

Validated on the Android emulator `Medium_Phone_API_36.1` (API 36.1):

| Check | Result |
|---|---|
| Install debug APK | Success |
| Launch `com.agrisense.agrisense` | Activity resumed, no crash |
| Session restore | Existing demo session restored |
| Dashboard | Greeting, region, statistics and recent request rendered |
| Review form | Photo section, crop/region dropdowns, symptoms and submit action rendered |
| Request detail | Real diagnosis card rendered with `Healthy`, `99.3% confidence`, probabilities, advisory and model version |
| Chat | Case chat rendered with labelled demo-mode notice and send action |
| ML health | `status: ok`, model loaded |
| ML predict | `Healthy`, confidence `0.7461`, inference `106.3 ms` |

### Regression checks

- Existing navigation and screens remain reachable.
- Local data and images remain readable.
- The ML request/response contract is unchanged.
- No Django, AWS, Terraform, CI/CD or Ionic files were modified.
- `flutter analyze` reports no issues.
- The debug APK builds successfully.

---

## 15. Screenshots

No screenshots are committed in this repository yet. Capturing final screenshots
is part of Phase 7 of the roadmap.

The runtime validation above was performed with the Android emulator and its UI
hierarchy, which confirmed the dashboard, review form, diagnosis detail and chat
screens render correctly. To capture screenshots for the academic report:

```powershell
adb exec-out screencap -p > dashboard.png
```

Recommended screenshots for the final report:

1. Login screen with the demo shortcut.
2. Dashboard with statistics and recent requests.
3. New review screen with a selected leaf photo.
4. Diagnosis detail with confidence and probabilities.
5. Pending case with the **Retry AI analysis** button.
6. History with status filters.
7. Case chat with the demo-mode notice.
8. Profile screen.

---

## 16. Known Limitations

- Accounts and sessions are stored on the device; there is no server
  authentication.
- Expert replies are simulated locally and labelled as demo mode.
- `ApiClient` is prepared but not connected to a Django backend.
- Offline recovery works while the app is running; there is no background worker
  or connectivity listener.
- The AI model supports three classes only: `Healthy`, `Powdery` and `Rust`.
- Advice is static per class and is not generated by a language model.
- The ML service must be reachable over HTTP for inference; cleartext HTTP is
  enabled for the local demo and must be replaced with HTTPS in production.
- History supports status filters only; there is no search, date range, crop
  filter, sorting or export.
- There is no password reset, avatar upload, language setting or notification
  preference.
- Accessibility is improved but not fully audited for screen readers, dynamic
  type, contrast or RTL.
- There are no integration, golden or performance tests yet.
- The project is a capstone demonstration, not a production deployment.

---

## 17. Future Improvements

Beyond the phased roadmap, the following improvements would strengthen the
project:

- Connect the Flutter client to the Django REST API and shared PostgreSQL data.
- Move inference behind the backend so the phone needs only one trusted endpoint.
- Add agronomist confirmation and correction workflows visible to the farmer.
- Introduce an offline advisory library and treatment reminders.
- Add French and Arabic localisation for the target user base.
- Add on-device inference for low-connectivity regions.
- Add analytics for regional disease trends without exposing farmer identity.
- Add end-to-end tests and performance budgets.
- Prepare final screenshots, a user manual and the academic defence material.

---

## 18. Project Status

| Aspect | Status |
|---|---|
| Flutter milestone | **~70% complete** |
| Version | `0.7.0+1` |
| Core farmer journey | Working end to end |
| Real AI integration | Working against the existing FastAPI bridge |
| Offline pending/retry | Working with automatic and manual retry |
| Expert chat | Local demo only |
| Backend integration | Not implemented; adapter prepared |
| Static analysis | No issues |
| Automated tests | 27 passing |
| Debug APK | Built successfully |
| Runtime validation | Android emulator, core screens verified |
| Remaining work | Documented in the 30% roadmap |
| Django, AWS, DevOps, CI/CD, Ionic | Out of scope and untouched |

**Conclusion:** the Flutter application is a stable, demonstrable and honestly
documented ~70% milestone. The core farmer workflow works against the real AI
model, local persistence and offline retry are functional, and the remaining 30%
is clearly scoped for future development.

---

## Related documentation

- Detailed mobile documentation: [`apps/mobile/README.md`](apps/mobile/README.md)
- ML pipeline, model card and inference contract: [`apps/ml/README.md`](apps/ml/README.md)

## License

Academic capstone project. Dataset and model attribution are documented in
`apps/ml/README.md`.
