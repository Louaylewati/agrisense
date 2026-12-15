# Implementation & Test Evidence

This file records what was actually executed in this workspace (local Windows machine) and what was observed.

## Environment (observed)

- OS: Windows (PowerShell)
- Docker: `29.10.1` (Docker Desktop)
- kubectl: `v1.36.1` (client)
- kind: `v0.33.0`
- helm: `v4.3.0`
- minikube binary also present on machine (`C:\Program Files\Kubernetes\Minikube\minikube.exe`)

## Static validation (passed)

Commands:

```powershell
python deploy/k8s/validate.py
python -c "import yaml, pathlib; files=list(pathlib.Path('deploy').rglob('*.yaml'))+[pathlib.Path('.github/workflows/ci.yml')]; [list(yaml.safe_load_all(f.read_text(encoding='utf-8'))) for f in files]; print('YAML_OK', len(files))"
python -m py_compile apps/backend/accounts/models.py apps/backend/accounts/permissions.py apps/backend/config/settings.py apps/backend/config/urls.py apps/backend/core/metrics.py apps/backend/core/tasks.py deploy/k8s/validate.py
```

Observed:

- `base: 13 objects ... 0 error(s)`
- `overlay 'local': 15 objects ... 0 error(s)`
- `overlay 'ci': 15 objects ... 0 error(s)`
- `YAML_OK 19`
- `PY_COMPILE_OK`

The CI overlay was also rendered successfully with a placeholder `secrets.env` (created only for the check, then removed). `git check-ignore` confirms `deploy/k8s/overlays/*/secrets.env` is ignored.

## Docker build (passed)

Commands:

```powershell
docker build -f apps/backend/Dockerfile -t agrisense-backend:local apps
docker build -f apps/dashboard/Dockerfile -t agrisense-dashboard:local .
```

Observed:

- `agrisense-backend:local` built successfully
- `agrisense-dashboard:local` built successfully

## Kubernetes local deployment (kind) - observed

The cluster was rebuilt cleanly after the stability fixes:

```powershell
kind delete cluster --name agrisense
kind create cluster --name agrisense --config deploy/k8s/kind-cluster.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=300s
```

Images were loaded into kind, manifests were applied from `deploy/k8s/overlays/local`, migrations completed, and all rollouts succeeded:

- `job.batch/migrate condition met`
- `deployment "backend" successfully rolled out` (2 replicas)
- `deployment "worker" successfully rolled out`
- `deployment "dashboard" successfully rolled out` (2 replicas)

Final status after the alert demo and cleanup: `backend 2/2`, `worker 1/1`, `dashboard 2/2`; `monitoring-kube-prometheus-operator 1/1`, `monitoring-grafana 1/1`.

`best_model.pt` (16 MB) was copied into the `model-artifacts` PVC with the temporary `model-loader` pod and verified as `-rw-r--r-- ... /model/best_model.pt`.

Stability fixes verified:

- `HOME=/tmp` and `GUNICORN_WORKERS=2` in `deploy/k8s/base/configmap.yaml`; the backend log scan showed no `Control server error`/`Read-only file system` messages.
- Operator probe timeouts/thresholds hardened in `deploy/monitoring/prometheus/values.yaml`; `monitoring-kube-prometheus-operator` and `monitoring-grafana` both reported `1/1` `1` `1`.

### Health check (observed)

```powershell
kubectl -n agrisense exec deploy/backend -c backend -- python -c "import urllib.request; req=urllib.request.Request('http://127.0.0.1:8000/api/health/ready/', headers={'Host':'backend'}); print(urllib.request.urlopen(req).read().decode())"
```

Observed response:

- `{"status": "ok", "database": "ok"}`

### Metrics endpoint (observed)

`/metrics` returned Prometheus metrics including `django_http_*`, `agrisense_http_requests_total`, worker prediction metrics, and Python process metrics.

### End-to-end submission -> diagnosis (observed)

A demo farmer user was created in-cluster and an authenticated submission was posted to `POST /api/submissions/` with a generated JPEG leaf image.

Observed:

- `role_after_save=farmer` (the `FARMER` input was normalized by the role fix)
- `submit_status=201`, `id=1`
- Database queue row: `core.tasks.predict_submission` with status `SUCCESSFUL`
- After worker processing:
  - `status=diagnosed`
  - `diagnosis_count=1`
  - `prediction_error=`

This confirms the full flow: API -> DB task queue -> worker -> model inference -> diagnosis stored.

## Monitoring stack (observed installed)

```powershell
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f deploy/monitoring/prometheus/values.yaml
kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml
```

Observed:

- Prometheus, Grafana, Alertmanager, operator, kube-state-metrics and node-exporter pods running in `monitoring`
- `ServiceMonitor` resources created (`agrisense-backend`, `agrisense-worker`)
- `PrometheusRule` `agrisense-alerts` created
- Grafana dashboard ConfigMap `agrisense-grafana-dashboards` created
- AgriSense scrape targets reported `up`: `backend` x2 and `agrisense-worker-metrics` x1

### Alert rules (observed)

Prometheus `/api/v1/rules?type=alert` showed `agrisense_alert_rules=9`:

- `AgriSenseBackendDown`, `AgriSenseWorkerDown`, `AgriSensePostgresDown`, `AgriSensePodRestartingFrequently`
- `AgriSensePodHighCPU`, `AgriSensePodHighMemory`
- `AgriSenseHighApiErrorRate`, `AgriSenseHighPredictionLatency`, `AgriSensePredictionFailures`

