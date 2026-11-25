# AgriSense: traceability matrix

Requirement ↔ implementation ↔ test(s) ↔ tool ↔ result, as asked by the *Cahier des Charges
Projet ISO25010* (sections 4, 6, 7 and 8).

**Golden rule (section 8).** Every result below comes from a real run, with its date and where
the proof is kept: the reports in [`reports/`](reports/) and the log of every run,
[`reports/RUNS.md`](reports/RUNS.md). ✅ means the test ran and passed.

## Results of the last run of each layer (2026-11-11)

Each layer is run by `testing/run.sh` and logged in [`reports/RUNS.md`](reports/RUNS.md).

| Layer | Result | Report |
| --- | --- | --- |
| unit-backend | 87 tests (+ 13 subtests) passed, **coverage 92.26 %** | `reports/unit-backend/` (JUnit XML, coverage HTML/XML) |
| unit-dashboard | 15/15 passed, line coverage 58.29 % | `reports/unit-dashboard/` (JUnit XML, coverage HTML) |
| unit-mobile | 34 passed | `reports/unit-mobile/` (JSON, lcov) |
| unit-ml | 23/23 passed (incl. REL-10, inference offline) | `reports/unit-ml/` (JUnit XML) |
| reliability | REL-7: 9/9 checks after `docker compose down` + `up` | `reports/reliability/` (JSON result, stack log) |
| perf | 20 users, 1,790 requests, 0 failed, read p95 ≤ 130 ms, 104/104 uploads diagnosed | `reports/perf/` (Locust HTML, CSV, `summary.json`) |
| sast | Bandit 0 issues, Ruff 0 errors, Django `check --deploy` (security) no issues | `reports/sast/` (HTML, JSON, text) |
| api | 240/240 assertions over 162 requests (Newman): rights matrix, CRUD, rules, workflow, search, contract | `reports/api/` (HTML, JUnit XML) |
| e2e | 56/56 on Chromium + Firefox (28 tests × 2). Found and fixed: the chat Send button reloaded the page and lost the message; text contrast below WCAG AA; the hidden low-confidence warning colour | `reports/e2e/` (HTML report, JUnit XML) |
| sca | 0 known vulnerabilities in the backend (runtime + dev requirements) and the dashboard. The first run found known CVEs in Pillow 12.3.0, DRF 3.18.1, filelock, certifi, brotli and zod (high); all were upgraded and the re-run passed | `reports/sca/` (JSON) |
| quality | Cyclomatic complexity: backend 94 functions, average 2.0, max 10; ML 54 functions, average 2.13, max 10; none above 10 | `reports/quality/` (JSON, text) |
| k8s | Kubernetes manifests: 0 errors; the backend image run as the manifests require: 13/13 checks | `reports/k8s/` (text) |

Paths in the "Test" columns:

- `backend/` means `apps/backend/`.
- `dashboard/` means `apps/dashboard/src/app/`.
- `mobile/` means `apps/mobile/test/`.
- `ml/` means `apps/ml/tests/`.

---

## 1. Functional requirements (cahier, section 4)

### EF-01: Authentication and roles (≥ 3 profiles with different rights)

**Implementation:**

- **Roles.** `backend/accounts/models.py` defines `User.role` (`farmer`, `agronomist`, `admin`).
- **Permissions.** `backend/accounts/permissions.py` has `IsFarmer`, `IsAgronomist` and `IsAdmin`.
- **Sign-in for the web dashboard.** JWT in HttpOnly cookies with a CSRF check
  (`CookieJWTAuthentication`).
