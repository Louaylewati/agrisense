#!/bin/sh
set -e

case "$1" in
  web)
    python manage.py migrate --noinput
    python manage.py collectstatic --noinput -v0
    python manage.py bootstrap_admin
    exec gunicorn config.wsgi:application --bind 0.0.0.0:8000 --workers "${GUNICORN_WORKERS:-3}" --access-logfile -
    ;;
  worker)
    exec python manage.py db_worker --no-reload
    ;;
  *)
    exec "$@"
    ;;
esac
