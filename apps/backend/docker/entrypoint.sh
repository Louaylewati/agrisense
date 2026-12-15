#!/bin/sh
set -e

# Database migrations and the first admin account. Docker Compose runs them when the web container
# starts (RUN_MIGRATIONS=1, the default). Kubernetes sets RUN_MIGRATIONS=0 and runs `migrate` once
# as a Job before rolling out the web pods, so several replicas never migrate at the same time.
prepare_database() {
  python manage.py migrate --noinput
  python manage.py bootstrap_admin
}

case "$1" in
  web)
    if [ "${RUN_MIGRATIONS:-1}" = "1" ]; then
      prepare_database
    fi
    if [ "${RUN_COLLECTSTATIC:-1}" = "1" ]; then
      python manage.py collectstatic --noinput -v0
    fi
    exec gunicorn config.wsgi:application --bind 0.0.0.0:8000 \
      --workers "${GUNICORN_WORKERS:-3}" --graceful-timeout 25 --access-logfile -
    ;;
  migrate)
    prepare_database
    ;;
  collectstatic)
    # Kubernetes: an init container copies the admin's static files for the nginx pod.
    python manage.py collectstatic --noinput -v0
    ;;
  worker)
    # Expose Prometheus metrics from the same process as the worker.
    export WORKER_METRICS_PORT="${WORKER_METRICS_PORT:-9100}"
    exec python - <<'PY'
import os
os.environ.setdefault("DJANGO_SETTINGS_MODULE", "config.settings")
import django
django.setup()
# Import metrics modules so custom metrics are registered in the default registry.
import core.metrics  # noqa: F401
import core.tasks    # noqa: F401
from prometheus_client import start_http_server
start_http_server(int(os.environ.get("WORKER_METRICS_PORT", "9100")))
from django.core.management import call_command
call_command("db_worker", "--no-reload")
PY
    ;;
  *)
    exec "$@"
    ;;
esac