- **Sign-in for the mobile app.** Bearer JWT (`BearerJWTAuthentication`, `/api/auth/token/…`).
- **Dashboard pages.** Each role's pages are protected by route guards (`dashboard/app.routes.ts`).

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-01.1 | Sign-in with username **or** email; `/me` returns the user | `backend/accounts/tests.py::AuthenticationApiTests::test_login_accepts_username_or_email_and_me_uses_access_cookie` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.2 | Wrong credentials are refused | `…::test_login_rejects_invalid_credentials`, `MobileTokenApiTests::test_token_login_rejects_invalid_credentials` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.3 | Self sign-up only creates farmers | `…::test_registration_only_creates_farmers`, `…::test_registration_still_accepts_an_explicit_farmer_role`, `MobileTokenApiTests::test_token_registration_creates_a_farmer_and_signs_in` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.4 | Tokens are HttpOnly cookies on the web | `…::test_registration_creates_user_and_sets_http_only_tokens` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.5 | Mobile tokens: returned in the body, Bearer works without CSRF, invalid token refused | `MobileTokenApiTests::test_token_login_returns_tokens_in_the_body_and_no_cookies`, `…::test_bearer_token_authenticates_writes_without_csrf`, `…::test_invalid_bearer_token_is_rejected` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.6 | Refresh rotates the token, logout revokes it, a deactivated user cannot refresh | `MobileTokenApiTests::test_refresh_rotates_and_the_old_refresh_token_stops_working`, `…::test_logout_revokes_the_refresh_token`, `…::test_refresh_rejects_tokens_of_deactivated_users` | Integration | Django test runner | ✅ 100/100 (2026-11-11, saved) |
| EF-01.7 | Each role lands on its own home page; farmers are kept out of the review queue and agronomists out of user management | `dashboard/app.spec.ts` ("lands each role…", "keeps farmers out…", "keeps agronomists out…") | Unit (front) | Vitest | ✅ 15/15 (2026-11-11, `reports/unit-dashboard/`) |
| EF-01.8 | The web session refreshes once and replays the request; concurrent requests share one refresh; expired → sign-in | `dashboard/auth.interceptor.spec.ts` (4 tests) | Unit (front) | Vitest | ✅ 15/15 (2026-11-11, `reports/unit-dashboard/`) |
| EF-01.9 | Mobile: tokens stored, one refresh with replay, session expiry, farmers only | `mobile/api_client_test.dart`, `mobile/controllers_test.dart` (AuthController group) | Unit (mobile) | flutter test | ✅ 34/34 (2026-11-11) |
| EF-01.10 | Admin manages users and roles but cannot demote or deactivate themselves; non-admins are refused | `backend/accounts/tests.py::UserManagementApiTests` (3 tests) | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-01.11 | Rights per role checked end to end through the real UI (3 accounts): each role's home, hidden links, guarded URLs, API 403, sign-out | `e2e/tests/auth-and-roles.spec.ts` (9 tests) | E2E | Playwright | ✅ Chromium + Firefox, 56/56 (2026-11-11, `reports/e2e/`) |
| EF-01.12 | Rights per role checked on the HTTP contract: 14 protected endpoints × 4 (signed out, farmer, agronomist, admin) → 401/403/2xx | `api` folder *02 Rights per role* (56 requests) | API | Postman + Newman | ✅ 240/240 assertions (2026-11-11, `reports/api/`) |

### EF-02: At least 4 linked business entities (1-N, N-N) with full CRUD

**Implementation (`backend/core/models.py`):**

- **The entities:** `Crop`, `Region`, `Disease`, `Submission`, `Diagnosis`, `Correction` and
  `Message`, plus `User`.
- **1-N relations:**
  - Farmer → Submission
  - Crop → Submission
  - Region → Submission
  - Submission → Message
- **1-1 relations:**
  - Submission → Diagnosis
  - Diagnosis → Correction
- **N-N relation:** `Disease.crops` ↔ `Crop`.

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-02.1 | Reference data (crops, regions, diseases): everyone reads, only admins add | `backend/core/tests.py::ReferenceDataTests::test_only_admins_can_add_reference_data` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-02.2 | The seeded diseases match the model's classes (N-N data) | `ReferenceDataTests::test_seeded_diseases_match_the_model_classes` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-02.3 | Submission: create, list, detail | `SubmissionWorkflowTests::test_full_workflow_from_photo_to_closed_case` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-02.4 | **Full CRUD on Crop, Region, Disease** (admin): create, read, update (PUT/PATCH), delete; the Disease ↔ Crop N-N link is editable | `ReferenceDataCrudTests::test_admin_can_create_read_update_and_delete_a_crop`, `…::test_admin_can_update_and_delete_regions`, `…::test_admin_can_relink_a_disease_to_its_crops`, `…::test_only_admins_can_change_or_delete_reference_data` | Integration | Django test runner | ✅ 100/100 (2026-11-11, console) |
| EF-02.5 | **Full CRUD on Submission**: the owner edits (crop, region, description, location) or deletes it while it is `submitted`; the photo file is removed with it; an admin can delete any submission | `SubmissionCrudTests::test_rule_8_farmer_can_edit_their_submission_while_it_waits`, `…::test_rule_8_farmer_can_delete_their_submission_and_its_photo`, `…::test_edits_cannot_touch_status_owner_or_half_a_location`, `…::test_only_the_owner_can_change_a_submission`, `…::test_admin_can_delete_any_submission` | Integration | Django test runner | ✅ 100/100 (2026-11-11, console) |
| EF-02.6 | CRUD through the dashboard UI: admin Reference data page (crops, regions, diseases with their N-N crops; in-use delete refused, RG-07); farmer edits and deletes a pending request (RG-08) | `e2e/tests/crud.spec.ts` (6 tests) | E2E | Playwright | ✅ Chromium + Firefox, 56/56 (2026-11-11, `reports/e2e/`) |

