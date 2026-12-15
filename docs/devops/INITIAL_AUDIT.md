# Initial DevOps Audit - AgriSense

Date: 2026-12-14  
Scope: repository inspection (code + Docker + GitHub Actions + Kubernetes manifests/docs) before any DevOps changes.  
Method: read actual project files; no cluster was available/applied during this audit. `python deploy/k8s/validate.py` was executed (offline manifest validation).

## 1. Repository / Architecture Summary (Actual)

- Monorepo (Turborepo/npm workspaces): `apps/backend` (Django REST + background worker), `apps/dashboard` (Angular), `apps/mobile` (Flutter), `apps/ml` (PyTorch inference/training).
- ML inference contract: backend imports `predict(image_bytes)` via `apps/ml/predict_api.py` -> `src.infer.predict`. Checkpoint: `apps/ml/artifacts/best_model.pt` (present, ~15.6 MB).
- Prediction flow (actual): submission created -> DB task enqueued (`core.tasks.predict_submission`) -> worker (`manage.py db_worker`, django-tasks-db) runs model -> `Diagnosis` row created and submission advances `submitted -> diagnosed`. Agronomist review/close via API.
- Runtime components for web deployment: PostgreSQL, Django API (gunicorn), prediction worker, Angular dashboard served by nginx (nginx also proxies `/api`, `/admin`, `/static` to backend). Media served privately by Django endpoint (`/api/submissions/<id>/image/`), not public `/media/`.
- Health endpoints exist: `GET /api/health/live/` (no DB) and `GET /api/health/ready/` (DB check) in `apps/backend/config/health.py`.
- Existing infra: root `docker-compose.yml`, backend/dashboard Dockerfiles, GitHub Actions CI `.github/workflows/ci.yml`, Kubernetes manifests under `deploy/k8s/` (base + `overlays/local`) and `deploy/k8s/README.md`.

## 2. Existing Kubernetes Documentation / Manifest Audit

Validated sources: `deploy/k8s/README.md`, `deploy/k8s/base/*.yaml`, `deploy/k8s/overlays/local/*`, `deploy/k8s/deploy.sh`, `deploy/k8s/validate.py`.

### 2.1 Correct

| Item | Evidence | Notes |
|---|---|---|
| K8s resource coverage (core) | `deploy/k8s/base/*` | Namespace, ConfigMap, Secret generator (overlay), PVCs, Postgres StatefulSet+Service, migrate Job, backend Deployment+Service, worker Deployment, dashboard Deployment+Service, Ingress, NetworkPolicy present. |
| Service naming / discovery | `postgres.yaml` service name `db`; settings use `POSTGRES_HOST=db`; nginx proxies `http://backend:8000` | Matches Django settings and dashboard nginx config. |
| Migration safety | `migrate-job.yaml` + backend/worker initContainer `python manage.py migrate --check` wait loop; `RUN_MIGRATIONS=0` | Avoids concurrent migrations across replicas. Uses readiness check, not arbitrary sleep for migration correctness. |
| Health probes | `backend.yaml` uses `/api/health/live/` and `/api/health/ready/`; endpoints implemented | Correct liveness/readiness separation (DB failure does not trigger liveness restart loop). |
| Backend runtime config | `configmap.yaml` sets `POSTGRES_*`, `ALLOWED_HOSTS`, `FRONTEND_ORIGIN`, `GUNICORN_WORKERS`, `DEBUG=False` | Consistent with `settings.py`. |
| Gunicorn entrypoint | `backend/docker/entrypoint.sh` | Runs gunicorn with bind `0.0.0.0:8000`, configurable workers, graceful timeout. |
| Static file handling | dashboard initContainer runs `collectstatic`; nginx serves `/static/` from shared emptyDir | Matches Compose intent; avoids RWX volume requirement. |
| Media privacy | no `/media/` in nginx; Django serves private image endpoint | Preserved. |
| Worker model access | worker mounts `model-artifacts` PVC read-only at `/app/ml/artifacts`; mounts media read-only | Matches inference path (`apps/ml/artifacts/best_model.pt`). |
| Security contexts (most workloads) | backend/worker/migrate run non-root uid 1000, read-only root FS, drop ALL, no privilege escalation | Good baseline. |
| Resource requests/limits present | all containers include requests; memory limits set | Passes offline validator. |
| Offline manifest validation | `python deploy/k8s/validate.py` => `0 error(s)` | Checks selectors/ports/refs/probes/settings/non-root/image tags/basic consistency. |

### 2.2 Needs Improvement

