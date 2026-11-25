"""Health endpoints for container orchestrators (Kubernetes probes, Docker healthchecks).

Plain Django views, not DRF: no authentication, no rate limit, no database session.

* /api/health/live/  — liveness: the process answers. Never touches the database, so a database
  outage does not make Kubernetes restart every web pod in a loop.
* /api/health/ready/ — readiness: the database answers too. A failing pod is taken out of the
  Service until it recovers, without being restarted.
"""

from django.db import DatabaseError, connection
from django.http import JsonResponse
from django.views.decorators.http import require_GET


@require_GET
def live(request):
    return JsonResponse({"status": "ok"})


@require_GET
def ready(request):
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
    except DatabaseError:
        return JsonResponse({"status": "unavailable", "database": "unreachable"}, status=503)
    return JsonResponse({"status": "ok", "database": "ok"})
