# AgriSense: testing report (ISO/IEC 25010)

This is the test report of the **"Testing" course project**, following the specification
*Cahier des Charges Projet ISO25010* (repository root). The application under test is
AgriSense: a Django REST API with a prediction worker (PyTorch), an Angular dashboard and a
Flutter mobile app.

**Golden rule.** Every result in this report comes from a real run. Each run is logged with its
date, commit and outcome in [`reports/RUNS.md`](reports/RUNS.md), and its reports are kept in
[`reports/`](reports/). Every requirement is traced to its tests in the traceability matrix,
[`TRACEABILITY.md`](TRACEABILITY.md).

| File | Contents |
| --- | --- |
| `README.md` (this file) | The test report: strategy, results, defects found, how to run the tests |
| [`TRACEABILITY.md`](TRACEABILITY.md) | Requirement ↔ implementation ↔ test(s) ↔ tool ↔ result |
| [`run.sh`](run.sh) | Runs one test layer (or several) and writes its reports |
| [`reports/`](reports/) | The reports of the last run of each layer, and `RUNS.md`, the log of every run |

---

## 1. Results at a glance (2026-11-11)

| Layer | Tool | Result | Report |
| --- | --- | --- | --- |
| Unit + integration, backend | Django test runner, coverage.py | **100/100** passed (87 tests + 13 subtests), **coverage 92.26 %** (gate 80 %) | `reports/unit-backend/` |
| Unit, dashboard | Vitest | **15/15** passed | `reports/unit-dashboard/` |
| Unit + widget, mobile | flutter test | **34** passed | `reports/unit-mobile/` |
| Unit, ML | pytest | **23/23** passed | `reports/unit-ml/` |
| API contract | Postman + Newman | **240/240** assertions over 162 requests | `reports/api/` |
| E2E + accessibility | Playwright + axe-core | **56/56** (28 tests on Chromium and on Firefox) | `reports/e2e/` |
| Performance | Locust | 20 users, 1,790 requests, **0 failed**, every read endpoint **p95 ≤ 130 ms** (target 500 ms) | `reports/perf/` |
| Reliability | Django tests, pytest, Docker | **REL-1 to REL-10** pass; restart scenario **9/9** | `reports/reliability/` |
| SAST | Bandit, Ruff, Django `check --deploy` | **0** issues, **0** errors, **no** deployment warnings | `reports/sast/` |
| SCA | pip-audit, npm audit | **0** known vulnerabilities (after upgrading the packages the first run flagged) | `reports/sca/` |
| Quality | Ruff McCabe (C901) | 148 functions, average complexity **2.0**, max **10**, none above the limit | `reports/quality/` |
| Compatibility | Playwright projects | Same suite on **Chromium and Firefox** | `reports/e2e/` |
| Portability | Docker Compose, Kubernetes checks | Compose stack built and run by the test layers; Kubernetes manifests **0 errors**, image checks **13/13** | `reports/k8s/` |

The tests found **8 defects**, all fixed and re-tested (section 4).

---

## 2. Test strategy

Every characteristic of ISO/IEC 25010 has one measurable requirement and the test layers that
check it. Each layer runs with one command and writes its own report.

| ISO 25010 characteristic | Requirement | Layers and tools |
| --- | --- | --- |
| 6.1 Functional suitability | Every feature, business rule and right per role works as specified | Unit, integration, API contract (Newman), E2E (Playwright) |
| 6.2 Performance efficiency | p95 < 500 ms on read endpoints with 20 simultaneous users | Load test (Locust) on a production-like Docker stack |
| 6.3 Compatibility | The dashboard works in several browsers; web and mobile clients share one API | E2E on Chromium and Firefox; API contract with both sign-in methods |
| 6.4 Usability | No serious accessibility violation (WCAG 2.1 A/AA); complete user journeys | axe-core in Playwright (English and Arabic), E2E journeys |
| 6.5 Reliability | No data lost on failure, invalid input or restart; failed operations roll back | Reliability scenarios REL-1 to REL-10 |
| 6.6 Security | Strong authentication, access control per role, no known flaw | Security tests, API rights matrix, Bandit, Ruff, `check --deploy`, pip-audit, npm audit |
| 6.7 Maintainability | Coverage ≥ 80 %, lint clean, controlled complexity | coverage.py, Ruff, cyclomatic complexity |
| 6.8 Portability | The application runs from containers on any Docker host | Docker Compose stack, Kubernetes manifest and container checks |

The API, E2E, performance, reliability and Kubernetes layers start their **own throwaway
environment** (database, media, worker, real model), so they never touch development data.

---

## 3. Results by characteristic

### 6.1 Functional suitability

- **Backend: 100/100**, coverage 92.26 %. Workflow, the 8 business rules RG-01 to RG-08, CRUD,
  statistics, map, model performance, audit log, chat, tokens, user management, health probes.
