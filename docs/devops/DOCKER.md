# Docker

## Images

### Backend/Worker (`apps/backend/Dockerfile`)
- Base: `python:3.14-slim`
- Installs CPU-only PyTorch wheel first (avoids CUDA bloat).
- Installs pinned requirements (`requirements.txt`).
- Copies backend + minimal ML runtime (`predict_api.py`, `src/`).
- Runs as non-root user (`agrisense`, uid 1000).
- Entrypoint supports modes: `web`, `worker`, `migrate`, `collectstatic`.
- Worker exposes Prometheus metrics on `WORKER_METRICS_PORT` (default 9100).

Build (repo root context for backend image is `apps/` as used by compose/k8s):
```bash
docker build -f apps/backend/Dockerfile -t agrisense-backend:local apps
```

### Dashboard (`apps/dashboard/Dockerfile`)
- Multi-stage: Node 24 Alpine build -> `nginxinc/nginx-unprivileged:1.29-alpine`.
- Nginx listens on 8080 (non-root compatible).
- `/healthz` endpoint for container/K8s health checks.
- SPA routing via `try_files ... /index.html`.
- Proxies `/api/` and `/admin/` to `backend:8000` (Compose/K8s service DNS).

Build:
```bash
docker build -f apps/dashboard/Dockerfile -t agrisense-dashboard:local .
```

## Docker Compose

`docker-compose.yml` runs:
- `db` (postgres:17-alpine) with healthcheck
- `backend` (gunicorn) with healthcheck on `/api/health/ready/`
- `worker` (db_worker)
- `dashboard` (nginx) with healthcheck on `/healthz`

Run:
```bash
cp .env.example .env
# set real secrets in .env
docker compose up --build
# open http://localhost:8080
```

## Notes

- Model checkpoint is mounted from `./apps/ml/artifacts` (read-only) in Compose.
- For Kubernetes, model is loaded into PVC (`model-artifacts`) by `deploy/k8s/deploy.sh`.
- Do not commit real `.env` or secrets.
