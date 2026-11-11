# AgriSense testing project: what has been done and what comes next

This folder holds the test work for the **"Testing" course project**. The application being tested
is AgriSense itself. The course has two documents:

- **The specification:** `Cahier des Charges Projet ISO25010.pdf`, at the repo root.
- **How the defence works:** 15 minutes per team.

| File | Contents |
| --- | --- |
| [`TRACEABILITY.md`](TRACEABILITY.md) | The traceability matrix: each requirement ↔ its implementation ↔ test(s) ↔ tool ↔ result |
| [`run.sh`](run.sh) | Runs one test layer (or all of them) and writes its reports |
| [`reports/`](reports/) | The reports of the last run of each layer, and [`RUNS.md`](reports/RUNS.md), the log of every run |
| `README.md` (this file) | What was done, why, the current state of each test layer, and the plan |

---

## 1. What the course asks for

### The specification

**The application (section 4):**

- ≥ 3 roles with different rights.
- ≥ 4 linked entities (1-N and N-N) with **full CRUD**.
- A status workflow.
- A dashboard with filters.
- Search on an entity with a lot of data.
- An audit log.
- ≥ 5 testable business rules.

**Quality (section 6).** For each of the **8 ISO/IEC 25010 characteristics**, one concrete
requirement and at least one test or tool that checks it:

- functional suitability
- performance
- compatibility
- usability
- reliability
- security
- maintainability
- portability

**Test layers (section 7):**

- unit
- integration
- API
- E2E
- performance
- reliability
- SAST
- SCA
- DAST
- quality
- compatibility
- portability

Each layer must be runnable and produce a report.

**Deliverables (section 8):**

- the source code in Git;
- a design report;
- the traceability matrix;
- the runnable test suites with their reports;
- the ISO 25010 conformity report, with proof for each characteristic;
- an install guide;
- the defence, with **at least two test layers run live**.

**Golden rule.** No test result may be claimed without proof of a real run. A tool that cannot run
on our machines is documented as such (procedure given, result not available), never simulated.

### The defence

- A live demonstration of the application under real conditions.
- **Running** the test layers live; slides and screenshots are not enough.
- Explaining the test approach, the tools and the results.
- Answering questions about technical choices, the test architecture and the features.

---

## How to run the tests

From the repo root:

```bash
testing/run.sh list                 # the layers
testing/run.sh all                  # every layer that needs no running server
testing/run.sh unit-backend sast    # some layers
npm run test:unit                   # unit-backend unit-dashboard unit-mobile unit-ml
npm run test:security               # sast sca
npm run test:api                    # Newman API contract tests; starts its own backend
npm run test:e2e                    # Playwright; starts its own backend, worker and dashboard
npm run test:perf                   # Locust, 20 users for 3 min on a throwaway Docker stack
npm run test:reliability            # REL-7: data survives docker compose down + up
npm run test:k8s                    # Kubernetes manifests checked offline + image run as k8s would
E2E_BROWSERS=chromium,firefox testing/run.sh e2e
```

The API and E2E layers start a **throwaway** stack (`testing/stack/start-backend.sh`): a fresh
SQLite database and media folder in `testing/stack/.state-<port>/`, the seed data
(`testing/stack/seed.py`: test accounts `e2e_farmer`, `e2e_other_farmer`, `e2e_agronomist`,
`e2e_admin`, pending and reviewed cases, 25 bulk cases for pagination), the real worker and
model. The API layer uses port 8200; the E2E layer uses 8100 plus the dashboard on 4300.
It never touches the development database. Rate limits are lifted on that server only, because
every test signs in from 127.0.0.1. WebKit needs system libraries once:
`cd testing/e2e && sudo env PATH=$PATH npx playwright install-deps webkit`.

