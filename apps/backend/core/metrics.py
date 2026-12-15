"""Prometheus metrics for AgriSense (application + prediction business metrics).

These metrics are exposed alongside django-prometheus metrics on /metrics.
Label values are intentionally low-cardinality (no user IDs, emails, tokens, or raw paths with IDs).
"""
from __future__ import annotations

import time

from prometheus_client import Counter, Histogram

HTTP_REQUESTS_TOTAL = Counter(
    "agrisense_http_requests_total",
    "HTTP requests handled by the AgriSense API",
    ["method", "view", "status"],
)
HTTP_REQUEST_DURATION_SECONDS = Histogram(
    "agrisense_http_request_duration_seconds",
    "HTTP request latency for the AgriSense API",
    ["method", "view"],
    buckets=(0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10),
)
HTTP_EXCEPTIONS_TOTAL = Counter(
    "agrisense_http_exceptions_total",
    "Unhandled exceptions during HTTP requests",
    ["method", "view"],
)


def _view_label(request) -> str:
    match = getattr(request, "resolver_match", None)
    if match is None:
        return "unresolved"
    # Use Django route name when available; fall back to view class/function name.
    if match.view_name:
        return str(match.view_name)
    view = match.func
    return getattr(view, "__name__", "unknown")


class AgriSenseMetricsMiddleware:
    """Records request count/latency with low-cardinality labels."""

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.path == "/metrics":
            return self.get_response(request)
        start = time.perf_counter()
        method = request.method
        try:
            response = self.get_response(request)
        except Exception:
            duration = time.perf_counter() - start
            view = _view_label(request)
            HTTP_REQUEST_DURATION_SECONDS.labels(method=method, view=view).observe(duration)
            HTTP_EXCEPTIONS_TOTAL.labels(method=method, view=view).inc()
            HTTP_REQUESTS_TOTAL.labels(method=method, view=view, status="500").inc()
            raise
        duration = time.perf_counter() - start
        view = _view_label(request)
        HTTP_REQUEST_DURATION_SECONDS.labels(method=method, view=view).observe(duration)
        HTTP_REQUESTS_TOTAL.labels(method=method, view=view, status=str(response.status_code)).inc()
        return response
