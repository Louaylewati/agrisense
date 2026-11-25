#!/usr/bin/env bash
# AgriSense test layers: one command per layer, each writing its reports to testing/reports/<layer>/.
#
#   testing/run.sh <layer> [<layer> ...]
#   testing/run.sh all            # every layer that runs offline (no server needed)
#   testing/run.sh list
#
# Every run appends one line to testing/reports/RUNS.md (date, layer, exit code, result), so each
# result in the traceability matrix can be traced back to a real run (golden rule, section 8).

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORTS="$ROOT/testing/reports"
BACKEND="$ROOT/apps/backend"
DASHBOARD="$ROOT/apps/dashboard"
MOBILE="$ROOT/apps/mobile"
ML="$ROOT/apps/ml"
FLUTTER="${FLUTTER:-$HOME/flutter/bin/flutter}"
PY="$BACKEND/venv/bin"

OFFLINE_LAYERS=(unit-backend unit-dashboard unit-mobile unit-ml sast sca quality)

usage() {
  cat <<EOF
Layers:
  unit-backend    Django unit + integration tests (pytest), JUnit XML + coverage HTML/XML (>= 80 %)
  unit-dashboard  Angular specs (Vitest), JUnit XML + coverage HTML
  unit-mobile     Flutter unit + widget tests, JSON results + lcov coverage
  unit-ml         ML pipeline tests (pytest, apps/ml/.venv), JUnit XML
  sast            Bandit (HTML + JSON) and Ruff on the backend
  sca             pip-audit (backend, ML) and npm audit (dashboard), JSON
  quality         Cyclomatic complexity of the Python code (Ruff C901, every function), limit 10;
                  JSON + text. Coverage is in the unit layers
  api             Postman collection run by Newman against a throwaway backend (starts it),
                  HTML report (htmlextra) + JUnit XML
  perf            Locust, 20 users for 3 min on a throwaway Docker stack (gunicorn, PostgreSQL,
                  nginx, worker) seeded with 5,000 submissions; target p95 < 500 ms on reads.
                  PERF_USERS / PERF_DURATION to change the load. HTML + CSV + summary JSON
  reliability     REL-7: data written through the API (reviewed case, chat, photo, and a case whose
                  diagnosis is still queued) survives docker compose down + up on a throwaway
                  stack (port 8090). REL-5/6 are Django tests in unit-backend. JSON result
  portability     Fresh `git clone` of HEAD (FRESH_REF=...) + .env from .env.example + docker compose
                  up --build on port 8095, then page, health, sign-ins and a real diagnosis. JSON
  k8s             Kubernetes readiness without a cluster: offline checks of deploy/k8s manifests
                  (validate.py), then the backend image run as the manifests run it (read-only,
                  non-root, migrate Job, probes) with Docker (container-check.sh). Text report
  e2e             Playwright on Chromium, Firefox and WebKit against the real stack (starts it),
                  HTML report + JUnit XML + traces. E2E_BROWSERS=chromium,firefox to choose
  all             ${OFFLINE_LAYERS[*]}
EOF
}

# run_layer <layer> <summary command...>: runs the layer function, records the outcome.
record() {
  local layer="$1" code="$2" summary="$3"
  local stamp; stamp="$(date '+%Y-%m-%d %H:%M:%S %z')"
  local commit; commit="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo '?')"
  local dirty=""; git -C "$ROOT" diff --quiet HEAD 2>/dev/null || dirty="+local changes"
  if [[ ! -f "$REPORTS/RUNS.md" ]]; then
    printf '# Test runs\n\nAppended by `testing/run.sh` after every run. Never edited by hand.\n\n' \
      > "$REPORTS/RUNS.md"
    printf '| Date | Commit | Layer | Exit code | Result | Reports |\n| --- | --- | --- | --- | --- | --- |\n' \
      >> "$REPORTS/RUNS.md"
  fi
  local verdict="PASS"; [[ "$code" -ne 0 ]] && verdict="FAIL"
  printf '| %s | %s %s | %s | %s | %s: %s | `reports/%s/` |\n' \
    "$stamp" "$commit" "$dirty" "$layer" "$code" "$verdict" "$summary" "$layer" >> "$REPORTS/RUNS.md"
  printf '\n==> %s: %s (exit %s) — %s\n    reports: testing/reports/%s/\n' \
    "$layer" "$verdict" "$code" "$summary" "$layer"
}