The perf layer builds and starts its **own** Docker stack (`testing/perf/docker-compose.perf.yml`,
project `agrisense-perf`, port 8090: PostgreSQL, gunicorn, worker, nginx), seeds it with 5,000
submissions (`testing/perf/seed_perf.py`), runs Locust, checks that the worker diagnosed every
upload, then removes it with its volumes. Your normal `agrisense` stack is not touched.
`PERF_USERS=50 PERF_DURATION=5m testing/run.sh perf` changes the load. The first build is slow
(PyTorch).

Each layer replaces `testing/reports/<layer>/` with fresh reports (JUnit XML, coverage HTML,
Bandit HTML, audit JSON, and the console log) and appends one line to `reports/RUNS.md`: date,
commit, exit code and result. That log is the proof required by the golden rule. Failed runs are
kept in it too.

Prerequisites: the backend venv (`apps/backend/venv`), `npm install` at the root, Flutter at
`~/flutter/bin/flutter` (or `FLUTTER=...`), and the ML venv:

```bash
cd apps/ml && python3 -m venv .venv
.venv/bin/pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu
.venv/bin/pip install -r requirements.txt pytest
```

---

## Open follow-ups (checklist)

Kept up to date after each work session. Done items move to section 2.2.

**Needs you (cannot be done by the assistant):**

- [ ] Install the WebKit system libraries (sudo password), then re-run `npm run test:e2e` so the
      E2E layer covers all three browsers:
      `cd testing/e2e && sudo env PATH=$PATH npx playwright install-deps webkit`
- [ ] User-acceptance session (ISO 6.4): a real person runs the farmer and agronomist scenarios;
      write the sheet (scenario, user, observations, verdict).
- [ ] Install-guide check (ISO 6.8): someone else follows the root `README.md` on another machine.
- [ ] Decide whether to commit `Cahier des Charges Projet ISO25010.pdf` (still untracked).
- [ ] Android SDK licences, if the APK build should be shown (otherwise documented as not
      available).
- [ ] **Kubernetes downloads, when you are ready** (kept for later on purpose): `kubectl`, a local
      cluster (`kind`, `minikube` or `k3d`) and ingress-nginx. Then
      `cp deploy/k8s/overlays/local/secrets.env.example deploy/k8s/overlays/local/secrets.env`,
      edit it, run `deploy/k8s/deploy.sh`, and the assistant can add a schema check
      (`kubectl apply --dry-run=server` / kubeconform) and re-run E2E + REL-7 on the cluster.

**Next test work, in order:**

- [ ] `manage.py check --deploy` on the production settings (ISO 6.6; a few seconds).
- ~~OWASP ZAP baseline scan~~: skipped by decision (2026-11-11). ISO 6.6 rests on the security
  tests, the API rights matrix, SAST and SCA; the conformity report must say DAST was not done.
- [ ] Portability script: fresh clone → `docker compose up` → health check (ISO 6.8). The
      Kubernetes path is prepared (`deploy/k8s/`, item 13 of section 2.2) and waits for a cluster.
- [ ] Kubernetes follow-ups listed in `deploy/k8s/README.md` ("Not done yet"): multi-node
      storage (RWX or object storage), WhiteNoise, nginx-unprivileged, registry images,
      sealed/external secrets.
- [ ] **Test tools in the production image.** `apps/backend/requirements.txt` is a full
      `pip freeze`: locust, pip-audit, ruff, bandit… are installed in the Docker image. Split
      into `requirements.txt` (runtime) and `requirements-dev.txt` (ISO 6.6 attack surface,
      6.8 image size), then re-run SCA.
- [ ] E2E test of the dashboard page: indicators shown, filters change them (EF-04.5).
- [ ] Complexity measure (radon or Ruff `C901`, or SonarQube) (ISO 6.7).
- [ ] Optional: ESLint security rules on the dashboard (SAST).
- [ ] Conformity report (ISO 25010, proof per characteristic) and update `Chapitre6.tex`
      (the "no submission lost offline" requirement is replaced by REL-1 … REL-9).
