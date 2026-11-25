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
    exec python manage.py db_worker --no-reload
    ;;
  *)
    exec "$@"
    ;;
esac
