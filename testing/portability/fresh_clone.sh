#!/usr/bin/env bash
# ISO 25010 6.8 portability: a fresh clone + the documented steps give a working application.
#
#   testing/portability/fresh_clone.sh OUT_DIR        # (testing/run.sh portability)
#   FRESH_REF=main testing/portability/fresh_clone.sh OUT_DIR
#
# 1. `git clone` the repository at FRESH_REF (default HEAD: committed work only) into a temp folder;
# 2. follow the root README: `cp .env.example .env`, set the secrets (random values here);
# 3. `docker compose up --build` (own project name and port, so the normal stack is untouched);
# 4. check from outside, through nginx: the dashboard page, /api/health/ready/, the admin and the
#    demo farmer sign in, and a photo uploaded by the farmer is diagnosed by the worker;
# 5. `docker compose down -v` and delete the clone. Writes OUT_DIR/result.json and stack.log.
set -uo pipefail

OUT="$1"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REF="${FRESH_REF:-HEAD}"
PORT="${FRESH_PORT:-8095}"
PROJECT=agrisense-fresh
# Not under /tmp: the snap Docker has a private /tmp and would not see the clone.
WORK="$ROOT/testing/portability/.work"
mkdir -p "$WORK" && CLONE="$(mktemp -d "$WORK/clone.XXXXXX")/agrisense"
compose() { (cd "$CLONE" && docker compose -p "$PROJECT" "$@"); }
started=$(date +%s)

echo "--- git clone ($REF = $(git -C "$ROOT" rev-parse --short "$REF")) into a temporary folder"
git clone --quiet --no-local "$ROOT" "$CLONE" && git -C "$CLONE" checkout --quiet "$(git -C "$ROOT" rev-parse "$REF")"

echo "--- .env from .env.example, secrets replaced with random values"
random() { python3 -c 'import secrets; print(secrets.token_urlsafe(24))'; }
ADMIN_PASSWORD="Admin-$(random)"; FARMER_PASSWORD="Farmer-$(random)"
sed -e "s|^SECRET_KEY=.*|SECRET_KEY=$(random)$(random)|" \
    -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(random)|" \
    -e "s|^ADMIN_PASSWORD=.*|ADMIN_PASSWORD=$ADMIN_PASSWORD|" \
    -e "s|^FARMER_PASSWORD=.*|FARMER_PASSWORD=$FARMER_PASSWORD|" \
    -e "s|^AGRONOMIST_PASSWORD=.*|AGRONOMIST_PASSWORD=Agro-$(random)|" \
    -e "s|^# DASHBOARD_PORT=.*|DASHBOARD_PORT=$PORT|" \
    "$CLONE/.env.example" > "$CLONE/.env"

echo "--- docker compose up --build (port $PORT)"
compose up -d --build --wait 2>&1 | tail -6
up=${PIPESTATUS[0]}
ready=$(( $(date +%s) - started ))
echo "stack up after ${ready}s (exit $up)"

ADMIN_USERNAME=$(grep '^ADMIN_USERNAME=' "$CLONE/.env" | cut -d= -f2)
FARMER_USERNAME=$(grep '^FARMER_USERNAME=' "$CLONE/.env" | cut -d= -f2)
"$ROOT/apps/backend/venv/bin/python" - "$OUT/result.json" "$PORT" "$ADMIN_USERNAME" "$ADMIN_PASSWORD" \
    "$FARMER_USERNAME" "$FARMER_PASSWORD" "$ROOT/testing/stack/fixtures/leaf.png" "$ready" "$REF" <<'EOF'
import json, sys, time
import requests

out, port, admin, admin_pw, farmer, farmer_pw, leaf, ready, ref = sys.argv[1:]
base = f"http://localhost:{port}"
checks = []

def check(name, fn):
    try:
        ok, detail = fn()
    except Exception as error:  # a failed check, not a crash of the script
        ok, detail = False, repr(error)[:200]
    checks.append({"check": name, "ok": bool(ok), "detail": detail})
    print(f"  [{'PASS' if ok else 'FAIL'}] {name}" + (f": {detail}" if detail else ""))

def page():
    r = requests.get(base + "/", timeout=10)
    return r.ok and "<app-root" in r.text, f"HTTP {r.status_code}"

def health():
    r = requests.get(base + "/api/health/ready/", timeout=10)
    return r.status_code == 200 and r.json().get("database") == "ok", r.text[:80]

def sign_in(user, password):
    r = requests.post(base + "/api/auth/token/", json={"identifier": user, "password": password}, timeout=20)
    return r.status_code == 200 and "access" in r.json(), f"HTTP {r.status_code}"

def diagnosis():
    token = requests.post(base + "/api/auth/token/", json={"identifier": farmer, "password": farmer_pw}, timeout=20).json()["access"]
    h = {"Authorization": f"Bearer {token}"}
    crops = requests.get(base + "/api/crops/", headers=h, timeout=10).json()
    crop = (crops["results"] if isinstance(crops, dict) else crops)[0]["id"]
    with open(leaf, "rb") as photo:
        r = requests.post(base + "/api/submissions/", headers=h, data={"crop": crop},
                          files={"image": ("leaf.png", photo, "image/png")}, timeout=30)
    pk = r.json()["id"]
    started = time.monotonic()
    while time.monotonic() - started < 120:
        data = requests.get(f"{base}/api/submissions/{pk}/", headers=h, timeout=10).json()
        if data["status"] == "diagnosed":
            d = data["diagnosis"]
            return True, f"{d['predicted_class']} {d['confidence']:.2f} after {time.monotonic() - started:.0f}s"
        time.sleep(2)
    return False, f"still {data['status']}: {data.get('prediction_error', '')[:120]}"

check("dashboard page served by nginx", page)
check("API ready (database reachable) through nginx", health)
check("admin from .env signs in", lambda: sign_in(admin, admin_pw))
check("demo farmer from .env signs in", lambda: sign_in(farmer, farmer_pw))
check("an uploaded photo is diagnosed by the worker (model from the clone)", diagnosis)

passed = sum(c["ok"] for c in checks)
json.dump({"ref": ref, "seconds_to_ready": int(ready), "passed": passed, "total": len(checks),
           "checks": checks}, open(out, "w"), indent=2)
print(f"portability: {passed}/{len(checks)} checks, stack ready in {ready}s")
sys.exit(0 if passed == len(checks) else 1)
EOF
code=$?

compose logs > "$OUT/stack.log" 2>&1
compose down -v 2>&1 | tail -1
rm -rf "$(dirname "$CLONE")"
exit $code
