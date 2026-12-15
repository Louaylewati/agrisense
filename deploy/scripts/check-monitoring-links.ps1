# Verifies the local NodePort links used by the demo.
# Retries once because Docker Desktop's Windows port relay can stall briefly after a restart.
# If a link still fails, the script prints port-forward commands that work on any cluster.
param(
  [string]$Context = "kind-agrisense",
  [int]$Retries = 3
)

$ErrorActionPreference = "Continue"
$urls = @(
  @{ Name = "Prometheus"; Url = "http://127.0.0.1:30090/query" },
  @{ Name = "Grafana";    Url = "http://127.0.0.1:30300/login" },
  @{ Name = "Alertmanager"; Url = "http://127.0.0.1:30093/-/ready" }
)

function Get-HttpCode([string]$Url) {
  for ($attempt = 1; $attempt -le $Retries; $attempt++) {
    $code = & curl.exe -sS -o NUL -w "%{http_code}" --max-time 10 $Url 2>$null
    if ($code -match "^2\d\d$") { return [int]$code }
    if ($attempt -lt $Retries) { Start-Sleep -Seconds 2 }
  }
  return 0
}

Write-Host "== Local monitoring links =="
$failures = 0
foreach ($item in $urls) {
  $code = Get-HttpCode $item.Url
  if ($code -ge 200 -and $code -lt 300) {
    Write-Host ("OK   {0,-12} {1} -> HTTP {2}" -f $item.Name, $item.Url, $code)
  } else {
    $failures++
    Write-Host ("FAIL {0,-12} {1} -> HTTP {2}" -f $item.Name, $item.Url, $code)
  }
}

Write-Host ""
if ($failures -eq 0) {
  Write-Host "All local NodePort links are working."
} else {
  Write-Host "If a link fails, use port-forward instead (two terminals):"
  Write-Host ("  kubectl --context {0} -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090" -f $Context)
  Write-Host "  # then open http://127.0.0.1:9090"
  Write-Host ("  kubectl --context {0} -n monitoring port-forward svc/monitoring-grafana 3000:80" -f $Context)
  Write-Host "  # then open http://127.0.0.1:3000 (admin/admin)"
  exit 1
}