A real bug was found and fixed: `sum(up{...}) < 1` produces an empty vector after the last target disappears, so it never fires. The availability rules now use `sum(up{...} or vector(0)) < 1`, and the live rules were confirmed to contain `vector(0)`.

### Controlled alert fire/resolve (observed)

```powershell
./deploy/scripts/demo-alert.ps1 -PrometheusUrl http://127.0.0.1:9090 -WaitSeconds 300
```

Observed sequence:

- Before: `AgriSenseWorkerDown = inactive`
- `deployment.apps/worker scaled` to 0
- States progressed: `inactive` -> `pending` -> `firing`
- `deployment.apps/worker scaled` back to 1 and `deployment "worker" successfully rolled out`
- After Prometheus re-evaluated: `AgriSenseWorkerDown_alerts=0` (resolved)

The script restores the worker in a `finally` block, so a failed/aborted demo cannot leave the cluster scaled down.

### Grafana dashboards (observed)

`curl -u admin:admin http://127.0.0.1:30300/api/search?query=AgriSense` returned 3 dashboards:

- `AgriSense - Application` (`agrisense-app`)
- `AgriSense - Kubernetes Infrastructure` (`agrisense-k8s`)
- `AgriSense - ML Predictions` (`agrisense-ml`)

## Local links (observed)

Kind publishes these host ports:

- `80/tcp -> 0.0.0.0:8088` (ingress; `Host: agrisense.localhost`)
- `30090/tcp -> 0.0.0.0:30090` (Prometheus)
- `30093/tcp -> 0.0.0.0:30093` (Alertmanager)
- `30300/tcp -> 0.0.0.0:30300` (Grafana)

Exact URLs and observed results:

- `http://127.0.0.1:30090/query` -> Prometheus query UI (HTTP 200 when the Windows port relay is healthy)
- `http://127.0.0.1:30300/login` -> HTTP 200 (login `admin`/`admin`)
- `http://127.0.0.1:30093/-/ready` -> HTTP 200
- `http://127.0.0.1:8088/api/health/ready/` with `Host: agrisense.localhost` -> `{"status": "ok", "database": "ok"}`

Final clean-state check (`./deploy/scripts/check-monitoring-links.ps1`) reported all three links OK:

- `OK Prometheus http://127.0.0.1:30090/query -> HTTP 200`
- `OK Grafana http://127.0.0.1:30300/login -> HTTP 200`
- `OK Alertmanager http://127.0.0.1:30093/-/ready -> HTTP 200`

On this Windows host the Docker Desktop WSL port relay can intermittently stall when several long-lived port-forwards are active. Grafana and Alertmanager NodePorts stayed stable; after closing the extra port-forward, Prometheus returned to HTTP 200. A direct port-forward is also reliable:

```powershell
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
# http://127.0.0.1:9090
```

This is why `deploy/scripts/check-monitoring-links.ps1` retries transient failures and prints port-forward fallbacks, and why the docs prefer `127.0.0.1` over `localhost` (Windows may resolve `localhost` to IPv6 while kind publishes IPv4).

## Issues found during testing and fixed

- **Broken `/metrics` import in `urls.py`** (bad patch artifact) caused Django startup failure in migrate job -> fixed and image rebuilt.
- **`secrets.env` BOM/encoding issue** caused secret parsing/startup issues -> recreated as UTF-8 without BOM.
- **Role casing mismatch** (`FARMER` vs `farmer`) caused `403` on farmer-only submission endpoint -> fixed in `accounts/models.py` (normalize role) and `accounts/permissions.py` (case-insensitive role check).
- **Gunicorn 26 control socket** attempted to write under the read-only `/home/agrisense` -> `HOME=/tmp` added to the ConfigMap and worker count lowered to 2.
- **Model PVC mount is read-only in app pods** -> model copy performed via temporary loader pod with RW mount (scripted approach documented).
- **Operator probes too aggressive on a busy laptop/kind node** -> timeouts/failure thresholds increased in Helm values.
- **Availability alerts could not fire when the final target vanished** -> `or vector(0)` added to backend/worker expressions.
- **Windows/kind link stalls and IPv6 `localhost`** -> link checker retries, docs use `127.0.0.1`, and port-forward fallbacks are documented in every relevant doc.
- **Local kind API instability under load** (TLS handshake timeout / transient API errors) observed during repeated image reload/restarts on this machine -> cluster recreated cleanly; use provided scripts and allow rollouts to settle.

## CI/CD (local validation)

`.github/workflows/ci.yml` parses as valid YAML with jobs:

- `backend`, `dashboard`, `docker`, `k8s-validate`, `publish`, `deploy`

The deploy job is manual-only (`workflow_dispatch` with `deploy=true`), uses a dedicated `deploy/k8s/overlays/ci` overlay, writes git-ignored `secrets.env` from GitHub Secrets, creates a GHCR pull secret, pins images to `sha-<commit>`, loads the model into the PVC, and runs a readiness smoke check.

The commit `e5b0cc3` was pushed to `origin/main`, and GitHub Actions started run [#1](https://github.com/Louaylewati/agrisense/actions/runs/49493157681). The workflow file itself parsed and all six jobs were created, but every job failed in ~2 seconds with no steps. GitHub's annotation says:

> The job was not started because your account is locked due to a billing issue.

This is a repository-account/billing block, not a workflow/YAML error; the same startup failure is visible on older runs in the repo. Once billing is restored, re-run the workflow. Deploy remains manual (`workflow_dispatch` with `deploy=true`) and requires `KUBECONFIG_B64`, `SECRET_KEY`, `POSTGRES_PASSWORD`, and `ADMIN_PASSWORD`. No production deployment is performed automatically.
