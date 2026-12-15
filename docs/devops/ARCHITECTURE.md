# AgriSense DevOps Architecture

## Components

- **dashboard (Angular + nginx)**: serves SPA and proxies `/api/`, `/admin/`, `/static/` to backend.
- **backend (Django + gunicorn)**: REST API, auth, submissions, reviews, stats, health endpoints, Prometheus metrics.
- **worker (Django db_worker)**: async prediction processing via Django Tasks DB queue; loads `best_model.pt`.
- **postgres (PostgreSQL 17)**: persistent application database.
- **Prometheus + Grafana + Alertmanager** (monitoring namespace): metrics collection, dashboards, alert rules.

## Runtime Flow

1. User opens dashboard (Ingress/NodePort/port-forward) -> nginx serves Angular.
2. Dashboard calls `/api/*` -> nginx proxies to backend service.
3. Farmer uploads image -> backend stores submission (`submitted`) and enqueues DB task.
4. Worker polls DB tasks, runs `predict()` on mounted model, stores `Diagnosis`, updates status to `diagnosed`.
5. Agronomist reviews in dashboard -> backend stores correction and status transitions.

## Kubernetes Mapping

| Component | K8s kind | Notes |
|---|---|---|
| Namespace | Namespace `agrisense` | App isolation |
| Config | ConfigMap + Secret | Non-secret env + credentials |
| DB | StatefulSet + PVC + Service `db` | Stable DNS `db` |
| Migrations | Job `migrate` | One-shot per deploy; web/worker wait for schema |
| API | Deployment + Service `backend` | 2 replicas, probes `/api/health/live/`, `/api/health/ready/` |
| Worker | Deployment | 1 replica, metrics on `:9100`, model mounted read-only |
| Dashboard | Deployment + Service `dashboard` | nginx-unprivileged on 8080, `/healthz` |
| Ingress | Ingress `agrisense.localhost` | Local ingress entrypoint |
| Monitoring | kube-prometheus-stack + ServiceMonitors + PrometheusRule + Grafana dashboards | separate `monitoring` namespace |

## Observability

- **Metrics**: django-prometheus + custom AgriSense metrics (`/metrics` on backend, `:9100/metrics` on worker).
- **Dashboards**: Kubernetes infra, application API, ML prediction metrics.
- **Alerts**: service down, postgres down, restarts, CPU/memory, 5xx rate, prediction latency/failures.

## Security Notes

- No secrets committed; local secrets via `deploy/k8s/overlays/local/secrets.env` (gitignored pattern/example provided).
- Backend/worker/migrate run non-root with read-only root filesystem.
- Dashboard runs as non-root nginx-unprivileged (8080).
- Submission images are private (served by authenticated Django endpoint, no public `/media/`).


## Architecture Diagram

```mermaid
flowchart LR
  U[Farmer / Agronomist Browser] -->|HTTP :8080/Ingress| ING[Ingress / Port-forward]
  ING --> DASH[Dashboard Service\nnginx-unprivileged :80->8080]
  DASH -->|/api /admin /static| API[Backend Service\nDjango+Gunicorn :8000]
  DASH -->|SPA assets| U
  API --> DB[(PostgreSQL Service db:5432)]
  API -->|enqueue task| TASKS[(django-tasks DB table)]
  WORKER[Worker Deployment\ndb_worker + metrics :9100] -->|poll tasks| TASKS
  WORKER --> DB
  WORKER -->|read model| MODEL[(PVC model-artifacts\nbest_model.pt)]
  API -->|read media| MEDIA[(PVC media)]
  WORKER -->|read media| MEDIA
  API -->|/metrics| PROM[Prometheus]
  WORKER -->|/metrics| PROM
  PROM --> GRAF[Grafana Dashboards]
  PROM --> AM[Alertmanager]
```

## Deployment Workflow

```mermaid
flowchart TD
  A[Developer push / PR] --> B[GitHub Actions CI]
  B --> C[Backend lint/tests/security]
  B --> D[Dashboard build/tests/audit]
  C --> E[Docker image build validation]
  D --> E
  E --> F[K8s manifest validation]
  F -->|main push| G[Build & push images to GHCR]
  G -->|manual workflow_dispatch deploy=true| H[kubectl apply -k overlay]
  H --> I[Migrate Job]
  I --> J[Backend rollout]
  I --> K[Worker rollout]
  J --> L[Dashboard rollout]
  L --> M[Smoke checks / monitoring]
```

## Monitoring Architecture

```mermaid
flowchart LR
  subgraph agrisense[Namespace: agrisense]
    B[Backend /metrics :8000]
    W[Worker /metrics :9100]
    P[(Postgres)]
    D[Dashboard /healthz]
    KSM[kube-state-metrics]
    NE[node-exporter]
  end
  subgraph monitoring[Namespace: monitoring]
    PR[Prometheus]
    GR[Grafana]
    AM[Alertmanager]
    SM[ServiceMonitors/PodMonitors]
    RULES[PrometheusRule alerts]
  end
  SM --> PR
  B --> PR
  W --> PR
  KSM --> PR
  NE --> PR
  RULES --> PR
  PR --> GR
  PR --> AM
```