prepare() {
  OUT="$REPORTS/$1"
  rm -rf "$OUT" && mkdir -p "$OUT"
  LOG="$OUT/console.log"
  echo "Run of '$1' on $(date '+%Y-%m-%d %H:%M:%S %z') at commit $(git -C "$ROOT" rev-parse --short HEAD)" > "$LOG"
}

# Reads tests/failures/errors/skipped from a JUnit XML file.
junit_summary() {
  python3 - "$1" <<'EOF'
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
suites = [root] if root.tag == "testsuite" else root.findall("testsuite")
t = sum(int(s.get("tests", 0)) for s in suites)
f = sum(int(s.get("failures", 0)) for s in suites)
e = sum(int(s.get("errors", 0)) for s in suites)
k = sum(int(s.get("skipped", 0)) for s in suites)
print(f"{t - f - e - k}/{t} passed, {f} failed, {e} errors, {k} skipped")
EOF
}

layer_unit_backend() {
  prepare unit-backend
  (cd "$BACKEND" && "$PY/pytest" --ds=config.settings -p no:cacheprovider -o python_files=tests.py \
      --junitxml="$OUT/junit.xml" \
      --cov --cov-config=.coveragerc \
      --cov-report=term --cov-report=html:"$OUT/coverage-html" --cov-report=xml:"$OUT/coverage.xml" \
    ) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  rm -f "$OUT/coverage-html/.gitignore"  # coverage.py hides its HTML from git; we keep it as proof
  local cov; cov="$(grep -o 'Total coverage: [0-9.]*%' "$LOG" | tail -1)"
  record unit-backend "$code" "$(junit_summary "$OUT/junit.xml" 2>/dev/null || echo 'no report'); $cov"
}

layer_unit_dashboard() {
  prepare unit-dashboard
  (cd "$DASHBOARD" && npx ng test --watch=false \
      --reporters=junit --output-file="$OUT/junit.xml" --reporters=default \
      --coverage --coverage-reporters=html --coverage-reporters=text-summary \
      --coverage-reporters=cobertura \
    ) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  if [[ -d "$DASHBOARD/coverage/dashboard" ]]; then
    mv "$DASHBOARD/coverage/dashboard" "$OUT/coverage-html"
    rmdir "$DASHBOARD/coverage" 2>/dev/null || true
  fi
  local cov; cov="$(sed 's/\x1b\[[0-9;]*m//g' "$LOG" | grep -o 'Lines *: [0-9.]*%' | tail -1 | tr -s ' ')"
  record unit-dashboard "$code" "$(junit_summary "$OUT/junit.xml" 2>/dev/null || echo 'no report'); coverage $cov"
}

layer_unit_mobile() {
  prepare unit-mobile
  if [[ ! -x "$FLUTTER" ]]; then
    echo "Flutter not found at $FLUTTER (set FLUTTER=...)." | tee -a "$LOG"
    record unit-mobile 127 "not available: Flutter SDK missing"; return
  fi
  # live_api_test.dart needs a running server and is skipped without one (see testing/README.md).
  (cd "$MOBILE" && "$FLUTTER" test --coverage --coverage-path="$OUT/lcov.info" \
      --file-reporter=json:"$OUT/results.json" --reporter=expanded \
    ) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  local last; last="$(grep -E '^[0-9:]+ \+[0-9]+' "$LOG" | tail -1 | sed -E 's/^[0-9:]+ //')"
  record unit-mobile "$code" "${last:-see console.log}"
}

layer_unit_ml() {
  prepare unit-ml
  if [[ ! -x "$ML/.venv/bin/pytest" ]]; then
    echo "apps/ml/.venv is missing; see apps/ml/requirements.txt for the install steps." | tee -a "$LOG"
    record unit-ml 127 "not available: apps/ml/.venv missing"; return
  fi
  (cd "$ML" && .venv/bin/pytest -p no:cacheprovider tests --junitxml="$OUT/junit.xml") 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  record unit-ml "$code" "$(junit_summary "$OUT/junit.xml" 2>/dev/null || echo 'no report')"
}

