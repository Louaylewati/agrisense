#!/usr/bin/env bash
# Deploys AgriSense to the current kubectl context (a local kind, minikube or k3d cluster).
#
#   deploy/k8s/deploy.sh            # build images, load them, apply, load the model, wait
#   OVERLAY=local deploy/k8s/deploy.sh
#   SKIP_BUILD=1 deploy/k8s/deploy.sh
#
# Needs: docker, kubectl (with kustomize, built in), a running cluster with an ingress controller
# (ingress-nginx) for http://agrisense.localhost, and deploy/k8s/overlays/<overlay>/secrets.env.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
K8S="$ROOT/deploy/k8s"
OVERLAY="${OVERLAY:-local}"
NS=agrisense
TAG=local
MODEL="$ROOT/apps/ml/artifacts/best_model.pt"
kc() { kubectl -n "$NS" "$@"; }
say() { printf '\n==> %s\n' "$*"; }

command -v kubectl >/dev/null || { echo "kubectl is not installed."; exit 1; }
kubectl cluster-info >/dev/null 2>&1 || { echo "No cluster reachable in context '$(kubectl config current-context 2>/dev/null)'."; exit 1; }
[[ -f "$K8S/overlays/$OVERLAY/secrets.env" ]] || {
  echo "Missing $K8S/overlays/$OVERLAY/secrets.env: copy secrets.env.example and set real values."; exit 1; }

if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  say "Build the images (Docker Compose definitions) and tag them :$TAG"
  # The compose file requires POSTGRES_PASSWORD even to build; the value is not used here.
  POSTGRES_PASSWORD=build-only docker compose -f "$ROOT/docker-compose.yml" build backend dashboard
  docker tag agrisense-backend:latest "agrisense-backend:$TAG"
  docker tag agrisense-dashboard:latest "agrisense-dashboard:$TAG"
fi

say "Make the images available to the cluster"
context="$(kubectl config current-context)"
for image in "agrisense-backend:$TAG" "agrisense-dashboard:$TAG"; do
  case "$context" in
    kind-*)     kind load docker-image "$image" --name "${context#kind-}" ;;
    minikube)   minikube image load "$image" ;;
    k3d-*)      k3d image import "$image" -c "${context#k3d-}" ;;
    *)          echo "Context '$context': assuming the cluster shares Docker's images (Docker Desktop/k3s)." ;;
  esac
done

say "Apply the manifests (overlay: $OVERLAY)"
# Jobs are immutable: remove the previous migration run so this deployment runs its own.
kc delete job migrate --ignore-not-found
kubectl apply -k "$K8S/overlays/$OVERLAY"
# Give the API a moment to register the newly created Job before waiting.
sleep 2
# Give the API a moment to register the newly created Job before waiting.
sleep 2
sleep 2

say "Load the trained model into its volume (once)"
if [[ -f "$MODEL" ]]; then
  if ! kc exec deploy/worker -c worker -- test -f /app/ml/artifacts/best_model.pt 2>/dev/null; then
    kc delete pod model-loader --ignore-not-found --wait
    kc apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata: {name: model-loader}
spec:
  restartPolicy: Never
  securityContext: {runAsNonRoot: true, runAsUser: 1000, fsGroup: 1000}
  containers:
    - name: loader
      image: agrisense-backend:$TAG
      command: ["sleep", "600"]
      securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}}
      volumeMounts: [{name: model, mountPath: /model}]
  volumes: [{name: model, persistentVolumeClaim: {claimName: model-artifacts}}]
EOF
    kc wait --for=condition=Ready pod/model-loader --timeout=180s
    kc cp "$MODEL" model-loader:/model/best_model.pt
    kc delete pod model-loader --wait
    echo "Model copied."
  else
    echo "The model is already in the volume."
  fi
else
  echo "No $MODEL: the app runs, and diagnoses wait until a model is loaded (REL-1)."
fi

say "Wait for the migrations and the rollout"
kc wait --for=condition=Complete job/migrate --timeout=300s
for deployment in backend worker dashboard; do
  kc rollout status "deploy/$deployment" --timeout=300s
done

say "Ready"
kc get pods
echo
echo "Open http://agrisense.localhost (needs an ingress controller), or without one:"
echo "  kubectl -n $NS port-forward svc/dashboard 8080:8080   # then http://localhost:8080"
echo "  (with port-forward, set FRONTEND_ORIGIN=http://localhost:8080 in the ConfigMap)"
echo "Monitoring (after install): Prometheus http://127.0.0.1:30090 Grafana http://127.0.0.1:30300"
