# Test runs

Appended by `testing/run.sh` after every run. Never edited by hand.

| Date | Commit | Layer | Exit code | Result | Reports |
| --- | --- | --- | --- | --- | --- |
| 2026-11-11 08:29:54 +0100 | 5f0130a +local changes | unit-backend | 0 | PASS: 86/86 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.05% | `reports/unit-backend/` |
| 2026-11-11 08:30:13 +0100 | 5f0130a +local changes | unit-dashboard | 0 | PASS: 12/12 passed, 0 failed, 0 errors, 0 skipped; coverage Lines : 58.22% | `reports/unit-dashboard/` |
| 2026-11-11 08:30:29 +0100 | 5f0130a +local changes | unit-mobile | 0 | PASS: +34 ~1: All tests passed! | `reports/unit-mobile/` |
| 2026-11-11 08:30:45 +0100 | 5f0130a +local changes | unit-ml | 0 | PASS: 22/22 passed, 0 failed, 0 errors, 0 skipped | `reports/unit-ml/` |
| 2026-11-11 08:30:46 +0100 | 5f0130a +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0 | `reports/sast/` |
| 2026-11-11 08:31:07 +0100 | 5f0130a +local changes | sca | 1 | FAIL: pip-audit backend exit 1, ML exit 1 (informative); npm audit (high+) exit 1 | `reports/sca/` |
| 2026-11-11 08:32:29 +0100 | 5f0130a +local changes | unit-backend | 0 | PASS: 86/86 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.05% | `reports/unit-backend/` |
| 2026-11-11 08:32:47 +0100 | 5f0130a +local changes | unit-dashboard | 0 | PASS: 12/12 passed, 0 failed, 0 errors, 0 skipped; coverage Lines : 58.22% | `reports/unit-dashboard/` |
| 2026-11-11 08:32:49 +0100 | 5f0130a +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0 | `reports/sast/` |
| 2026-11-11 08:32:54 +0100 | 5f0130a +local changes | sca | 0 | PASS: pip-audit backend exit 0, ML exit 1 (informative); npm audit (high+) exit 0 | `reports/sca/` |
| 2026-11-11 09:01:52 +0100 | 343623f +local changes | e2e | 1 | FAIL: 47/48 passed, 1 failed, 0 errors, 0 skipped on chromium,firefox | `reports/e2e/` |
| 2026-11-11 09:09:54 +0100 | 343623f +local changes | e2e | 0 | PASS: 50/50 passed, 0 failed, 0 errors, 0 skipped on chromium,firefox | `reports/e2e/` |
| 2026-11-11 09:10:05 +0100 | 343623f +local changes | unit-dashboard | 0 | PASS: 15/15 passed, 0 failed, 0 errors, 0 skipped; coverage Lines : 58.29% | `reports/unit-dashboard/` |
| 2026-11-11 09:10:41 +0100 | 343623f +local changes | unit-backend | 0 | PASS: 86/86 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.05% | `reports/unit-backend/` |
| 2026-11-11 09:17:55 +0100 | ba25cd5 +local changes | api | 1 | FAIL: requests 155 0 ;assertions 232 36  | `reports/api/` |
| 2026-11-11 09:18:54 +0100 | ba25cd5 +local changes | api | 0 | PASS: requests 160 0 ;assertions 240 0  | `reports/api/` |
| 2026-11-11 09:19:31 +0100 | ba25cd5 +local changes | api | 0 | PASS: 159 requests (0 failed), 240 assertions (0 failed) | `reports/api/` |
| 2026-11-11 09:22:29 +0100 | ba25cd5 +local changes | e2e | 0 | PASS: 50/50 passed, 0 failed, 0 errors, 0 skipped on chromium,firefox | `reports/e2e/` |
| 2026-11-11 09:56:02 +0100 | f5773ad +local changes | perf | 0 | PASS: 20 users, 3m: 1799 requests, 0 failed, 10.0 req/s, p95 all 52 ms; slowest read p95 140 ms (GET /api/crops/); upload p95 68 ms | `reports/perf/` |
| 2026-11-11 10:00:32 +0100 | f5773ad +local changes | perf | 0 | PASS: 20 users, 3m: 1790 requests, 0 failed, 10.0 req/s, p95 all 74 ms; slowest read p95 130 ms (GET /api/crops/); upload p95 75 ms; 104/104 load-test uploads diagnosed by the worker | `reports/perf/` |
| 2026-11-11 10:06:47 +0100 | 4ec4441 +local changes | unit-ml | 0 | PASS: 23/23 passed, 0 failed, 0 errors, 0 skipped | `reports/unit-ml/` |
| 2026-11-11 10:07:13 +0100 | 4ec4441 +local changes | unit-backend | 0 | PASS: 86/86 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.05% | `reports/unit-backend/` |
| 2026-11-11 10:07:15 +0100 | 4ec4441 +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0 | `reports/sast/` |
| 2026-11-11 10:12:35 +0100 | 14c11d8 +local changes | unit-backend | 0 | PASS: 96/96 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.16% | `reports/unit-backend/` |
| 2026-11-11 10:12:36 +0100 | 14c11d8 +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0 | `reports/sast/` |
| 2026-11-11 10:13:29 +0100 | 14c11d8 +local changes | reliability | 0 | PASS: REL-7 9/9 checks after down + up | `reports/reliability/` |
| 2026-11-11 10:24:47 +0100 | efc665c +local changes | k8s | 0 | PASS: manifests: 0 error(s); container check: 13 passed, 0 failed | `reports/k8s/` |
| 2026-11-11 10:25:47 +0100 | efc665c +local changes | unit-backend | 0 | PASS: 100/100 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.26% | `reports/unit-backend/` |
| 2026-11-11 10:25:48 +0100 | efc665c +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0 | `reports/sast/` |
| 2026-11-11 10:28:01 +0100 | efc665c +local changes | reliability | 0 | PASS: REL-7 9/9 checks after down + up | `reports/reliability/` |
| 2026-11-11 11:02:53 +0100 | 2b25426 +local changes | quality | 0 | PASS: backend: 94 functions, average 2.0, max 10;ml: 54 functions, average 2.13, max 10; 0 function(s) above 10 | `reports/quality/` |
| 2026-11-11 11:03:41 +0100 | 2b25426 +local changes | sast | 0 | PASS: Bandit: 0 issues ( 0 high) (exit 0); Ruff exit 0; check --deploy: System check identified no issues (0 silenced). | `reports/sast/` |
| 2026-11-11 11:13:39 +0100 | 2b25426 +local changes | sca | 0 | PASS: pip-audit backend exit 0, ML exit 1 (informative); npm audit (high+) exit 0 | `reports/sca/` |
| 2026-11-11 11:14:07 +0100 | 2b25426 +local changes | unit-backend | 0 | PASS: 100/100 passed, 0 failed, 0 errors, 0 skipped; Total coverage: 92.26% | `reports/unit-backend/` |
| 2026-11-11 11:21:22 +0100 | 2b25426 +local changes | e2e | 1 | FAIL: 26/28 passed, 1 failed, 1 errors, 0 skipped on chromium | `reports/e2e/` |
| 2026-11-11 11:24:21 +0100 | 2b25426 +local changes | e2e | 0 | PASS: 28/28 passed, 0 failed, 0 errors, 0 skipped on chromium | `reports/e2e/` |
| 2026-11-11 11:25:46 +0100 | 2b25426 +local changes | e2e | 0 | PASS: 28/28 passed, 0 failed, 0 errors, 0 skipped on chromium | `reports/e2e/` |
| 2026-11-11 11:30:03 +0100 | 2b25426 +local changes | e2e | 1 | FAIL: 56/84 passed, 0 failed, 28 errors, 0 skipped on chromium,firefox,webkit | `reports/e2e/` |
| 2026-11-11 11:34:08 +0100 | 2b25426 +local changes | e2e | 0 | PASS: 56/56 passed, 0 failed, 0 errors, 0 skipped on chromium,firefox | `reports/e2e/` |
| 2026-11-11 11:35:26 +0100 | 2b25426 +local changes | portability | 1 | FAIL: portability: 0/5 checks, stack ready in 13s | `reports/portability/` |
| 2026-11-11 11:41:09 +0100 | 2b25426 +local changes | api | 0 | PASS: 162 requests (0 failed), 240 assertions (0 failed) | `reports/api/` |