### EF-03: Status workflow with transition rules

**Implementation:**

- **The four statuses.** `Submission.Status` goes submitted → diagnosed → reviewed → closed.
- **Transition rule.** `Submission.advance_to()` refuses any skip or step backwards.
- **Who can do what.**
  - The model diagnoses (through the worker).
  - An agronomist or admin reviews (`/review/`) and closes (`/close/`).
  - Only an agronomist can re-run the model (`/prediction/`).

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-03.1 | The whole cycle from photo to closed case | `SubmissionWorkflowTests::test_full_workflow_from_photo_to_closed_case` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-03.2 | Status only moves forward, one step at a time (= RG-04) | `BusinessRuleTests::test_rule_4_status_only_advances_in_order` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-03.3 | Only farmers submit; only agronomists re-run the model | `SubmissionWorkflowTests::test_only_farmers_can_submit`, `…::test_farmer_cannot_rerun_the_model`, `…::test_agronomist_can_rerun_the_model_once_it_is_available` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-03.4 | The diagnosis runs in the background; the upload returns at once | `BackgroundPredictionTests::test_upload_returns_before_the_model_runs` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-03.5 | The workflow done through the UI with the real model: the farmer uploads, the worker diagnoses, the agronomist finds it with search, they chat, the agronomist corrects and closes; closed = read-only | `e2e/tests/diagnosis-workflow.spec.ts` | E2E | Playwright | ✅ Chromium + Firefox, 56/56 (2026-11-11, `reports/e2e/`) |

### EF-04: Dashboard (aggregated indicators, filters)

**Implementation:**

- **API.** `StatsView` (`/api/stats/`), `MapView` (`/api/map/`) and `ModelPerformanceView`
  (`/api/model-performance/`).
- **Dashboard pages.** `dashboard/dashboard/`, `map/` and `performance/`.

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-04.1 | Stats summarise statuses, labels, the trend and model agreement | `FilterAndStatsTests::test_stats_summarise_status_labels_trend_and_model_agreement` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-04.2 | Stats honour the date filters | `FilterAndStatsTests::test_stats_honour_date_filters` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-04.3 | Map points carry their verified label; a confusion matrix is built from the reviews | `MapAndPerformanceTests::test_map_returns_located_points_with_their_verified_label`, `…::test_model_performance_builds_confusion_matrix_from_reviews` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-04.4 | Farmers cannot read stats, the map or performance | `FilterAndStatsTests::test_farmers_cannot_read_stats`, `MapAndPerformanceTests::test_farmers_cannot_read_the_map_or_performance` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-04.5 | The dashboard page shows the indicators and its filters change them | `e2e/dashboard.spec.ts`: the cards, charts and status strip match `/api/stats/`; the region filter narrows them and "All regions" restores them; an empty date range gives 0 and the empty-chart messages | E2E | Playwright | ✅ 56/56 on Chromium + Firefox (2026-11-11, `reports/e2e/`) |

### EF-05: Search and filtering on a high-volume entity

**Implementation:**

- **Filter class.** `backend/core/filters.py::SubmissionFilter` filters by date range, status,
  predicted class and min/max confidence.
