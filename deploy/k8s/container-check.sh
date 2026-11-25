#!/usr/bin/env bash
# Runs the backend image the way the Kubernetes manifests do, with Docker only (no cluster):
# non-root (uid 1000), read-only root filesystem, tmpfs /tmp, all capabilities dropped,
# RUN_MIGRATIONS=0 with migrations as a separate step, probes sent with Host: backend.
# Uses only images already built locally (IMG, postgres:17-alpine); throwaway network/containers.
#
#   IMG=agrisense-perf-backend deploy/k8s/container-check.sh     # (testing/run.sh k8s)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
IMG="${IMG:-agrisense-perf-backend}"; CLIENT_IMG="${CLIENT_IMG:-agrisense-perf-backend}"; NET=k8slike; ART="$PWD/apps/ml/artifacts"
ENV=(-e SECRET_KEY=k8s-like-check-0123456789abcdef0123456789abcdef -e DEBUG=False -e USE_HTTPS=False
     -e ALLOWED_HOSTS=backend,localhost -e FRONTEND_ORIGIN=http://agrisense.localhost
     -e POSTGRES_HOST=db -e POSTGRES_DB=agrisense -e POSTGRES_USER=agrisense -e POSTGRES_PASSWORD=pw
     -e RUN_MIGRATIONS=0 -e RUN_COLLECTSTATIC=0 -e ADMIN_USERNAME=admin -e ADMIN_EMAIL=a@example.com
     -e ADMIN_PASSWORD=K8s-Like-Admin-2026)
RO=(--read-only --tmpfs /tmp --user 1000:1000 --cap-drop ALL --security-opt no-new-privileges --network $NET)
ok=0; fail=0
result() { if [[ "$1" == 0 ]]; then echo "PASS $2"; ok=$((ok+1)); else echo "FAIL $2"; fail=$((fail+1)); fi; }
cleanup() { docker rm -f k8s-db k8s-web k8s-worker >/dev/null 2>&1; docker network rm $NET >/dev/null 2>&1; docker volume rm k8s-media >/dev/null 2>&1; }
cleanup; docker network create $NET >/dev/null; docker volume create k8s-media >/dev/null
docker run -d --name k8s-db --network $NET --network-alias db -e POSTGRES_DB=agrisense -e POSTGRES_USER=agrisense -e POSTGRES_PASSWORD=pw postgres:17-alpine >/dev/null
for _ in $(seq 30); do docker exec k8s-db pg_isready -U agrisense -d agrisense >/dev/null 2>&1 && break; sleep 1; done
sleep 2
# A new Docker volume is owned by root; Kubernetes makes it writable with fsGroup: 1000.
docker run --rm --user 0 -v k8s-media:/app/backend/media --entrypoint chown $IMG -R 1000:1000 /app/backend/media

docker run --rm "${RO[@]}" "${ENV[@]}" --entrypoint sh $IMG -c 'python manage.py migrate --check >/dev/null 2>&1'
[[ $? -ne 0 ]]; result $? "wait-for-migrations sees pending migrations before the Job"
docker run --rm "${RO[@]}" "${ENV[@]}" $IMG migrate >/dev/null 2>&1; result $? "migrate Job runs read-only (migrations + admin)"
docker run --rm "${RO[@]}" "${ENV[@]}" --entrypoint sh $IMG -c 'python manage.py migrate --check'; result $? "wait-for-migrations passes after the Job"
docker run --rm "${RO[@]}" "${ENV[@]}" --tmpfs /app/backend/staticfiles:uid=1000 $IMG collectstatic; result $? "collectstatic init container runs read-only"

docker run -d --name k8s-web --network-alias backend "${RO[@]}" "${ENV[@]}" -v k8s-media:/app/backend/media -v "$ART:/app/ml/artifacts:ro" $IMG web >/dev/null
probe() { docker run --rm --network $NET --entrypoint python $IMG -c "
import urllib.request,sys
try: r=urllib.request.urlopen(urllib.request.Request('http://backend:8000$1', headers={'Host':'backend'}), timeout=5); print(r.status)
except urllib.error.HTTPError as e: print(e.code)
except Exception as e: print('down')"; }
for _ in $(seq 30); do [[ "$(probe /api/health/live/)" == 200 ]] && break; sleep 1; done
[[ "$(probe /api/health/live/)" == 200 ]]; result $? "web: liveness 200 (gunicorn, read-only, RUN_MIGRATIONS=0)"
[[ "$(probe /api/health/ready/)" == 200 ]]; result $? "web: readiness 200 with the database up"
docker logs k8s-web 2>&1 | grep -q "Applying\|migrat" ; [[ $? -ne 0 ]]; result $? "web: did not run migrations itself"

docker run -d --name k8s-worker "${RO[@]}" "${ENV[@]}" -v k8s-media:/app/backend/media:ro -v "$ART:/app/ml/artifacts:ro" $IMG worker >/dev/null
sleep 8; [[ "$(docker inspect -f '{{.State.Running}}' k8s-worker)" == true ]]; result $? "worker: running read-only after 8 s"

# Upload through the API, then the read-only worker diagnoses it.
docker exec k8s-web python manage.py shell -c "
from accounts.models import User; User.objects.create_user('k8sfarmer', password='K8s-Farmer-Pass-2026', role='farmer')" >/dev/null 2>&1
# The test client runs from CLIENT_IMG (it needs `requests`, a test tool the image under test may lack).
docker run --rm --network $NET -v "$PWD/testing/stack/fixtures:/f:ro" --entrypoint python $CLIENT_IMG -c "
import requests,time,sys
B='http://backend:8000/api'; h={'Host':'backend'}
t=requests.post(B+'/auth/token/',json={'identifier':'k8sfarmer','password':'K8s-Farmer-Pass-2026'},headers=h).json()['access']
h['Authorization']='Bearer '+t
crop=requests.get(B+'/crops/',headers=h).json(); crop=(crop['results'] if isinstance(crop,dict) else crop)[0]['id']
pk=requests.post(B+'/submissions/',data={'crop':crop},files={'image':('leaf.png',open('/f/leaf.png','rb'),'image/png')},headers=h).json()['id']
for _ in range(45):
    s=requests.get(f'{B}/submissions/{pk}/',headers=h).json()['status']
    if s=='diagnosed': sys.exit(0)
    time.sleep(1)
sys.exit(1)"; result $? "upload stored on the volume, diagnosed by the read-only worker"

docker stop k8s-db >/dev/null
[[ "$(probe /api/health/ready/)" == 503 ]]; result $? "web: readiness 503 with the database down"
[[ "$(probe /api/health/live/)" == 200 ]]; result $? "web: liveness still 200 with the database down (no restart loop)"

docker stop -t 30 k8s-web >/dev/null; code=$(docker inspect -f '{{.State.ExitCode}}' k8s-web)
[[ "$code" == 0 ]]; result $? "web: clean exit on SIGTERM (exit code $code)"
docker logs k8s-worker 2>&1 | grep -c "download.pytorch.org" | grep -qx 0; result $? "worker: no download at start"
echo "$ok passed, $fail failed"; cleanup; [[ $fail -eq 0 ]]