layer_sast() {
  prepare sast
  local exclude='*/tests.py,*/migrations/*'
  (cd "$BACKEND" && "$PY/bandit" -r accounts core config -x "$exclude" -f html -o "$OUT/bandit.html"; \
                    "$PY/bandit" -r accounts core config -x "$exclude" -f json -o "$OUT/bandit.json" -q; \
                    "$PY/bandit" -r accounts core config -x "$exclude" -q) 2>&1 | tee -a "$LOG"
  local bandit=${PIPESTATUS[0]}
  (cd "$BACKEND" && "$PY/ruff" check . --output-format=full) 2>&1 | tee "$OUT/ruff.txt" | tee -a "$LOG"
  local ruff=${PIPESTATUS[0]}
  # Django's production security checklist, with production settings (DEBUG off, HTTPS on, a
  # random key). Only the security checks: --deploy also runs drf-spectacular's schema checks.
  echo "--- manage.py check --deploy --tag security (production settings)" | tee -a "$LOG"
  (cd "$BACKEND" && SECRET_KEY="$(python3 -c 'import secrets; print(secrets.token_urlsafe(50))')" \
     DEBUG=False USE_HTTPS=True ALLOWED_HOSTS=agrisense.example.com \
     "$PY/python" manage.py check --deploy --tag security --fail-level WARNING) 2>&1 | tee "$OUT/check-deploy.txt" | tee -a "$LOG"
  local deploy=${PIPESTATUS[0]}
  local issues; issues="$(python3 -c "import json;d=json.load(open('$OUT/bandit.json'));r=d['results'];print(len(r),'issues (',sum(i['issue_severity']=='HIGH' for i in r),'high)')" 2>/dev/null)"
  local code=$(( bandit != 0 || ruff != 0 || deploy != 0 ))
  record sast "$code" "Bandit: ${issues:-?} (exit $bandit); Ruff exit $ruff; check --deploy: $(tail -1 "$OUT/check-deploy.txt")"
}

layer_sca() {
  prepare sca
  (cd "$BACKEND" && "$PY/pip-audit" -r requirements.txt -r requirements-dev.txt --no-deps --disable-pip --progress-spinner off \
      -f json -o "$OUT/pip-audit-backend.json"; \
   "$PY/pip-audit" -r requirements.txt -r requirements-dev.txt --no-deps --disable-pip --progress-spinner off) 2>&1 | tee -a "$LOG"
  local backend=${PIPESTATUS[0]}
  local ml=0
  if [[ -f "$ML/requirements-lock.txt" ]]; then
    (cd "$ML" && "$PY/pip-audit" -r requirements-lock.txt --no-deps --disable-pip --progress-spinner off \
        -f json -o "$OUT/pip-audit-ml.json") 2>&1 | tee -a "$LOG"
    ml=${PIPESTATUS[0]}
  fi
  (cd "$ROOT" && npm audit --omit=dev --workspace dashboard --json > "$OUT/npm-audit-dashboard.json"; \
   npm audit --omit=dev --audit-level=high --workspace dashboard) 2>&1 | tee -a "$LOG"
  local npm=${PIPESTATUS[0]}
  local code=$(( backend != 0 || npm != 0 ))
  record sca "$code" "pip-audit backend exit $backend, ML exit $ml (informative); npm audit (high+) exit $npm"
}

layer_api() {
  prepare api
  local port=8200 fixtures="$ROOT/testing/stack/fixtures"
  # Rule 5 needs a real image over 5 MB: random pixels do not compress.
  mkdir -p "$fixtures/generated"
  "$PY/python" -c "import os; from PIL import Image; Image.frombytes('RGB', (1450, 1450), os.urandom(1450 * 1450 * 3)).save('$fixtures/generated/too-big.png')"
  node "$ROOT/testing/api/build-collection.mjs" | tee -a "$LOG"

  BACKEND_PORT=$port bash "$ROOT/testing/stack/start-backend.sh" > "$OUT/backend.log" 2>&1 &
  local server=$!
  local ready=0
  for _ in $(seq 1 90); do
    if curl -sf -o /dev/null "http://127.0.0.1:$port/admin/login/"; then ready=1; break; fi
    sleep 1
  done
  if [[ $ready -ne 1 ]]; then
    echo "The test backend did not start; see reports/api/backend.log" | tee -a "$LOG"
    kill "$server" 2>/dev/null; record api 1 "backend did not start"; return
  fi

  (cd "$ROOT" && npx newman run testing/api/agrisense.postman_collection.json \
      --env-var "baseUrl=http://127.0.0.1:$port" --working-dir "$fixtures" \
      --reporters cli,junit,htmlextra \
      --reporter-junit-export "$OUT/junit.xml" \
      --reporter-htmlextra-export "$OUT/report.html" \
      --reporter-htmlextra-title "AgriSense API contract tests" \
      --color off) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  # Stop the server and its worker (the launcher's trap stops the worker).
  pkill -TERM -P "$server" 2>/dev/null; kill "$server" 2>/dev/null; wait "$server" 2>/dev/null
  local tally; tally="$(grep -E '^│ +(requests|assertions) ' "$LOG" | tail -2 \
    | awk -F'│' '{gsub(/ /, "", $2); gsub(/ /, "", $3); gsub(/ /, "", $4); printf "%s%s %s (%s failed)", sep, $3, $2, $4; sep=", "}')"
  record api "$code" "${tally:-see console.log}"
}