- **Search.** `search_fields` covers the description, crop and farmer, plus ordering; pages hold
  20 results.

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-05.1 | Filter by status and predicted class | `FilterAndStatsTests::test_submissions_can_be_filtered_by_status_and_predicted_class` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-05.2 | Empty filters are dropped from the query string | `dashboard/api.service.spec.ts` ("drops empty filters…") | Unit (front) | Vitest | ✅ 15/15 (2026-11-11, `reports/unit-dashboard/`) |
| EF-05.3 | Free-text search (description, farmer), status filter (and an invalid one → 400), ordering both ways, pagination (20 per page, next/previous, past the end → 404) | `api` folder *07 Search, filters, ordering, pagination* | API | Postman + Newman | ✅ 240/240 assertions (2026-11-11, `reports/api/`) |
| EF-05.4 | Search and filters stay fast on a large data set (thousands of submissions) | `testing/perf/locustfile.py` (search, filtered + ordered queue, filtered stats) on 5,000 seeded submissions (`seed_perf.py`) | Performance | Locust + a seed script | ✅ search p95 100 ms, queue p95 78 ms, 0 failures (2026-11-11, `reports/perf/`) |

### EF-06: Audit log of sensitive actions (who, what, when)

**Implementation:**

- **Recording.** `django-auditlog` records changes to submissions, diagnoses and corrections.
  `record_audit_actor()` fills in the actor for both cookie and Bearer requests.
- **Reading.** `AuditLogView` (`/api/audit-log/`) is admin-only.

| # | Requirement detail | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-06.1 | Changes are audited; only admins read the log | `TrainingSetAndAuditTests::test_changes_are_audited_and_only_admins_can_read_the_log` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-06.2 | The audit entry names the actor signed in with a cookie | `TrainingSetAndAuditTests::test_audit_entries_record_the_cookie_authenticated_actor` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-06.3 | The audit entry names the actor signed in with a Bearer token (mobile); edits and deletes are audited too | `SubmissionCrudTests::test_edits_and_deletes_are_audited_with_the_mobile_actor` | Integration | Django test runner | ✅ 100/100 (2026-11-11, console) |

### EF-07: At least 5 explicit, documented, testable business rules

Eight rules are defined (see section 2 below). ✅ Each one has at least one dedicated test.

### Further features (beyond the minimum)

| # | Feature | Test(s) | Layer | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| EF-08.1 | Chat per submission: the farmer and the agronomist talk | `MessageTests::test_farmer_and_agronomist_can_chat_about_a_submission` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-08.2 | Chat: other farmers and anonymous users are refused | `MessageTests::test_other_farmers_cannot_read_or_post_in_a_thread`, `…::test_anonymous_users_cannot_read_threads` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-08.3 | Chat: text is required, a length limit applies, `after` is validated, closed cases are read-only | `MessageTests::test_messages_must_have_text_and_stay_under_the_limit`, `…::test_after_must_be_a_message_id`, `…::test_closed_cases_are_read_only` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-08.4 | Chat: the client reads the whole thread, then only newer messages | `dashboard/api.service.spec.ts` ("reads a whole chat thread…"), `mobile/controllers_test.dart` ("reads chat threads incrementally…") | Unit (front, mobile) | Vitest, flutter test | ✅ mobile 34/34, dashboard 15/15 (2026-11-11, saved reports) |
| EF-09.1 | Training-set export: closed cases with their verified labels | `TrainingSetAndAuditTests::test_training_set_exports_closed_cases_with_verified_labels` | Integration | Django test runner | ✅ 100/100 (2026-11-11) |
| EF-10.1 | ML: data pipeline, model, metrics and checkpoint contract | `ml/test_data_and_models.py`, `ml/test_train_and_infer.py` (23 tests) | Unit | pytest | ✅ 23/23 (2026-11-11, `reports/unit-ml/`) |
| EF-11.1 | Mobile app: models parse the API, screens behave (sign-in, sign-up errors, waiting for the model, the verdict, chat, history) | `mobile/models_test.dart`, `mobile/widget_test.dart` | Unit / widget | flutter test | ✅ 34/34 (2026-11-11) |
| EF-11.2 | Mobile app against a real server: sign-up → upload → diagnosis → chat → review → sign-out | `mobile/live_api_test.dart` | System | flutter test + live Django | ✅ Passed against a live Django server (2026-11-10) |
| EF-12.1 | Dashboard in English and Arabic (right to left); the build fails if a key is missing | Build-time type check of `i18n/ar.ts`; `e2e/accessibility.spec.ts` (Arabic page, right to left) | Static + E2E | Angular build, Playwright | ✅ The dashboard compiles in every E2E run and the Arabic page passes the audit (2026-11-11, `reports/e2e/`) |