| Item | Evidence | Why it matters / recommendation |
|---|---|---|
| Dashboard runs as root (acknowledged) | `dashboard.yaml` comment; nginx listens 80 | Move to `nginx-unprivileged` (8080) or equivalent non-root nginx config; add pod/container non-root security context. |
| Postgres runs as official image default root startup (acknowledged) | validator note; `postgres.yaml` | Acceptable for local/demo, but document; for hardened env use hardened image or explicit security context compatible with image. |
| Model distribution is manual | `deploy.sh` copies `best_model.pt` with `kubectl cp` into temp pod | Works for local demo but fragile/imperative. Better: bake model into a versioned image, or use init container/object storage/registry artifact with checksum. |
| RWO storage assumptions | `storage.yaml` (media/model PVCs RWO), README note | Fine for single-node local cluster; multi-node needs RWX or object storage for media and shared model strategy. |
| No CPU limits (memory only) | deployments/statefulset | Acceptable for dev; consider CPU limits/throttling policy based on target cluster. |
| No autoscaling / disruption budgets | no HPA/PDB | Not required for demo, but useful for production hardening. |
| NetworkPolicy is minimal | only DB ingress allowlist | Good start; depends on CNI enforcement. Add default-deny/namespace policies if cluster supports. |
| Ingress TLS/host hardcoded for local | `ingress.yaml` host `agrisense.localhost`, no TLS | Fine for local; parameterize for real environments. |
| Config includes only local frontend origin | `FRONTEND_ORIGIN=http://agrisense.localhost` | Port-forward/local variants need override; document/env-specific overlays. |
| Worker observability is process-only | no HTTP probe/metrics | Crash restart works, but no readiness/queue/model metrics. Add Prometheus metrics/exporter or app-level metrics. |
| `deploy.sh` image load assumptions | assumes local Docker images/context names | Good for kind/minikube/k3d; needs CI registry path for real deploy. |
| `collectstatic` duplicated per dashboard pod | dashboard initContainer | Acceptable; WhiteNoise or baked static would simplify (README already notes). |

### 2.3 Incorrect / Stale

| Item | Evidence | Impact | Fix |
|---|---|---|---|
| K8s README states Compose healthcheck used `/api/auth/csrf/` | `deploy/k8s/README.md` mapping table | Documentation is stale/inaccurate (actual Compose uses `/api/health/ready/`) | Update README to match actual compose/k8s probes. |
| K8s README says "nothing here has been applied yet" / no cluster checks | `deploy/k8s/README.md` top section | Becomes stale after implementation/testing; also not a reproducibility guarantee | Replace with tested status and exact validation/test evidence. |

### 2.4 Missing (Required by this DevOps project)

| Missing item | Required for | Planned implementation |
|---|---|---|
| Prometheus deployment/config | Mandatory monitoring | Add `kube-prometheus-stack` Helm values/manifests (local-friendly) + ServiceMonitor/PodMonitor or scrape config. |
| Application metrics instrumentation | App/ML monitoring | Add Django Prometheus metrics endpoint (`/metrics`) and custom counters/histograms for predictions/worker. |
| Grafana dashboards (real metrics) | Mandatory dashboards | Provision dashboards JSON for K8s, application, ML predictions. |
| Alert rules | Mandatory alerting | PrometheusRule alerts for API/db/worker down, restarts, CPU/memory, error rate, prediction failures/latency. |
| CI/CD image publish + deploy stages | Required CI/CD | Extend GitHub Actions: build/tag/push to GHCR, deploy to k8s (manual/controlled), rollout verification. |
| DevOps docs folder | Required deliverable | Create `docs/devops/*` (this audit + architecture/docker/k8s/prometheus/grafana/cicd/troubleshooting). |
| Reproducible monitoring install scripts/Make targets | Local demo | Add scripts/Makefile for cluster up/deploy/monitoring/access/logs/cleanup. |
| Evidence of end-to-end tested deployment | Final objective | Execute local deployment/tests and record results. |

## 3. Docker / Compose Audit

### Correct
- `docker-compose.yml` defines required services: `db` (Postgres 17), `backend` (gunicorn), `worker`, `dashboard` (nginx). Includes healthchecks, dependency ordering, persistent volumes (`postgres`, `media`, `static`), and model artifact mount.
- Backend Dockerfile uses Python slim image, installs CPU-only torch first (avoids CUDA bloat), installs pinned requirements, runs as non-root `agrisense` user, exposes 8000.
- Dashboard Dockerfile is multi-stage (Node build -> nginx alpine) and serves SPA with nginx.
- `.dockerignore` files exclude venv/node_modules/data/artifacts/outputs/secrets.

