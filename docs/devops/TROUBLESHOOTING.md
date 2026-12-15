# Troubleshooting

## Docker build fails (backend torch)
- Symptom: very slow/large image or CUDA packages.
- Fix: keep CPU wheel install line before `pip install -r requirements.txt`; build with Docker context `apps` for backend.

## Pods stuck in ImagePullBackOff (kind/minikube)
- Cause: cluster cannot pull local tags.
- Fix: load images into cluster:
  - kind: `kind load docker-image agrisense-backend:local --name agrisense`
  - minikube: `minikube image load agrisense-backend:local`

## Backend pods CrashLoopBackOff
- Check logs: `kubectl -n agrisense logs deploy/backend --tail=200`
- Common causes:
  - missing/invalid secrets (`SECRET_KEY`, DB password)
  - DB not ready (StatefulSet not ready)
  - migration job failed

## Migrate job fails
- `kubectl -n agrisense logs job/migrate`
- If schema changed and job immutable name conflicts during redeploy, delete job (deploy script already does).
- Verify DB credentials match `secrets.env` and ConfigMap.

## Worker running but predictions stay `submitted`
- Check worker logs: `kubectl -n agrisense logs deploy/worker --tail=200`
- Verify model exists in pod:
  `kubectl -n agrisense exec deploy/worker -- ls -l /app/ml/artifacts`
- Ensure `best_model.pt` was copied to PVC (`deploy.sh` does this when file exists).

## Dashboard loads but API calls fail
- Check nginx/backend services: `kubectl -n agrisense get svc,pods`
- Check ingress/port-forward URL.
- If using port-forward, set `FRONTEND_ORIGIN` to actual origin (e.g. `http://localhost:8080`) and restart backend pods.

## Prometheus targets not scraping
- Check ServiceMonitor namespace/labels (`release: monitoring`).
- Check Prometheus CR selectors (values file sets `serviceMonitorSelectorNilUsesHelmValues: false`).
- Verify targets: Prometheus UI -> Status -> Targets.
- Confirm backend `/metrics` returns data:
  `kubectl -n agrisense port-forward svc/backend 8000:8000` then open `http://localhost:8000/metrics`.

## Grafana/Prometheus links do not open
- Run `./deploy/scripts/check-monitoring-links.ps1` to test the NodePort URLs.
- On Windows prefer `http://127.0.0.1:30090` and `http://127.0.0.1:30300`; `localhost` may resolve to IPv6 while kind publishes IPv4 only.
- If the ports are blocked on your machine, use port-forward:
  `kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090`
  and `kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80`.
- Confirm the services exist with `kubectl -n monitoring get svc`.

## Grafana dashboards empty
- Confirm Prometheus datasource is working.
- Confirm dashboards ConfigMap applied in `monitoring` namespace.
- Generate traffic/submissions to produce app/ML metrics.

## Alerts not firing
- Check Prometheus Rules page.
- For local demo, some thresholds may need traffic/load to trigger.
- External notifications are not configured by default (`null` receiver).
