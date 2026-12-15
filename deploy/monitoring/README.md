# Monitoring (Prometheus + Grafana)

This folder installs monitoring for AgriSense on a local Kubernetes cluster using `kube-prometheus-stack`.

## What gets installed

- Prometheus (scrapes Kubernetes + AgriSense metrics)
- Grafana (dashboards provisioned from ConfigMap)
- Alertmanager (routing configured; external receivers documented)
- kube-state-metrics + node-exporter (cluster/pod/node metrics)

## Prerequisites

- Docker running
- `kubectl`, `helm`, and a local cluster (`kind` or `minikube`)
- AgriSense deployed to namespace `agrisense`

## Install

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f deploy/monitoring/prometheus/values.yaml
```

Apply AgriSense scrape targets and alerts:

```bash
kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml
```

## Access

- Check links: `./deploy/scripts/check-monitoring-links.ps1`
- Prometheus: http://127.0.0.1:30090 (NodePort query UI) or `kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090` -> http://127.0.0.1:9090
- Grafana: http://127.0.0.1:30300 (admin/admin) or `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80` -> http://127.0.0.1:3000
- Alertmanager: http://127.0.0.1:30093

On Windows, use `127.0.0.1` if `localhost` resolves to IPv6 and the kind NodePort is published only on IPv4.

## Metrics exposed by AgriSense

- Backend API: `http://backend.agrisense.svc.cluster.local:8000/metrics` (django-prometheus + custom `agrisense_http_*`)
- Worker: `http://<worker-pod>:9100/metrics` (custom prediction metrics)

Custom metrics:
- `agrisense_http_requests_total{method,view,status}`
- `agrisense_http_request_duration_seconds_*{method,view}`
- `agrisense_predictions_total{status}`
- `agrisense_prediction_duration_seconds_*`
- `agrisense_prediction_attempts_total{outcome}`
- `agrisense_pending_submissions`
- `agrisense_prediction_queue_depth`