- [ ] Rehearse the 15-minute demo.

---

## 2. What has been done so far

### 2.1 Groundwork (before the testing branch)

These changes come from the earlier work on the project and matter for testing:

- **Chat feature** (`feature/chat`, merged in PR #5):
  - The `Message` model and the `/api/submissions/<id>/messages/` endpoint.
  - 6 backend tests.
  - The dashboard chat panel and its spec.
- **Mobile app connected to Django** (`feature/flutter-integration`, merged in PR #6):
  - Bearer-token endpoints with 8 backend tests.
  - The Flutter app rewritten as a real API client, with 34 offline tests and one live
    end-to-end test (`live_api_test.dart`).
  - Details: [`docs/FLUTTER_INTEGRATION.md`](../docs/FLUTTER_INTEGRATION.md).
- **Repository clean-up:**
  - Generated files, the ML dataset (~254 MB) and LaTeX build files are no longer tracked.
  - The root README was updated.
  - A clean repository is part of the portability and maintainability story.

Real results observed on **2026-11-10** during that work (console output; reports to be saved):

| Suite | Result |
| --- | --- |
| Backend, Django test runner | 65 tests, OK |
| Flutter, `flutter test` | 34 tests, passed |
| Flutter web build | Succeeded |
| `live_api_test.dart` against a scratch Django server | Passed |
| Docker stack (`docker compose up --build`) | Built and served the app |

### 2.2 Testing branch

1. **Started from an up-to-date `main`.** Both pull requests are merged. The `testing` branch was
   created from `main` (8438285).
2. **Read the specification** and compared it with the code, requirement by requirement.
3. **Took stock of the existing tests** (section 3 below).
4. **Wrote the traceability matrix** ([`TRACEABILITY.md`](TRACEABILITY.md)):
   - **Functional requirements EF-01 … EF-12:** the 7 from section 4 of the specification, plus
     chat, export, ML, mobile and i18n. Each one is split into detailed sub-requirements with
     the file that implements it and the exact test names.
   - **Business rules RG-01 … RG-06:** each rule with its code location and its `test_rule_N_…`
     test.
   - **ISO-6.1 … ISO-6.8:** for each characteristic, the measurable requirement, the layer, the
     tool and the status.
   - **A status for every row:**
     - ✅ ran for real, with a date;
     - ⏳ the test exists and needs a saved report;
     - ❌ to build;
     - ⚠️ the application itself has a gap.
5. **Found the gaps** described in section 4.

6. **Full CRUD added (2026-11-11).** See section 4, item 1.
7. **Layer runner and saved reports (2026-11-11).** `testing/run.sh` runs the unit, SAST and SCA
   layers and saves their reports. Results of the first full run:

   | Layer | Result |
   | --- | --- |
   | unit-backend | 77 tests passed, coverage **92.05 %** (threshold 80 %) |
   | unit-dashboard | 12/12, line coverage 58.22 % |
   | unit-mobile | 34 passed, 1 skipped (the live test needs a server) |
   | unit-ml | 22/22 |
   | sast | Bandit 0 issues, Ruff 0 errors |
   | sca | **Failed first**: known CVEs in Pillow 12.3.0, DRF 3.18.1, filelock, certifi and brotli (backend) and a high one in zod (dashboard). The packages were upgraded (Pillow 13.0.0, DRF 3.18.2, …), the unit layers re-run green, and SCA then passed with 0 known vulnerabilities |

8. **CRUD screens and Playwright E2E (2026-11-11).** An admin *Reference data* page (crops,
   regions, diseases and their crops) and edit/delete on a farmer's pending request. Then 25
   Playwright tests (`testing/e2e/`) run on Chromium and Firefox: roles and rights, the full
   diagnosis workflow with the real model and a two-person chat, CRUD, rules 1/2/4/7/8, and an
   axe accessibility audit of 8 pages including Arabic. **50/50 pass.** The E2E layer found
   three real defects, all fixed and re-run:

   | Defect found by E2E | Fix |
   | --- | --- |
   | The chat **Send** button submitted the form natively: the page reloaded and the message was lost (only the Enter key worked) | `(ngSubmit)` needs `NgForm`, which the chat form did not have; it now handles `(submit)` itself |
   | Text contrast below WCAG AA (2.4–4.1:1) on section labels, hints, table headers, footer and workflow steps | Darker greys and greens (≥ 4.5:1) |
   | The orange "low confidence" warning never showed: a more specific grey rule overrode it | A more specific rule for the warning |

9. **Newman API contract tests (2026-11-11).** `testing/api/agrisense.postman_collection.json`
   (importable in Postman), generated by `testing/api/build-collection.mjs`: 11 folders, ~160
   requests, 240 assertions. It covers sign-in and token rotation, a **rights matrix** (14
   protected endpoints × signed out / farmer / agronomist / admin = 56 checks of 401/403/2xx),
   reference-data CRUD and RG-07, upload with RG-05 (fake image, > 5 MB, half a location), the
   real model's diagnosis (polled), RG-01 privacy, the RG-08 edit window, the review workflow
   RG-02/03/04, chat rules, the training-set CSV, search/filters/ordering/pagination, stats, map,
   model performance, audit log, user management, the web client's cookie + CSRF flow, and a check
   that the OpenAPI schema documents every path the clients use. JSON Schema checks on the
   submission, page and diagnosis structures. **All 240 assertions pass**; reports in
   `reports/api/` (HTML + JUnit). No application defect was found by this layer: the first run's
   failures were ordering mistakes in the collection itself (documented in `RUNS.md`).
   Note: `npm audit` reports advisories in Newman's own dependency tree; Newman is a test-only
   tool, never deployed, so this is not counted against the application (SCA covers the app).

10. **Locust load test (2026-11-11).** `testing/perf/`: a production-like Docker stack
    (PostgreSQL 17, gunicorn 3 workers, the prediction worker, nginx), seeded with **5,000
    submissions** (4,741 diagnoses, 3,243 corrections) so lists, search, filters and stats run
    on volume. 20 simulated users (15 farmers, 5 agronomists, each with its own account so the
    production 120 req/min per-user limit applies unchanged; only the per-IP sign-in limit is
    raised, since all users sign in from one machine) for 3 minutes. Result: **1,790 requests,
    0 failed, every read endpoint p95 < 500 ms** (worst: 130 ms), and **104/104 uploads
    diagnosed** by the worker before the stack was stopped. The Docker image built with the
    upgraded dependencies (Pillow 13, DRF 3.18.2) and ran, which closes that follow-up.

    | Endpoint | Requests | Median (ms) | p95 (ms) | Max (ms) |
    | --- | --- | --- | --- | --- |
    | GET /api/submissions/ (farmer history) | 620 | 36 | 76 | 168 |
    | GET /api/submissions/ (queue, filtered + ordered) | 115 | 43 | 78 | 93 |
    | GET /api/submissions/?search= | 68 | 53 | 100 | 209 |
    | GET /api/submissions/[id]/ | 431 | 12 | 20 | 36 |
    | GET /api/submissions/[id]/messages/ | 237 | 12 | 19 | 33 |
    | GET /api/stats/ | 70 | 36 | 53 | 107 |
    | GET /api/stats/ (filtered) | 34 | 36 | 68 | 87 |
    | GET /api/map/ | 37 | 44 | 120 | 167 |
    | GET /api/model-performance/ | 39 | 59 | 97 | 109 |
    | GET /api/crops/ | 15 | 20 | 130 | 132 |
    | POST /api/submissions/ (upload, measured) | 104 | 40 | 75 | 96 |
    | POST /api/auth/token/ (sign-in, measured) | 20 | 300 | **730** | 730 |

    Sign-in is above 500 ms on purpose: it is password hashing (Argon2), done once per session,
    and the target covers read endpoints only. All 20 users sign in during the first 4 s ramp.
    Two findings recorded in the follow-ups: the worker downloads ImageNet weights at start-up,
    and test tools ship in the production image.

11. **Worker no longer needs the internet (2026-11-11), REL-10.** The load test's worker log
    showed every fresh worker container downloading ImageNet weights from download.pytorch.org,
    then overwriting them with our checkpoint: offline, the worker could not start.
    `create_model(..., pretrained=False)` is now used when loading a checkpoint (`infer.py`,
    `train.load_checkpoint`); training still starts from ImageNet. New test
    `test_rel10_loading_a_checkpoint_needs_no_network` blocks weight downloads and sockets and
    checks the scores are unchanged; it was confirmed to **fail on the old code**. The production
    model gives bit-identical outputs before and after (max difference 0.0), and inference runs
    in the rebuilt Docker image with `--network none`. unit-ml 23/23, unit-backend green, SAST 0.

12. **Reliability scenarios REL-5, REL-6, REL-7 (2026-11-11).**
    - **REL-5, refused or failed upload leaves nothing** (`core.tests.RefusedUploadTests`, run in
      autocommit like production): fake image, > 5 MB, half a location and unknown crop leave no
      row, no file and no queued task. It **found two defects**, both fixed:

      | Defect found by REL-5 | Fix |
      | --- | --- |
      | A database error while saving an upload left the farmer's photo on disk with no row: private, unreachable, never deleted | `SubmissionSerializer.create` deletes the stored photo if the insert fails |
      | If queuing the diagnosis failed, the farmer got an error but the row was kept with no task: never diagnosed, and sent again as a duplicate | The row and its task are saved in one transaction (`SubmissionListCreateView.create`); the photo is removed on failure |

    - **REL-6, rollback on error** (`core.tests.RollbackOnErrorTests`): a database failure in the
      middle of a review, a diagnosis or a delete leaves no half-done change (no correction without
      the new status, no diagnosis on a still-pending case, no deleted photo for a kept row), and
      the action works when retried. These passed on the existing code; each was checked by
      removing the protection (`transaction.atomic`, delete-on-commit), which made it fail.
    - **REL-7, data survives a restart** (`testing/reliability/restart_check.py`,
      `npm run test:reliability`): on the throwaway Docker stack, a case is uploaded, diagnosed
      by the real worker, reviewed and discussed; the worker is stopped and a second case is
      left queued; then `docker compose down` + `up` recreates every container. After: both
      accounts sign in, the first case is unchanged (status, label, notes, message, photo bytes
      by SHA-256) and the queued case gets diagnosed. **9/9 checks.** The rebuilt worker's log
      shows no ImageNet download any more (REL-10 confirmed in Docker).
    - unit-backend now **96/96** (83 tests + 13 subtests), coverage 92.16 %.

13. **Kubernetes preparation (2026-11-11), for the DevOps project.** Nothing downloaded; no
    cluster yet. See [`deploy/k8s/README.md`](../deploy/k8s/README.md).
    - **App changes:** health endpoints `/api/health/live/` (no database, for liveness) and
      `/api/health/ready/` (database, for readiness), 4 new tests; the entrypoint gets
      `migrate` and `collectstatic` modes and `RUN_MIGRATIONS` / `RUN_COLLECTSTATIC` switches
      (default on, so Compose behaves as before); gunicorn gets a graceful timeout. The Compose
      healthchecks use `/api/health/ready/`.
    - **Manifests** (kustomize base + `local` overlay): PostgreSQL StatefulSet, migrate Job,
      backend (2 replicas, startup/liveness/readiness probes, rolling update with no downtime),
      worker, dashboard (2 replicas), PVCs for photos and the model, Ingress
      `agrisense.localhost`, a NetworkPolicy on the database, secrets from a git-ignored
      `secrets.env`, `deploy.sh` for kind/minikube/k3d.
    - **Checked without a cluster** (`npm run test:k8s`): `validate.py` 0 errors (it caught every
      fault injected on purpose: wrong probe path, missing `SECRET_KEY`, renamed Service,
      `:latest` tag); `container-check.sh` **13/13**: the image runs non-root with a read-only
      root filesystem as the manifests require, migrations only in the Job, readiness 503 and
      liveness 200 with the database down, clean SIGTERM exit, a real upload diagnosed.
    - unit-backend **100/100** (87 tests + 13 subtests), coverage 92.26 %.

   The SCA find-fix-verify cycle is a good story for the defence: both runs are in
   `reports/RUNS.md`. The ML training environment still has advisories; it is never deployed,
   so this is reported as information, not a failure.

---

## 3. Current state of each test layer

| Layer (section 7) | Exists today | Tool | Gap |
| --- | --- | --- | --- |
| Unit / integration: backend | 77 tests in `apps/backend/accounts/tests.py` and `core/tests.py`. They cover workflow, rules RG-01 to RG-06, stats, map, audit, chat, tokens and user management | Django test runner (pytest and pytest-django are installed) | ✅ Saved by `run.sh` (2026-11-11) |
| Unit: dashboard | 12 specs (routing and role guards, the auth interceptor, the API service) | Vitest | ✅ Saved by `run.sh` (2026-11-11) |
| Unit / widget: mobile | 34 tests on a fake backend | flutter test | ✅ Saved by `run.sh` (2026-11-11) |
| Unit: ML | 22 tests (data, model, training, inference) | pytest | ✅ Saved by `run.sh` (2026-11-11) |
| API (contract) | ~160 requests, 240 assertions (`testing/api/`) | **Postman + Newman** | ✅ 240/240 (2026-11-11) |
| Functional / E2E | 25 Playwright tests (`testing/e2e/`) | **Playwright** | ✅ 50/50 on Chromium + Firefox (2026-11-11); WebKit pending system libraries |
| Performance | Load test on the Docker stack (`testing/perf/`) | **Locust** | ✅ 20 users, 0 failures, read p95 ≤ 130 ms (2026-11-11, `reports/perf/`) |
| Reliability | REL-1 … REL-10 | Django tests, pytest, Docker script | ✅ All 10 scenarios (2026-11-11); REL-5 found and fixed two upload defects |
| SAST | Bandit and Ruff in CI | Bandit, Ruff | ✅ Saved by `run.sh` (2026-11-11) |
| SCA | pip-audit and npm audit in CI | pip-audit, npm audit | ✅ Saved by `run.sh` (2026-11-11) |
| DAST | Nothing | OWASP ZAP (Docker) | Skipped by decision (2026-11-11) |
| Quality / maintainability | 80 % coverage threshold in CI | coverage.py, SonarQube (optional) | Coverage report; complexity measure |
| Compatibility | Two clients on one API; the E2E suite on several browsers | Playwright projects | ✅ Chromium + Firefox; WebKit pending |
| Portability | Docker Compose works; Kubernetes manifests prepared (`deploy/k8s/`) | Docker + a script; `validate.py` + `container-check.sh` | ✅ k8s offline checks (2026-11-11); fresh-clone script and real cluster to do |

---

## 4. Problems found, to settle before writing tests

1. **Full CRUD (section 4, EF-02.4) — done on 2026-11-11.** The API now has
   `GET/PUT/PATCH/DELETE` on `/api/crops/<id>/`, `/api/regions/<id>/` and `/api/diseases/<id>/`
   (admins change, everyone reads), and `PATCH/DELETE` on `/api/submissions/<id>/` (the owner
   while it is `submitted`; admins can delete). Two new business rules come with it: RG-07
   (in-use reference data → 409) and RG-08 (edit window). 12 new tests; the suite is 77/77.
   The dashboard screens followed the same day (EF-02.6, covered by E2E).
2. **The reliability requirement is out of date.** "No submission lost offline" (in the
   project overview and `report_agrisense/Chapitre6.tex`) no longer applies since offline mode
   was removed. It is replaced by scenarios REL-1 … REL-9 in the matrix. The report must be
   updated to match.
3. **Rate limits and load testing.** The API allows 120 requests/min per user. A 20-user Locust
   test with one account would measure the throttle, not performance. The load test needs
   several accounts, or limits raised through an environment variable, and the report must say
   which. *Update 2026-11-11:* the limits can now be set with `THROTTLE_ANON`, `THROTTLE_USER`
   and `THROTTLE_LOGIN` (defaults unchanged). The E2E stack already uses them. The load test keeps the
   production per-user limits (one account per simulated user) and raises only `THROTTLE_LOGIN`.
4. **Mobile actor in the audit log (EF-06.3) — done on 2026-11-11.**
   `SubmissionCrudTests::test_edits_and_deletes_are_audited_with_the_mobile_actor` proves it.
5. **No Android SDK in WSL.** An APK cannot be built here until the Android licences are accepted
   by the user. Until then, the portability row for Android is documented as "procedure given,
   result not available".

---

## 5. Plan (next steps, in order)

| # | Step | Result |
| --- | --- | --- |
| 1 | ✅ Full CRUD on the API with its tests (2026-11-11) | EF-02.4 closed |
| 2 | ⏳ (runner and reports done) Set up `testing/` with one folder per layer (`api/`, `e2e/`, `perf/`, `security/`, `reliability/`, `portability/`) and a `testing/reports/` output folder | Clear structure for the defence |
| 3 | ⏳ (unit, sast, sca, api, e2e, perf done) One command per layer from the root (`npm run test:unit`, `test:api`, `test:e2e`, `test:perf`, `test:security`, …), each writing an HTML/XML report | "Run it live" in one line |
| 4 | ✅ Playwright E2E on Chromium + Firefox (WebKit: system libraries pending), plus axe | 6.1, 6.3, 6.4 |
| 5 | ✅ Postman collection + Newman, 240/240 assertions (2026-11-11) | 6.1, 6.3, RG-01 … RG-08 over HTTP |
| 6 | ✅ (2026-11-11) Locust: 20 users on the Docker stack, a seed script for volume | 6.2, EF-05.4 |
| 7 | ✅ (2026-11-11) Reliability scenarios REL-5 … REL-7 (+ REL-10) | 6.5 |
| 8 | ⏳ (Bandit, pip-audit, npm audit done; ZAP skipped) Security: `check --deploy` | 6.6 |
| 9 | ⏳ (coverage done: 92.05 %) Coverage report + complexity (Sonar or radon) | 6.7 |
| 10 | Portability smoke script (fresh clone → `docker compose up` → health check) | 6.8 |
| 11 | Fill in the matrix with real results and links to `testing/reports/`; write the ISO 25010 conformity report; update `Chapitre6.tex` | Deliverables |
| 12 | Rehearse the 15-minute demo: the app live, then E2E on 3 browsers + Locust (+ Newman) run live, then the matrix | Defence |

---

## 6. Planned demo outline (15 min)

1. **(3 min)** Live app:
   - A farmer uploads a leaf photo (dashboard or Flutter app) and the worker diagnoses it.
   - An agronomist reviews the case and replies in the chat.
   - An admin shows the audit log.
2. **(2 min)** Test architecture: the layers ↔ ISO 25010 table, and the matrix.
3. **(7 min)** Live runs:
   - unit tests with coverage;
   - Playwright on 3 browsers (with the HTML report);
   - Locust with 20 users (p95 against the 500 ms target);
   - Newman if time allows.
4. **(3 min)** Results and questions: the conformity report, and what could not run and why.
