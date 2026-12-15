.PHONY: help k8s-validate docker-build kind-up kind-load deploy monitoring monitoring-dashboards monitoring-links demo-alert smoke status logs clean

NAMESPACE ?= agrisense
MON_NS ?= monitoring
KIND_CLUSTER ?= agrisense

help:
	@echo "Targets: k8s-validate docker-build kind-up kind-load deploy monitoring monitoring-dashboards monitoring-links demo-alert smoke status logs clean"

k8s-validate:
	python deploy/k8s/validate.py

docker-build:
	docker build -f apps/backend/Dockerfile -t agrisense-backend:local apps
	docker build -f apps/dashboard/Dockerfile -t agrisense-dashboard:local .

kind-up:
	kind create cluster --name $(KIND_CLUSTER) --config deploy/k8s/kind-cluster.yaml || true
	kubectl cluster-info --context kind-$(KIND_CLUSTER)

kind-load:
	kind load docker-image agrisense-backend:local --name $(KIND_CLUSTER)
	kind load docker-image agrisense-dashboard:local --name $(KIND_CLUSTER)

deploy:
	bash deploy/k8s/deploy.sh

monitoring:
	helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
	helm repo update
	helm upgrade --install monitoring prometheus-community/kube-prometheus-stack -n $(MON_NS) --create-namespace -f deploy/monitoring/prometheus/values.yaml
	kubectl apply -f deploy/monitoring/prometheus/servicemonitors.yaml
	kubectl apply -f deploy/monitoring/prometheus/alerts.yaml
	kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml

monitoring-dashboards:
	kubectl apply -f deploy/monitoring/grafana/dashboards-configmap.yaml

monitoring-links:
	powershell -NoProfile -ExecutionPolicy Bypass -File deploy/scripts/check-monitoring-links.ps1

demo-alert:
	powershell -NoProfile -ExecutionPolicy Bypass -File deploy/scripts/demo-alert.ps1

smoke:
	powershell -NoProfile -ExecutionPolicy Bypass -File deploy/scripts/smoke.ps1

status:
	kubectl get pods -n $(NAMESPACE) -o wide
	kubectl get pods -n $(MON_NS) -o wide
	kubectl get svc -n $(NAMESPACE)
	kubectl get svc -n $(MON_NS)

logs:
	kubectl logs -n $(NAMESPACE) deploy/backend --tail=100

clean:
	kubectl delete -k deploy/k8s/overlays/local --ignore-not-found
	helm uninstall monitoring -n $(MON_NS) || true
	kubectl delete namespace $(NAMESPACE) --ignore-not-found