---

## 2. Business rules

Defined in `AgriSense — Project Overview.md` and implemented in the backend. Each rule has its own
test, named `test_rule_N_…`.

| ID | Rule | Implemented in | Test(s) | Tool | Status |
| --- | --- | --- | --- | --- | --- |
| RG-01 | A farmer can only read and list their own submissions | `SubmissionListCreateView.get_queryset`, `SubmissionImageView` | `BusinessRuleTests::test_rule_1_farmers_only_see_their_own_submissions`, `SubmissionImageTests::test_photos_are_only_served_to_people_who_can_see_the_submission` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-02 | Only an agronomist or admin can create a correction | `SubmissionReviewView` (`IsAgronomist`) | `BusinessRuleTests::test_rule_2_only_agronomists_and_admins_can_correct` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-03 | At most one diagnosis per submission and one correction per diagnosis | 1-1 relations in `core/models.py` | `BusinessRuleTests::test_rule_3_one_diagnosis_per_submission_and_one_correction_per_diagnosis` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-04 | Status only advances in order; skipping or going back is refused | `Submission.advance_to()` | `BusinessRuleTests::test_rule_4_status_only_advances_in_order` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-05 | Uploads are images only (the content is checked, not the claimed type), at most 5 MB, with EXIF removed | `core/serializers.py` (`MAX_IMAGE_BYTES`), `core/images.py` | `BusinessRuleTests::test_rule_5_uploads_must_be_images_of_at_most_5_mb`, `…::test_rule_5_checks_the_file_contents_not_the_claimed_type`, `…::test_uploads_are_stored_without_exif_metadata` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-06 | Five failed logins lock the account for one hour | django-axes (`AXES_FAILURE_LIMIT=5`, `AXES_COOLOFF_TIME=1h`) | `AuthenticationApiTests::test_rule_6_five_failed_logins_lock_the_account` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-06b | Sign-in and sign-up have their own rate limits (10/min and 5/hour) | `DEFAULT_THROTTLE_RATES` | `AuthenticationApiTests::test_sign_in_and_sign_up_have_their_own_rate_limits` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-07 | Reference data still in use (by a submission, diagnosis or correction) cannot be deleted; the API answers 409 `in_use` | `on_delete=PROTECT` in `core/models.py`, `ReferenceDetailView.perform_destroy` | `ReferenceDataCrudTests::test_rule_7_reference_data_in_use_cannot_be_deleted` | Django test runner | ✅ 100/100 (2026-11-11) |
| RG-08 | A farmer can edit or delete their own submission only while it is `submitted` (before the model diagnoses it); the row is locked so the worker cannot diagnose it mid-edit | `SubmissionDetailView.check_change_allowed` | `SubmissionCrudTests::test_rule_8_…` (3 tests) | Django test runner | ✅ 100/100 (2026-11-11) |

Seven of the eight rules are also checked **from outside** over HTTP by the Newman collection (RG-01, RG-02,
RG-03, RG-04, RG-05, RG-07, RG-08; RG-06's lockout stays in the backend tests so the shared test
accounts are not locked) — ✅ 2026-11-11. Still to build: RG-05 through the UI. RG-01, RG-02, RG-04, RG-07 and RG-08 are covered by the E2E suite (2026-11-11).

---

## 3. Quality requirements: ISO/IEC 25010 (cahier, sections 6 and 7)

### ISO-6.1 Functional suitability

**Requirement:** every feature in section 4 is implemented and correct.

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Unit / integration (backend) | The 65 Django tests (sections 1 and 2 above) | Django test runner (pytest-django is installed too) | ✅ 100/100 (2026-11-11, `reports/unit-backend/junit.xml`) |
| Unit (dashboard) | 12 Vitest specs | Vitest (`ng test`) | ✅ 2026-11-11, saved report |
| Unit (mobile) | 34 Flutter tests | flutter test | ✅ 34 passed (2026-11-11, `reports/unit-mobile/`) |
| Unit (ML) | 23 pytest tests | pytest | ✅ 2026-11-11, saved report |
| API contract | Every endpoint: HTTP codes, response structure (JSON Schema), rights per role, both auth methods | Postman + Newman (HTML report) | ✅ 240/240 assertions (2026-11-11, `reports/api/`) |
| E2E | Farmer journey (upload) and agronomist journey (review, close, chat) in the real dashboard | Playwright (HTML report, traces) | ✅ Chromium + Firefox, 56/56 (2026-11-11, `reports/e2e/`) |

