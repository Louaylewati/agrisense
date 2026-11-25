#!/usr/bin/env bash
# Starts a throwaway AgriSense backend for the E2E and API tests: a fresh SQLite database and media
# folder, the test accounts and seed data, the background worker (real model) and the API.
#
#   BACKEND_PORT  port of the API (default 8100; Playwright uses 8100, Newman 8200)
#   STATE_DIR     where the database, media and logs go (default testing/stack/.state-<port>)
#
# Playwright and testing/run.sh launch it and stop it at the end. It never touches the
# development database (apps/backend/db.sqlite3).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND="$(cd "$HERE/../../apps/backend" && pwd)"
PORT="${BACKEND_PORT:-8100}"
STATE="${STATE_DIR:-$HERE/.state-$PORT}"
PY="$BACKEND/venv/bin/python"

rm -rf "$STATE" && mkdir -p "$STATE/media"

export SQLITE_PATH="$STATE/e2e.sqlite3"
export MEDIA_ROOT="$STATE/media"
export DEBUG=True
export FRONTEND_ORIGIN="${FRONTEND_ORIGIN:-http://localhost:4300}"
# Every test signs in through the form, across several browsers, all from 127.0.0.1: lift the rate
# limits for this throwaway server only (the limits themselves are covered by the backend tests).
export THROTTLE_LOGIN="1000/min" THROTTLE_ANON="1000/min" THROTTLE_USER="1000/min" THROTTLE_REGISTER="1000/min"
export ADMIN_USERNAME=e2e_admin ADMIN_EMAIL=e2e_admin@example.com ADMIN_PASSWORD="E2e-Admin-Pass-2026"
export AGRONOMIST_USERNAME=e2e_agronomist AGRONOMIST_EMAIL=e2e_agronomist@example.com AGRONOMIST_PASSWORD="E2e-Agronomist-Pass-2026"
export FARMER_USERNAME=e2e_farmer FARMER_EMAIL=e2e_farmer@example.com FARMER_PASSWORD="E2e-Farmer-Pass-2026"

cd "$BACKEND"
"$PY" manage.py migrate --noinput > "$STATE/migrate.log"
"$PY" manage.py bootstrap_admin
"$PY" manage.py shell < "$HERE/seed.py"

"$PY" manage.py db_worker > "$STATE/worker.log" 2>&1 &
WORKER=$!
trap 'kill $WORKER 2>/dev/null || true' EXIT INT TERM

"$PY" manage.py runserver "127.0.0.1:$PORT" --noreload
