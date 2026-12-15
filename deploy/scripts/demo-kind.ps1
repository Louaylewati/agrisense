param(
  [string]$ClusterName = "agrisense"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root

Write-Host "==> Validate manifests"
python deploy/k8s/validate.py

Write-Host "==> Build images"
docker build -f apps/backend/Dockerfile -t agrisense-backend:local apps
docker build -f apps/dashboard/Dockerfile -t agrisense-dashboard:local .

Write-Host "==> Create kind cluster"
kind create cluster --name $ClusterName --config deploy/k8s/kind-cluster.yaml
kubectl cluster-info --context kind-$ClusterName

Write-Host "==> Install ingress-nginx"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=180s

Write-Host "==> Load images"
kind load docker-image agrisense-backend:local --name $ClusterName
kind load docker-image agrisense-dashboard:local --name $ClusterName

Write-Host "==> Ensure secrets file exists"
if (!(Test-Path deploy/k8s/overlays/local/secrets.env)) {
  Copy-Item deploy/k8s/overlays/local/secrets.env.example deploy/k8s/overlays/local/secrets.env
  Write-Host "Created secrets.env from example - EDIT IT for real use."
}

Write-Host "==> Deploy AgriSense"
kubectl delete job migrate -n agrisense --ignore-not-found
kubectl apply -k deploy/k8s/overlays/local
kubectl -n agrisense wait --for=condition=complete job/migrate --timeout=300s
kubectl -n agrisense rollout status deploy/backend --timeout=300s
kubectl -n agrisense rollout status deploy/worker --timeout=300s
kubectl -n agrisense rollout status deploy/dashboard --timeout=300s

Write-Host "==> Install monitoring"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n monitoring --create-namespace -f deploy/monitoring/prometheus/values.yaml
kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml

Write-Host "==> Status"
kubectl -n agrisense get pods
kubectl -n monitoring get pods
Write-Host "AgriSense (NodePort): http://localhost:8088 (Host header: agrisense.localhost)"
Write-Host "AgriSense (port-forward alternative): kubectl -n agrisense port-forward svc/dashboard 8080:8080 -> http://localhost:8080"
Write-Host "Prometheus: http://127.0.0.1:30090 (use 127.0.0.1, not localhost, if Windows resolves localhost to IPv6)"
Write-Host "Grafana: http://127.0.0.1:30300 (admin/admin)"
Write-Host "Alertmanager: http://127.0.0.1:30093"
Write-Host "Check links: ./deploy/scripts/check-monitoring-links.ps1"