### ISO-6.2 Performance efficiency

**Requirement:** under load, p95 response time **< 500 ms with 20 simultaneous users** on the main
read endpoints (list and filter submissions, stats), plus a measured upload time.

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Load test | `testing/perf/locustfile.py` with 20 users (15 farmers, 5 agronomists), mixed traffic, on the Docker stack (gunicorn + PostgreSQL + nginx + worker) with 5,000 seeded submissions | Locust 2.46.7, HTML + CSV + `summary.json` | ✅ 1,790 requests, 0 failed, every read p95 < 500 ms (worst 130 ms); upload p95 75 ms; sign-in p95 730 ms (password hashing, outside the read target); 104/104 uploads diagnosed (2026-11-11, `reports/perf/`) |

Note for this test: the API throttles at 120 requests/min per user. The load test uses one account
per simulated user, so that limit is unchanged; only the per-IP sign-in limit is raised
(`THROTTLE_LOGIN=200/min` in `testing/perf/perf.env`) because all users sign in from one machine.

### ISO-6.3 Compatibility

**Requirement:** the dashboard works in ≥ 2 browsers, and the API serves two different clients
(the Angular web app with cookies and the Flutter app with Bearer tokens) side by side.

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Multi-browser | The same E2E suite on Chromium and Firefox | Playwright projects | ✅ Same 28 tests on each browser, 56/56 (2026-11-11, `reports/e2e/`) |
| Coexistence | Both auth methods on the same API (EF-01.4 and EF-01.5), and the Flutter app running in a browser | Django tests, `live_api_test.dart`, Flutter web build | ✅ Django tests 100/100; ✅ web build OK (2026-11-10) |
| API contract | The OpenAPI schema (`/api/schema/`) is valid OpenAPI 3 and documents every path the collection calls | drf-spectacular + Newman | ✅ 240/240 assertions (2026-11-11, `reports/api/`) |

### ISO-6.4 Usability

**Requirement:** the farmer and agronomist journeys are validated, with basic accessibility
(labels, contrast, keyboard) and two languages (English, and Arabic right to left).

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| E2E journeys | The farmer and agronomist journeys finish without errors | Playwright | ✅ Chromium + Firefox, 56/56 (2026-11-11, `reports/e2e/`) |
| Accessibility | No serious or critical WCAG 2.1 A/AA violation (axe) on 8 pages: sign-in (English and Arabic RTL), request, history, a reviewed case, dashboard, review queue, reference data | `@axe-core/playwright` in `e2e/tests/accessibility.spec.ts` | ✅ 2026-11-11 after fixes: the first runs **failed** (text contrast 2.4–4.1:1 on labels, hints, table headers, footer, workflow steps; and the low-confidence warning colour was hidden by a CSS specificity bug). Colours fixed, now 0 serious/critical on Chromium and Firefox |
| Clear errors | Server errors are shown under the right form field (mobile) | `mobile/widget_test.dart` ("sign-up shows server validation errors…") | ✅ 34/34 (2026-11-11) |

### ISO-6.5 Reliability

**Requirement:** stable behaviour on error or failure, with no data loss and a correct recovery.

The earlier version of this requirement, "no submission lost offline", **no longer applies**:
the offline mode was removed when the mobile app was connected to Django. It is replaced by the
rows below.

