# Grafana Dashboards

## Access

- URL (NodePort, kind config): `http://127.0.0.1:30300` (redirects to `/login`)
- Default login (local demo values): `admin` / `admin` (set in `deploy/monitoring/prometheus/values.yaml`)
- Verify the link with `./deploy/scripts/check-monitoring-links.ps1`
- If NodePort is blocked, use `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80`, then open `http://127.0.0.1:3000`.

## Provisioning

Dashboards are provisioned via ConfigMap `deploy/monitoring/grafana/dashboards-configmap.yaml` labeled `grafana_dashboard: "1"`.
The kube-prometheus-stack Grafana sidecar watches for these ConfigMaps.

Apply/update:
```bash
kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml
```

## Dashboards (real Prometheus metrics)

### 1. AgriSense - Kubernetes Infrastructure (`agrisense-kubernetes`)
- CPU usage by pod (`container_cpu_usage_seconds_total`)
- Memory working set by pod (`container_memory_working_set_bytes`)
- Pod restarts (`kube_pod_container_status_restarts_total`)
- Pod ready status (`kube_pod_status_ready`)
- Deployment replicas available (`kube_deployment_status_replicas_available`)
- Node CPU/memory utilization (`node_*` metrics)

### 2. AgriSense - Application (`agrisense-application`)
- API request rate (`agrisense_http_requests_total`)
- 5xx error rate (`agrisense_http_requests_total{status=~"5.."}`)
- p95 latency (`agrisense_http_request_duration_seconds_bucket`)
- Status code breakdown
- Backend target up (`up`)
- Django DB errors / requests by method (django-prometheus)
- Unhandled exceptions (`agrisense_http_exceptions_total`)

### 3. AgriSense - ML Predictions (`agrisense-ml`)
- Prediction throughput by status (`agrisense_predictions_total`)
- Success/failure totals
- Prediction duration p95 and average (`agrisense_prediction_duration_seconds_*`)
- Pending submissions (`agrisense_pending_submissions`)
- Queue depth (`agrisense_prediction_queue_depth`)
- Worker up (`up`)
- Retry/exhausted outcomes (`agrisense_prediction_attempts_total`)

## Notes

- Dashboards use Prometheus datasource variable `${DS_PROMETHEUS}` (default Prometheus).
- Metrics appear only after AgriSense is deployed and Prometheus has scraped targets.