- **API contract: 240/240 assertions** (`testing/api/agrisense.postman_collection.json`, 11
  folders):
  - a **rights matrix**: 14 protected endpoints × signed out / farmer / agronomist / admin, so 56
    checks of 401/403/2xx;
  - sign-in and token rotation;
  - reference-data CRUD;
  - uploads, and the real model's diagnosis;
  - privacy, the edit window and the review workflow;
  - chat, CSV export, search, filters, ordering and pagination;
  - JSON Schema checks of the main responses, and a check that the OpenAPI schema documents every
    path the clients use.
- **E2E: 56/56** with the real model:
  - roles and rights through the UI;
  - the full diagnosis workflow with a two-person chat;
  - CRUD screens;
  - the dashboard page, whose indicators match the API and whose filters change them.
- Dashboard 15/15, mobile 34, ML 23/23.

### 6.2 Performance efficiency

- **The stack:** PostgreSQL 17, gunicorn (3 workers), the prediction worker and nginx, seeded
  with **5,000 submissions** (4,741 diagnoses, 3,243 corrections).
- **The load:** 20 users (15 farmers, 5 agronomists, one account each, so the production rate
  limits apply) for 3 minutes.
- **Result:** 1,790 requests, **0 failed**, and **104/104 uploads diagnosed** by the worker during
  the test.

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
| POST /api/submissions/ (upload) | 104 | 40 | 75 | 96 |
| POST /api/auth/token/ (sign-in) | 20 | 300 | 730 | 730 |

Every read endpoint is well under the 500 ms target. Sign-in is slower **by design**: Argon2
password hashing makes guessing passwords expensive, and it happens once per session.

### 6.3 Compatibility

- **Browsers:** the E2E suite runs unchanged on Chromium and Firefox, 28 tests each, all passing.
- **Clients:** the dashboard (cookies + CSRF) and the mobile app (Bearer tokens) use the same API.
  Both sign-in methods are covered by the API contract tests.

### 6.4 Usability

An axe-core audit of 8 pages runs in the E2E suite: sign-in, request, history, dashboard, review,
reference data, a reviewed case, and the Arabic (right-to-left) interface. **0 serious or critical
WCAG 2.1 A/AA violations**, after the contrast fixes in section 4.

### 6.5 Reliability

| # | Scenario | Result |
| --- | --- | --- |
| REL-1 | Model unavailable: the submission is kept with a clear error, nothing is lost | ✅ |
| REL-2 | The worker retries later while the model is down, then succeeds | ✅ |
| REL-3 | Running the worker twice does not diagnose twice | ✅ |
| REL-4 | Invalid model output is recorded, not raised | ✅ |
| REL-5 | A refused or failed upload leaves no row, no file and no queued task | ✅ (found 2 defects, fixed) |
| REL-6 | A database error during a review, a diagnosis or a delete rolls back the whole change | ✅ |
| REL-7 | Data survives `docker compose down` + `up`: accounts, a reviewed case with chat, photo bytes (SHA-256) and a diagnosis still queued at the restart | ✅ 9/9 checks |
| REL-8 | Web and mobile clients recover from an expired token without losing the request | ✅ |
| REL-9 | The mobile app shows a clear message when the server is unreachable | ✅ |
| REL-10 | The prediction worker starts and diagnoses without internet access | ✅ (found 1 defect, fixed) |

Each REL-6 test was checked by removing the protection it tests (the transaction, the
delete-on-commit) and confirming that the test then fails.

### 6.6 Security

| Check | Result |
| --- | --- |
| Security tests: role rights, privacy of other farmers' cases and photos, sign-in throttling and lockout, token rotation and blacklist, CSRF | ✅ in the backend and API suites |
| API rights matrix (56 checks) | ✅ 240/240 assertions |
| Bandit (Python code) | ✅ 0 issues |
| Ruff | ✅ 0 errors |
| Django `check --deploy --tag security`, production settings | ✅ No issues. The check was verified to fail with HTTPS off or a weak `SECRET_KEY` |
| pip-audit (backend runtime + dev requirements), npm audit (dashboard) | ✅ 0 known vulnerabilities after upgrades (section 4) |
| Production dependencies | ✅ `requirements.txt` holds the 40 runtime packages only; the 60 test, lint and audit tools are in `requirements-dev.txt`. With those 60 removed from the image, the app still passes the 13 container checks |

**DAST:** the dynamic scan with OWASP ZAP was **not run, by choice**. The security evidence is the
checks above.

### 6.7 Maintainability

- **Coverage:** 92.26 % on the backend; the CI gate is 80 %.
- **Lint:** Ruff, 0 errors.
- **Complexity:** cyclomatic complexity of every Python function (Ruff McCabe, C901).