| # | Scenario | Test(s) | Tool | Status |
| --- | --- | --- | --- | --- |
| REL-1 | Model unavailable → the submission is kept with a clear error and nothing is lost | `SubmissionWorkflowTests::test_submission_is_kept_with_clear_error_when_model_is_unavailable` | Django test runner | ✅ 100/100 (2026-11-11) |
| REL-2 | The worker retries later while the model is down, then succeeds | `BackgroundPredictionTests::test_worker_retries_later_while_the_model_is_unavailable` | Django test runner | ✅ 100/100 (2026-11-11) |
| REL-3 | Running the worker twice does not diagnose twice (idempotent) | `BackgroundPredictionTests::test_worker_skips_submissions_that_are_already_diagnosed` | Django test runner | ✅ 100/100 (2026-11-11) |
| REL-4 | Invalid model output is recorded, not raised | `BackgroundPredictionTests::test_invalid_model_output_is_recorded_not_raised` | Django test runner | ✅ 100/100 (2026-11-11) |
| REL-5 | A refused or failed upload leaves no row, no file and no queued task: not an image, > 5 MB, half a location, unknown crop, a database error during the insert, a failure to queue the diagnosis | `RefusedUploadTests::test_rel5_refused_uploads_leave_nothing_behind`, `…::test_rel5_database_failure_while_saving_leaves_no_orphan_photo`, `…::test_rel5_failure_to_queue_the_diagnosis_keeps_nothing` | Django test runner (TransactionTestCase) | ✅ 96/96 (2026-11-11). **Found 2 defects, fixed:** orphan photo on insert failure; row kept without its task |
| REL-6 | A database error during a review, a diagnosis or a delete rolls back the whole change, and the retry works | `RollbackOnErrorTests::test_rel6_review_is_all_or_nothing`, `…::test_rel6_diagnosis_is_all_or_nothing`, `…::test_rel6_failed_delete_keeps_the_row_and_the_photo` | Django test runner | ✅ 96/96 (2026-11-11); each test confirmed to fail when the protection is removed |
| REL-7 | Data survives `docker compose down` + `up` (every container recreated): accounts, a reviewed case with chat, photo bytes, and a diagnosis still queued at the restart | `testing/reliability/restart_check.py` via `testing/run.sh reliability` | Docker + script | ✅ 9/9 checks (2026-11-11, `reports/reliability/`) |
| REL-8 | Clients recover from an expired token without losing the request | `dashboard/auth.interceptor.spec.ts`, `mobile/api_client_test.dart` ("refreshes an expired access token once and replays…") | Vitest, flutter test | ✅ mobile 34/34, dashboard 15/15 (2026-11-11, saved reports) |
| REL-9 | The mobile app shows a clear message when the server is unreachable | `mobile/api_client_test.dart` ("reports an unreachable server as a network error") | flutter test | ✅ 34/34 (2026-11-11) |
| REL-10 | The prediction worker starts and diagnoses without internet access (no ImageNet download when loading the trained model) | `ml/test_train_and_infer.py::test_rel10_loading_a_checkpoint_needs_no_network` (blocks weight downloads and sockets, checks identical scores); manual check: inference in the Docker image with `--network none` | pytest, Docker | ✅ 23/23 (2026-11-11). Found by the load test; fixed in `ml/src/models.py` (`pretrained=False` for inference) |

### ISO-6.6 Security

**Requirement:** strong authentication, access control by role, and no known flaw (OWASP Top 10).

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Security tests | RG-01, RG-02, RG-06, EF-01.x, the photo access rules (`SubmissionImageTests`), the `DevCredentialsApiTests` (demo passwords hidden outside DEBUG) | Django test runner | ✅ 100/100 (2026-11-11) |
| SAST | Python code scan | Bandit (`bandit -r accounts core config`), already in CI | ✅ 0 issues (2026-11-11, `reports/sast/bandit.html`) |
| SAST / lint | Lint rules | Ruff (backend) | ✅ 0 errors (2026-11-11, `reports/sast/`) |
| SCA | Known CVEs in Python and npm dependencies | pip-audit, `npm audit`, already in CI | ✅ 2026-11-11: found 60+ advisories (Pillow, DRF, filelock, certifi, brotli, zod) → packages upgraded → re-run 0 (`reports/sca/`, both runs in `RUNS.md`). The ML training environment still has advisories (not deployed; informative) |
| DAST | Scan of the running app: injections, missing headers, cookie flags | OWASP ZAP | Not run, by choice: the security evidence is the security tests, the API rights matrix, SAST, the Django deployment check and SCA |
| Configuration | Argon2, minimum 12-character passwords, CSP, nosniff, frame-deny, HSTS when not DEBUG | Django `check --deploy --tag security --fail-level WARNING` with production settings, in the SAST layer | ✅ No issues (2026-11-11, `reports/sast/check-deploy.txt`); the gate fails with HTTPS off or a weak key (checked). With the local HTTP settings it reports the 4 expected HTTPS-only warnings |
| Attack surface | The production image holds runtime packages only | `requirements.txt` (40 runtime) / `requirements-dev.txt` (60 test, lint, audit, load tools) | ✅ Split 2026-11-11; the image without the 60 dev packages passes the 13 container checks |