layer_perf() {
  prepare perf
  local compose=(docker compose -f "$ROOT/testing/perf/docker-compose.perf.yml")
  local users="${PERF_USERS:-20}" duration="${PERF_DURATION:-3m}"
  echo "Load: $users users for $duration through nginx (http://localhost:8090)" | tee -a "$LOG"

  "${compose[@]}" up -d --build --wait 2>&1 | tail -5 | tee -a "$LOG"
  if ! curl -sf -o /dev/null http://localhost:8090/api/auth/csrf/; then
    echo "The perf stack did not start." | tee -a "$LOG"
    "${compose[@]}" logs --tail 50 >> "$LOG" 2>&1
    "${compose[@]}" down -v >> "$LOG" 2>&1
    record perf 1 "stack did not start"; return
  fi
  "${compose[@]}" exec -T backend python manage.py shell < "$ROOT/testing/perf/seed_perf.py" 2>&1 | tee -a "$LOG"

  (cd "$ROOT" && PERF_SUMMARY="$OUT/summary.json" "$PY/locust" -f testing/perf/locustfile.py \
      --host http://localhost:8090 --headless -u "$users" -r 5 -t "$duration" \
      --html "$OUT/report.html" --csv "$OUT/stats" --only-summary) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}

  # Did the worker keep up? Give it 60 s to finish the queue, then count the load-test uploads.
  local backlog=""
  for _ in $(seq 12); do
    backlog="$("${compose[@]}" exec -T backend python manage.py shell -c "
from core.models import Submission as S
q = S.objects.filter(description='Load-test upload')
print(f'{q.exclude(status=S.Status.SUBMITTED).count()}/{q.count()} load-test uploads diagnosed by the worker')
" 2>/dev/null | tail -1)"
    [[ "$backlog" =~ ^([0-9]+)/([0-9]+) && "${BASH_REMATCH[1]}" == "${BASH_REMATCH[2]}" ]] && break
    sleep 5
  done
  echo "${backlog:-could not count diagnosed uploads}" | tee -a "$LOG" "$OUT/worker-backlog.txt"

  docker stats --no-stream --format 'table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}' \
    $("${compose[@]}" ps -q) > "$OUT/containers.txt" 2>&1
  "${compose[@]}" logs worker > "$OUT/worker.log" 2>&1
  "${compose[@]}" down -v 2>&1 | tail -2 >> "$LOG"

  local summary; summary="$(python3 -c "
import json; s = json.load(open('$OUT/summary.json'))
slowest = max((e for e in s['endpoints'] if e['target'] != 'measured'), key=lambda e: e['p95_ms'])
upload = next((e for e in s['endpoints'] if 'upload' in e['name']), None)
print(f\"{s['requests']} requests, {s['failures']} failed, {s['requests_per_second']} req/s, p95 all {s['p95_all_ms']} ms; slowest read p95 {slowest['p95_ms']} ms ({slowest['name']})\" + (f\"; upload p95 {upload['p95_ms']} ms\" if upload else ''))
" 2>/dev/null)"
  record perf "$code" "$users users, $duration: ${summary:-see console.log}; ${backlog:-worker not checked}"
}

