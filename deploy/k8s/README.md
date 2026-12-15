# AgriSense on Kubernetes

Manifests for running the same stack as `docker-compose.yml` on Kubernetes. This directory contains
the application manifests (base + local overlay). Monitoring (Prometheus/Grafana/alerts) is provided
under `deploy/monitoring/` and documented in `docs/devops/`. Validate manifests offline with
`python deploy/k8s/validate.py`; cluster deployment requires kubectl + a local cluster (kind/minikube) + Docker.

```
deploy/k8s/
├── base/                      environment-independent manifests (kustomize)
│   ├── namespace.yaml         namespace agrisense
│   ├── configmap.yaml         non-secret settings (same names as .env)
│   ├── storage.yaml           PVCs: media (photos), model-artifacts (best_model.pt)
│   ├── postgres.yaml          PostgreSQL 17 StatefulSet + Service "db"
│   ├── migrate-job.yaml       migrations + first admin, once per deployment
│   ├── backend.yaml           Django/gunicorn Deployment (2 replicas) + Service "backend"
│   ├── worker.yaml            prediction worker Deployment
│   ├── dashboard.yaml         Angular + nginx Deployment (2 replicas) + Service "dashboard"
│   ├── ingress.yaml           http://agrisense.localhost → dashboard (ingress-nginx)
│   └── networkpolicy.yaml     only backend/worker/migrate reach PostgreSQL
├── overlays/local/            laptop cluster: image tags :local, secrets from secrets.env
├── deploy.sh                  build → load images → apply → load model → wait
├── validate.py                offline checks of the manifests (no cluster needed)
└── container-check.sh         runs the backend image as the manifests do, with Docker only
```

## How Compose maps to Kubernetes

| Docker Compose | Kubernetes | Why it changed |
| --- | --- | --- |
| `.env` | ConfigMap `agrisense-config` + Secret `agrisense-secrets` (from `overlays/local/secrets.env`) | Secrets kept apart from settings |
| `db` service + `postgres` volume | StatefulSet `postgres` + PVC from `volumeClaimTemplates`, Service `db` | Same host name, so Django's settings are unchanged |
| `web` runs `migrate` at start | Job `migrate`; web and worker pods wait for it (`migrate --check` init container) | Several replicas must not migrate at once |
| `static` volume shared by backend and nginx | init container `collect-django-static` in each dashboard pod (emptyDir) | Pods cannot easily share a volume |
| `./apps/ml/artifacts` bind mount | PVC `model-artifacts`, filled once by `deploy.sh` | No host folder in a cluster |
| healthcheck on `/api/health/ready/` | `/api/health/live/` (liveness, no DB) and `/api/health/ready/` (readiness, DB) | A database outage takes pods out of the Service instead of restarting them in a loop |
| `restart: unless-stopped` | Deployments, probes, `rollingUpdate` with `maxUnavailable: 0` | Self-healing, zero-downtime updates |
| port 8080 on the host | Ingress `agrisense.localhost` | One entry point |

Every application container runs **non-root (uid 1000), with a read-only root filesystem, all
capabilities dropped** and a writable `/tmp` only. `container-check.sh` proves the image works
that way (13 checks, including a real upload diagnosed by the read-only worker).

## Deploy (later, once the tools are installed)

Needs: `kubectl`, a local cluster (`kind`, `minikube` or `k3d`) with **ingress-nginx**, Docker.

```bash
cp deploy/k8s/overlays/local/secrets.env.example deploy/k8s/overlays/local/secrets.env  # edit it
deploy/k8s/deploy.sh
# open http://agrisense.localhost
```

Without an ingress controller: `kubectl -n agrisense port-forward svc/dashboard 8080:8080`.

## Checks that run today (no cluster)

```bash
npm run test:k8s      # = testing/run.sh k8s: validate.py + container-check.sh
```

- `validate.py`: every manifest listed and parsed; Service selectors and named ports match;
  ConfigMap/Secret keys, PVCs and Services referenced exist; probe paths are real Django URLs;
  the nginx upstream `backend:8000` is a Service; every setting Django requires is provided;
  requests and memory limits everywhere; probes on HTTP containers; non-root; no `:latest`.
  Exceptions are printed with their reason (worker has no HTTP port; nginx and PostgreSQL
  official images start as root).
- `container-check.sh`: the migrate Job, the wait-for-migrations init container, collectstatic,
  gunicorn and the worker all run read-only and non-root; readiness 503 / liveness 200 with the
  database down; clean exit on SIGTERM; no download at start.

## Notes / follow-ups

- **Apply to a real cluster** (needs downloads: kubectl, kind/minikube/k3d, ingress-nginx).
  Then: schema validation (`kubectl apply --dry-run=server` or kubeconform), run `deploy.sh`,
  and re-run the E2E and REL-7 scenarios against `agrisense.localhost`.
- **Multi-node storage:** the PVCs are ReadWriteOnce, fine on one node. Several nodes need a
  ReadWriteMany class or photos in object storage (django-storages + S3/MinIO).
- **Static files:** WhiteNoise in the backend would remove the dashboard's collectstatic init
  container (needs a new Python package).
- **nginx-unprivileged** image so the dashboard pod is non-root too.
- **Images in a registry** with immutable tags (git SHA) instead of `:local`, built by CI.
- **Secrets:** Sealed Secrets or External Secrets instead of a local `secrets.env`.
- Optional: HorizontalPodAutoscaler for backend, PodDisruptionBudgets, a Helm chart.