### ISO-6.7 Maintainability

**Requirement:** code structured in layers, controlled complexity, and measured coverage
(**≥ 80 %** on the backend, enforced in CI).

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Coverage | Backend coverage report (HTML + XML) | coverage.py / pytest-cov | ✅ **92.26 %** backend (2026-11-11, `reports/unit-backend/coverage-html/`); dashboard 58.22 % lines (informative) |
| Lint / style | 0 Ruff errors | Ruff (`ruff.toml`) | ✅ 2026-11-11, saved report |
| Complexity | Cyclomatic complexity of every Python function (backend + ML), limit 10 | Ruff `C901` with threshold 0, summarised by `testing/quality/complexity.py` (`testing/run.sh quality`) | ✅ backend 94 functions, average 2.0, max 10; ML 54 functions, average 2.13, max 10; 0 above 10; 144/148 grade A (2026-11-11, `reports/quality/`). Dashboard TypeScript not measured (ESLint not installed). Duplication / debt (SonarQube) not done |
| Mobile static analysis | 0 issues | `flutter analyze` | ✅ 2026-11-11, saved report |
| Migrations | No missing migration | `manage.py makemigrations --check` (CI) | ✅ No changes detected (2026-11-11, console) |

### ISO-6.8 Portability

**Requirement:** installation can be reproduced on another machine with a script or containers.

| Layer | What proves it | Tool | Status |
| --- | --- | --- | --- |
| Containers | The Docker Compose stack (PostgreSQL, gunicorn, worker, nginx) builds from the repository and runs; it is created, used and removed by the perf and reliability layers | Docker Compose | ✅ Built and run by `testing/run.sh perf` and `reliability` (2026-11-11, `reports/perf/`, `reports/reliability/`) |
| Kubernetes (prepared) | `deploy/k8s/` manifests are consistent (`validate.py`) and the image runs as they require: non-root, read-only filesystem, migrate Job, health probes (`container-check.sh`) | `testing/run.sh k8s` | ✅ 0 manifest errors, 13/13 container checks (2026-11-11, `reports/k8s/`)|
| Health probes | `/api/health/live/` never touches the database; `/api/health/ready/` answers 503 when it is down (`HealthEndpointTests`, 4 tests) | Django test runner | ✅ 100/100 (2026-11-11) |
| Several clients | The dashboard and the Flutter app (browser build) use the same API | Flutter web build | ✅ Web build succeeded (2026-11-10) |

---

## 4. Summary

| Characteristic | Proof (all with saved reports, 2026-11-11) |
| --- | --- |
| 6.1 Functional suitability | Backend 100/100, dashboard 15/15, mobile 34, ML 23/23, API 240/240 assertions, E2E 56/56 |
| 6.2 Performance efficiency | Locust, 20 users on the Docker stack, 5,000 seeded cases: 0 failures, every read p95 ≤ 130 ms (target 500 ms) |
| 6.3 Compatibility | Two clients on one API; the E2E suite on Chromium and Firefox, 56/56 |
| 6.4 Usability | axe audit of 8 pages (English and Arabic): 0 serious or critical violations after fixes; E2E journeys; mobile form errors |
| 6.5 Reliability | REL-1 to REL-10 (REL-5 found and fixed 2 defects; REL-7 9/9 after a full restart) |
| 6.6 Security | Security tests, API rights matrix (56 checks), Bandit 0, Ruff 0, `check --deploy` no issues, SCA 0 known vulnerabilities after upgrades. DAST (OWASP ZAP) not run, by choice |
| 6.7 Maintainability | Coverage 92.26 % (gate 80 %), Ruff 0, cyclomatic complexity average 2.0, max 10 |
| 6.8 Portability | Docker Compose stack built and run by the test layers; Kubernetes manifests checked (0 errors) and the image run as they require (13/13) |
| Section 4 | EF-01 to EF-07 tested at API level and through the UI, including full CRUD |