### Needs Improvement / Risks
- Backend image installs torch explicitly and also has torch pinned in `requirements.txt` (duplicate but usually harmless); keep but monitor image size/build time.
- Backend image contains ML code and torch (needed for prediction) which makes it heavy; acceptable given worker/API import path, but avoid duplicating into dashboard.
- Dashboard nginx runs as root (same as k8s). Compose has no container-level `user` hardening.
- No Docker healthcheck for dashboard container in compose (backend/db have checks).
- Compose uses `env_file: .env`; `.env.example` exists. Must ensure real `.env` not committed (currently not present).
- Worker depends on backend healthy (reasonable) but worker itself has no liveness signal beyond process exit.

## 4. GitHub Actions CI Audit

### Correct
- Workflow exists (`.github/workflows/ci.yml`) with concurrency, read-only permissions, backend lint/security/tests/coverage/pip-audit, dashboard build/tests/npm audit, Docker image build.
- Backend tests run against PostgreSQL service; migrations check included.

### Missing / Needs Improvement
- No Docker image publish to GHCR (no login/metadata/push).
- No image tagging strategy (SHA/semver/latest) for deployments.
- No Kubernetes deploy/rollout verification job.
- No environment protection/manual approval for deployment.
- No cache/buildx metadata for registry pushes (minor).
- No monitoring/config validation job (k8s render/kubeconform/promtool) yet.

## 5. Application Readiness for Monitoring (Actual)

- No Prometheus client library or `/metrics` endpoint in Django settings/urls.
- No custom metrics for predictions (count/duration/success/failure/pending) or worker heartbeat.
- No ServiceMonitor/PodMonitor manifests.
- Available signals today: K8s container/pod metrics (via kube-state-metrics/cadvisor when installed), Django health endpoints, DB health endpoint, logs.

## 6. Immediate Implementation Plan (Next Phases)

1. **Phase 2 (Docker):** harden Dockerfiles (non-root dashboard/nginx-unprivileged or safe port 8080, healthchecks where appropriate, keep images lean), update compose/nginx/k8s alignment.
2. **Phase 3 (Kubernetes):** restructure/extend `k8s/` for maintainable deployment (base + overlays), fix stale docs/config mismatches, add monitoring namespace/resources hooks, ensure model/config/secret handling is clear and reproducible.
3. **Phase 4 (Prometheus):** instrument Django with `django-prometheus` + custom prediction metrics; add metrics service exposure and Prometheus scrape config (prefer `kube-prometheus-stack`).
4. **Phase 5 (Grafana/alerts):** provision dashboards JSON + PrometheusRule alerts with sensible local thresholds.
5. **Phase 6 (CI/CD):** extend workflow for GHCR push and controlled k8s deploy/verification using secrets.
6. **Phase 7 (Test):** run local cluster deployment end-to-end and capture evidence.
7. **Phase 8 (Docs):** produce full `docs/devops` documentation matching actual implementation.

## 7. Audit Validation Commands Run

- `python deploy/k8s/validate.py` (pass, 0 errors; 3 known notes: worker no HTTP probe, postgres root startup, dashboard root startup).
- Repository inspection commands (`Get-ChildItem`, `Get-Content`, `rg`) on Docker/CI/k8s/backend/ML files.

## 8. Blockers / Environment Notes

- No Kubernetes cluster/tools were exercised in this audit (no `kubectl/kind/minikube` run). Cluster apply/smoke/E2E must be performed in Phase 7.
- Existing k8s manifests look structurally good but "works" can only be confirmed after real cluster deployment.


## 8. Implementation status update (after execution)

This audit was followed by implementation in the same working tree. Status:

- **Resolved:** stale K8s README statements, dashboard non-root hardening (nginx-unprivileged/8080 + `/healthz`), compose dashboard healthcheck/port alignment, Prometheus metrics endpoint and custom app metrics, Prometheus/Grafana/Alertmanager deployment manifests/values, ServiceMonitors + PrometheusRule alerts, Grafana dashboards provisioning, CI/CD workflow updates, and DevOps documentation set.
- **Validated locally:** `python deploy/k8s/validate.py` passes; Docker images build; kind cluster deployment completed; AgriSense pods reached Running/Ready; migrate job completed; backend `/api/health/ready/` returned OK; backend `/metrics` exposed `agrisense_*` metrics; a real submission API call completed and was diagnosed in-cluster.
- **Operational notes:** monitoring stack installed (`kube-prometheus-stack`) with AgriSense rule/dashboards configmaps applied. During rollout the local kind node experienced API pressure/transient TLS handshake timeouts; the demo scripts include a clean recreate/redeploy path. GitHub Actions workflow is updated in-repo but remote execution requires pushing to GitHub.
- **Final verification:** all three local monitoring links returned HTTP 200; 9 AgriSense alert rules loaded; the availability rules were corrected with `or vector(0)`; a controlled worker-down alert fired and resolved; three Grafana dashboards were discovered; a real submission was diagnosed end-to-end. See `docs/devops/EVIDENCE.md`.