| Part | Functions | Average | Max | Grade A (1–5) | Grade B (6–10) | Above 10 |
| --- | --- | --- | --- | --- | --- | --- |
| Backend | 94 | 2.0 | 10 | 93 | 1 | 0 |
| ML | 54 | 2.13 | 10 | 51 | 3 | 0 |

### 6.8 Portability

- **Docker Compose:** the stack builds from the repository and runs. The perf and reliability
  layers create it, use it and remove it on every run.
- **Kubernetes** (`deploy/k8s/`), checked without a cluster:
  - the manifests have **0 errors**: references, probes, settings, resources, non-root;
  - the backend image runs as the manifests require, **13/13 checks**: non-root, read-only
    filesystem, migrations as a separate Job, liveness and readiness probes, clean shutdown, a real
    upload diagnosed.

---

## 4. Defects found by the tests, all fixed

| # | Found by | Defect | Fix |
| --- | --- | --- | --- |
| 1 | E2E | The chat **Send** button reloaded the page and lost the message (only Enter worked) | The chat form handles `(submit)` itself |
| 2 | axe (E2E) | Text contrast below WCAG AA (2.4–4.1:1) on labels, hints, table headers, footer | Darker colours (≥ 4.5:1) |
| 3 | E2E | The orange "low confidence" warning never showed: a grey rule overrode it | A more specific rule |
| 4 | SCA | Known CVEs in Pillow 12.3.0, DRF 3.18.1, filelock, certifi, brotli and zod (high) | Upgraded (Pillow 13.0.0, DRF 3.18.2, …); re-run clean |
| 5 | Load test (worker log) | Every fresh worker downloaded ImageNet weights at start: without internet it could not start | Inference builds the network without pretrained weights; the checkpoint provides them (REL-10). Outputs are identical |
| 6 | REL-5 | A database error while saving an upload left the farmer's private photo on disk with no record | The photo is deleted if the save fails |
| 7 | REL-5 | If queuing the diagnosis failed, the submission was kept with no task, so it was never diagnosed | The submission and its task are saved in one transaction |
| 8 | Image review | Test, lint and audit tools were installed in the production image | `requirements.txt` (runtime) / `requirements-dev.txt` (tools) |

Every fix was re-tested. Where a new test was written for a defect, it was confirmed to fail on
the old code.

---

## 5. How to run the tests (live demonstration)

All commands run from the repository root. Each one writes its reports to
`testing/reports/<layer>/` and adds a line to `testing/reports/RUNS.md`.

### Quick layers (no server needed)

```bash
npm run test:unit         # backend (with coverage), dashboard, mobile and ML unit tests
npm run test:security     # SAST (Bandit, Ruff, check --deploy) + SCA (pip-audit, npm audit)
npm run test:quality      # cyclomatic complexity of the Python code
testing/run.sh all        # all of the above in one go
testing/run.sh unit-backend sast   # or any list of layers (testing/run.sh list shows them all)
```

### Layers that start their own throwaway environment

```bash
npm run test:api                                       # Newman API contract tests
E2E_BROWSERS=chromium,firefox npm run test:e2e         # Playwright E2E + accessibility audit
npm run test:perf                                      # Locust, 20 users for 3 min (~5 min)
PERF_DURATION=1m npm run test:perf                     # shorter load test for a live demo
npm run test:reliability                               # REL-7: data survives a full restart
npm run test:k8s                                       # Kubernetes manifests + container checks
```

### Showing the reports

| Layer | Open |
| --- | --- |
| E2E (with traces and screenshots) | `cd testing/e2e && npx playwright show-report ../reports/e2e/html` |
| API contract | `testing/reports/api/report.html` |
| Load test | `testing/reports/perf/report.html` |
| Backend coverage | `testing/reports/unit-backend/coverage-html/index.html` |
| Bandit | `testing/reports/sast/bandit.html` |
| Every run with its date, commit and result | `testing/reports/RUNS.md` |
| Requirement ↔ test ↔ result | `testing/TRACEABILITY.md` |

### Suggested live run (defence, ~7 minutes)

1. `npm run test:unit`: the unit layers with the 92 % coverage.
2. `E2E_BROWSERS=chromium,firefox npm run test:e2e`, then open the Playwright report.
3. `PERF_DURATION=1m npm run test:perf`: p95 against the 500 ms target.
4. `npm run test:api` if time allows.

### Prerequisites

- The backend venv: `cd apps/backend && python3 -m venv venv && ./venv/bin/pip install -r requirements-dev.txt`.
- `npm install` at the root, and `cd testing/e2e && npm install && npx playwright install chromium firefox`.
- Flutter at `~/flutter/bin/flutter` (or `FLUTTER=...`).
- Docker, for the perf, reliability and k8s layers.
- The ML venv:

```bash
cd apps/ml && python3 -m venv .venv
.venv/bin/pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu
.venv/bin/pip install -r requirements.txt pytest
```
