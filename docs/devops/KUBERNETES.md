# Kubernetes Deployment

## Prerequisites

- Docker
- kubectl
- kind (recommended for local demo) or minikube
- helm (for monitoring stack)
- Python 3 (for offline manifest validation)

## Validate manifests (no cluster)

```bash
python deploy/k8s/validate.py
```

## Local cluster (kind)

```bash
kind create cluster --name agrisense --config deploy/k8s/kind-cluster.yaml
```

Install ingress-nginx (required for `agrisense.localhost` ingress):

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s
```

## Deploy AgriSense

```bash
cp deploy/k8s/overlays/local/secrets.env.example deploy/k8s/overlays/local/secrets.env
# edit secrets.env with real values
./deploy/k8s/deploy.sh
```

What `deploy.sh` does:
- builds backend/dashboard images from local source
- loads images into kind/minikube
- applies `deploy/k8s/overlays/local`
- copies `apps/ml/artifacts/best_model.pt` into `model-artifacts` PVC (if present)
- waits for migrate job + deployments rollout

## Access

- Ingress (with ingress-nginx): `http://agrisense.localhost` (or host port mapped by kind config)
- Port-forward fallback:
  ```bash
  kubectl -n agrisense port-forward svc/dashboard 8080:8080
  ```
  Then open `http://localhost:8080` (for API CORS/cookies in local setups, set `FRONTEND_ORIGIN` accordingly).

## Checks

```bash
kubectl -n agrisense get pods
kubectl -n agrisense get svc
kubectl -n agrisense logs deploy/backend --tail=100
kubectl -n agrisense logs deploy/worker --tail=100
kubectl -n agrisense get ingress
```

## Model

- Worker/backend mount `/app/ml/artifacts/best_model.pt` from PVC `model-artifacts`.
- Source model in repo: `apps/ml/artifacts/best_model.pt`.
- If missing, app still starts; predictions remain pending/unavailable until model is provided.

## Important runtime details

- Migrations run as Job `migrate` (not in web replicas).
- Backend/worker initContainers wait for `manage.py migrate --check`.
- Backend probes: `/api/health/live/` and `/api/health/ready/`.
- Dashboard probe: `/healthz` on port 8080.
- Worker metrics exposed on port 9100 (`/metrics`).

## Cleanup

```bash
kubectl delete -k deploy/k8s/overlays/local
kind delete cluster --name agrisense
```
