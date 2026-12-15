$ErrorActionPreference = "Stop"
$ns = "agrisense"
Write-Host "== Pods =="
kubectl -n $ns get pods -o wide
Write-Host "== Services =="
kubectl -n $ns get svc
Write-Host "== Backend health (in-cluster) =="
kubectl -n $ns exec deploy/backend -c backend -- python -c "import urllib.request; req=urllib.request.Request('http://127.0.0.1:8000/api/health/ready/', headers={'Host':'backend'}); print(urllib.request.urlopen(req).read().decode())"
Write-Host "== Metrics sample =="
kubectl -n $ns exec deploy/backend -c backend -- python -c "import urllib.request; req=urllib.request.Request('http://127.0.0.1:8000/metrics', headers={'Host':'backend'}); b=urllib.request.urlopen(req).read().decode().splitlines(); print('\n'.join([l for l in b if l.startswith('agrisense_')][:20]))"
Write-Host "== Worker metrics sample =="
kubectl -n $ns exec deploy/worker -c worker -- python -c "import urllib.request; b=urllib.request.urlopen('http://127.0.0.1:9100/metrics').read().decode().splitlines(); print('\n'.join([l for l in b if l.startswith('agrisense_') or l.startswith('python_')][:10]))"