layer_reliability() {
  prepare reliability
  local compose=(docker compose -f "$ROOT/testing/perf/docker-compose.perf.yml")
  local check=("$PY/python" "$ROOT/testing/reliability/restart_check.py")
  local state="$OUT/rel7-state.json" code=1

  step() { echo "--- $*" | tee -a "$LOG"; }
  step "start the stack"
  "${compose[@]}" up -d --build --wait 2>&1 | tail -3 | tee -a "$LOG"
  "${compose[@]}" exec -T backend python manage.py shell -c "
from accounts.models import User
for name, password, role in (('rel_farmer', 'Rel-Farmer-Pass-2026', 'farmer'),
                             ('rel_agronomist', 'Rel-Agronomist-Pass-2026', 'agronomist')):
    User.objects.filter(username=name).exists() or User.objects.create_user(name, password=password, role=role)
" 2>&1 | tee -a "$LOG"

  if step "case A: upload, diagnosis, review, message" && "${check[@]}" before "$state" case-a 2>&1 | tee -a "$LOG" && [[ ${PIPESTATUS[0]} -eq 0 ]] \
     && step "stop the worker, then case B: upload left queued" && "${compose[@]}" stop worker 2>&1 | tail -1 >> "$LOG" \
     && "${check[@]}" before "$state" case-b 2>&1 | tee -a "$LOG" && [[ ${PIPESTATUS[0]} -eq 0 ]]; then
    step "docker compose down (volumes kept) and up again: every container is recreated"
    "${compose[@]}" down 2>&1 | tail -2 >> "$LOG"
    "${compose[@]}" up -d --wait 2>&1 | tail -3 | tee -a "$LOG"
    step "after the restart"
    "${check[@]}" after "$state" 2>&1 | tee -a "$LOG"
    code=${PIPESTATUS[0]}
  else
    echo "The 'before' phase failed; see above." | tee -a "$LOG"
  fi

  "${compose[@]}" logs > "$OUT/stack.log" 2>&1
  "${compose[@]}" down -v 2>&1 | tail -2 >> "$LOG"
  local summary; summary="$(python3 -c "
import json; r = json.load(open('$OUT/rel7-result.json'))
failed = [c['check'] for c in r['checks'] if not c['ok']]
print(f\"REL-7 {r['passed']}/{r['total']} checks after down + up\" + (f'; failed: {failed}' if failed else ''))
" 2>/dev/null)"
  record reliability "$code" "${summary:-before phase failed, see console.log}"
}

layer_quality() {
  prepare quality
  "$PY/python" "$ROOT/testing/quality/complexity.py" "$OUT" 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  record quality "$code" "$(grep -E '^(backend|ml):' "$OUT/complexity.txt" | sed 's/, grades.*//' | paste -sd ';' -); $(tail -1 "$OUT/complexity.txt")"
}

layer_portability() {
  prepare portability
  "$ROOT/testing/portability/fresh_clone.sh" "$OUT" 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  record portability "$code" "$(grep '^portability:' "$LOG" | tail -1 || echo 'see console.log')"
}

layer_k8s() {
  prepare k8s
  local img=agrisense-perf-backend
  "$PY/python" "$ROOT/deploy/k8s/validate.py" 2>&1 | tee "$OUT/manifests.txt" | tee -a "$LOG"
  local manifests=${PIPESTATUS[0]}
  echo "--- build $img (code layer only when dependencies are unchanged)" | tee -a "$LOG"
  docker compose -f "$ROOT/testing/perf/docker-compose.perf.yml" build backend 2>&1 | tail -1 | tee -a "$LOG"
  IMG="$img" "$ROOT/deploy/k8s/container-check.sh" 2>&1 | tee "$OUT/container-check.txt" | tee -a "$LOG"
  local containers=${PIPESTATUS[0]}
  local code=$(( manifests || containers ))
  record k8s "$code" "manifests: $(tail -1 "$OUT/manifests.txt"); container check: $(tail -1 "$OUT/container-check.txt")"
}

layer_e2e() {
  prepare e2e
  local browsers="${E2E_BROWSERS:-chromium,firefox,webkit}"
  echo "Browsers: $browsers" | tee -a "$LOG"
  (cd "$ROOT/testing/e2e" && E2E_BROWSERS="$browsers" npx playwright test) 2>&1 | tee -a "$LOG"
  local code=${PIPESTATUS[0]}
  record e2e "$code" "$(junit_summary "$OUT/junit.xml" 2>/dev/null || echo 'no report') on $browsers"
}

main() {
  [[ $# -eq 0 || "$1" == "list" || "$1" == "-h" || "$1" == "--help" ]] && { usage; exit 0; }
  mkdir -p "$REPORTS"
  local layers=("$@") failed=0
  [[ "$1" == "all" ]] && layers=("${OFFLINE_LAYERS[@]}")
  for layer in "${layers[@]}"; do
    local fn="layer_${layer//-/_}"
    if ! declare -F "$fn" > /dev/null; then echo "Unknown layer: $layer"; usage; exit 2; fi
    "$fn" || true
    tail -1 "$REPORTS/RUNS.md" | grep -q '| FAIL:' && failed=1
  done
  exit "$failed"
}

main "$@"
