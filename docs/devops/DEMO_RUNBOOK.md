# Demo Runbook (Professor Presentation)

## 0. Install required tools (Windows)
```powershell
./deploy/scripts/install-devops-tools.ps1
# restart terminal, start Docker Desktop
docker version
kubectl version --client
kind version
helm version
```

## 1. Show architecture
- Explain components: dashboard, Django API, worker, PostgreSQL, Prometheus, Grafana.
- Mention async prediction flow and health/readiness probes.

## 2. Validate locally
```bash
python deploy/k8s/validate.py
```

## 3. Build images
```bash
docker build -f apps/backend/Dockerfile -t agrisense-backend:local apps
docker build -f apps/dashboard/Dockerfile -t agrisense-dashboard:local .
```

## 4. Start local Kubernetes
```bash
kind create cluster --name agrisense --config deploy/k8s/kind-cluster.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s
```

## 5. Deploy AgriSense
```bash
cp deploy/k8s/overlays/local/secrets.env.example deploy/k8s/overlays/local/secrets.env
# edit secrets.env
./deploy/k8s/deploy.sh
kubectl -n agrisense get pods
```

## 6. Install monitoring
```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f deploy/monitoring/prometheus/values.yaml
kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml
```

## 7. Access services
- Check all monitoring links first: `./deploy/scripts/check-monitoring-links.ps1`
- AgriSense (ingress/NodePort): `http://localhost:8088` with `Host: agrisense.localhost`
  - Browser-friendly alternative: `kubectl -n agrisense port-forward svc/dashboard 8080:8080` -> `http://localhost:8080`
- Prometheus: `http://127.0.0.1:30090` (opens the query UI at `/query`)
- Grafana: `http://127.0.0.1:30300` (admin/admin)
- Alertmanager: `http://127.0.0.1:30093`

Use `127.0.0.1` instead of `localhost` on Windows if `localhost` resolves to IPv6 while kind publishes the ports on IPv4 only.

Port-forward fallback (two terminals), if NodePort links are blocked:
```bash
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
```
Then open `http://127.0.0.1:9090` and `http://127.0.0.1:3000`.

## 8. Demonstrate app + metrics
- Login and submit a leaf image.
- Show prediction status changes to diagnosed.
- In Prometheus, query `agrisense_predictions_total` and `agrisense_http_requests_total`.
- In Grafana, show Kubernetes/Application/ML dashboards.

## 9. Show alerts
- Prometheus Alerts page: AgriSense rules loaded (`agrisense-alerts`).
- Optional live demo (controlled, auto-restores): `./deploy/scripts/demo-alert.ps1`
  - If the Prometheus NodePort API stalls, start the port-forward from section 7 and run `./deploy/scripts/demo-alert.ps1 -PrometheusUrl http://127.0.0.1:9090`.
  - Manual equivalent: `kubectl -n agrisense scale deploy/worker --replicas=0`, wait ~2-5 min for `AgriSenseWorkerDown` to go Pending/Firing, then restore with `--replicas=1`.
- Explain thresholds and how to configure real notification receivers (Alertmanager receiver is `null` by default).

## 10. Cleanup
```bash
kubectl delete -k deploy/k8s/overlays/local
helm uninstall monitoring -n monitoring
kind delete cluster --name agrisense
```
