# Prometheus Monitoring

## Stack

Installed via Helm chart `prometheus-community/kube-prometheus-stack` (Prometheus, Grafana, Alertmanager, node-exporter, kube-state-metrics).

Values file: `deploy/monitoring/prometheus/values.yaml`

## Install

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f deploy/monitoring/prometheus/values.yaml
kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
```

## Scrape Targets

- **AgriSense backend** (`ServiceMonitor`): `/metrics` on service port `http` (8000)
  - includes django-prometheus metrics and custom AgriSense HTTP metrics
- **AgriSense worker** (`ServiceMonitor`): `/metrics` on service port `metrics` (9100)
  - custom prediction metrics
- Kubernetes metrics via kube-state-metrics/node-exporter/cadvisor (chart defaults)

## Custom Application Metrics

Defined in `apps/backend/core/metrics.py` and `apps/backend/core/tasks.py`:

- `agrisense_http_requests_total{method,view,status}` (Counter)
- `agrisense_http_request_duration_seconds_bucket/sum/count{method,view}` (Histogram)
- `agrisense_http_exceptions_total{method,view}` (Counter)
- `agrisense_predictions_total{status}` (Counter: success/error)
- `agrisense_prediction_duration_seconds_bucket/sum/count` (Histogram)
- `agrisense_prediction_attempts_total{outcome}` (Counter)
- `agrisense_pending_submissions` (Gauge)
- `agrisense_prediction_queue_depth` (Gauge)

Also available: django-prometheus default metrics (`django_http_*`, DB/cache/process metrics) and standard Python process metrics.

## Alert Rules

`deploy/monitoring/prometheus/alerts.yaml` (PrometheusRule):

- `AgriSenseBackendDown` (critical)
- `AgriSenseWorkerDown` (critical)
- `AgriSensePostgresDown` (critical)
- `AgriSensePodRestartingFrequently` (warning)
- `AgriSensePodHighCPU` (warning)
- `AgriSensePodHighMemory` (warning)
- `AgriSenseHighApiErrorRate` (warning, 5xx ratio > 5%)
- `AgriSenseHighPredictionLatency` (warning, p95 > 30s)
- `AgriSensePredictionFailures` (warning)

The availability rules use `sum(up{...} or vector(0)) < 1` so they still fire when the last target disappears (for example, a worker scaled to zero). A bare `sum(up{...}) < 1` becomes an empty vector in that case and never fires.

The controlled fire/resolve demo is `./deploy/scripts/demo-alert.ps1`. It scales the worker to zero, waits for `AgriSenseWorkerDown`, then restores the worker in a `finally` block. If the NodePort API stalls, start a port-forward and pass `-PrometheusUrl http://127.0.0.1:9090`.

## Viewing Alerts

- Prometheus UI: Alerts tab (`http://127.0.0.1:30090/alerts`); the root URL redirects to `/query`.
- Alertmanager UI: `http://127.0.0.1:30093`
- Verify all links with `./deploy/scripts/check-monitoring-links.ps1`. If NodePort is blocked, use `kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090` and open `http://127.0.0.1:9090`.

## External Notifications (how to configure)

Alertmanager is installed but uses a `null` receiver by default (no external delivery). To enable Slack/email/webhook, edit `alertmanager.config` in `deploy/monitoring/prometheus/values.yaml` and re-run Helm upgrade.

Example (webhook receiver):
```yaml
alertmanager:
  config:
    receivers:
      - name: agrisense-webhook
        webhook_configs:
          - url: https://example.com/alertmanager-webhook
    route:
      receiver: agrisense-webhook
```

Do not claim external delivery unless a real receiver URL/credentials are configured and tested.
