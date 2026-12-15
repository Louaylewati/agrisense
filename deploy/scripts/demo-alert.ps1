# Controlled alert demo: stop the prediction worker until AgriSenseWorkerDown fires,
# then restore it and wait for the alert to resolve. Safe for a local demo cluster.
# Uses a retrying HTTP helper because the Windows/kind NodePort relay can stall briefly.
param(
  [string]$Context = "kind-agrisense",
  [string]$Namespace = "agrisense",
  [string]$PrometheusUrl = "http://127.0.0.1:30090",
  [int]$WaitSeconds = 300,
  [int]$Retries = 3
)

$ErrorActionPreference = "Continue"

function Invoke-PromApi([string]$Path) {
  for ($attempt = 1; $attempt -le $Retries; $attempt++) {
    $body = & curl.exe -sS --max-time 15 "$PrometheusUrl$Path" 2>$null | Out-String
    if ($body -and $body.Trim().StartsWith("{")) { return $body }
    if ($attempt -lt $Retries) { Start-Sleep -Seconds 2 }
  }
  return ""
}

function Get-AlertState([string]$name) {
  $body = Invoke-PromApi "/api/v1/alerts"
  if (-not $body) { return "unknown" }
  # Only single quotes in the Python source: Windows PowerShell strips double
  # quotes when passing a -c argument to native executables.
  $state = $body | python -c @'
import json, sys
try:
    data = json.load(sys.stdin)
except Exception:
    print('unknown')
    raise SystemExit(0)
name = sys.argv[1]
matches = [a for a in data.get('data', {}).get('alerts', []) if a.get('labels', {}).get('alertname') == name]
print(matches[0].get('state', 'unknown') if matches else 'inactive')
'@ $name
  return ($state | Select-Object -First 1).Trim()
}

if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
  Write-Host "ERROR: kubectl is not on PATH. Run ./deploy/scripts/install-devops-tools.ps1 first."
  exit 1
}

$baseline = Get-AlertState "AgriSenseWorkerDown"
if ($baseline -eq "unknown") {
  Write-Host "ERROR: cannot query Prometheus at $PrometheusUrl."
  Write-Host "Start a port-forward and rerun with -PrometheusUrl http://127.0.0.1:9090."
  exit 1
}

Write-Host "==> Before: AgriSenseWorkerDown = $baseline"
Write-Host "==> Scaling $Namespace/worker to 0 (alert demo)"
kubectl --context $Context -n $Namespace scale deploy/worker --replicas=0
if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: scale failed; worker state unchanged."; exit 1 }

$fired = $false
try {
  $deadline = (Get-Date).AddSeconds($WaitSeconds)
  while ((Get-Date) -lt $deadline) {
    $state = Get-AlertState "AgriSenseWorkerDown"
    Write-Host ("    state={0}  ({1}s left)" -f $state, [int]($deadline - (Get-Date)).TotalSeconds)
    if ($state -eq "firing") { $fired = $true; break }
    Start-Sleep -Seconds 10
  }
} finally {
  Write-Host "==> Restoring $Namespace/worker to 1 replica"
  kubectl --context $Context -n $Namespace scale deploy/worker --replicas=1
  kubectl --context $Context -n $Namespace rollout status deploy/worker --timeout=180s
}

if ($fired) {
  Write-Host "PASS: AgriSenseWorkerDown fired."
} else {
  Write-Host "WARN: AgriSenseWorkerDown did not reach 'firing' within $WaitSeconds seconds."
}

$deadline = (Get-Date).AddSeconds(180)
$finalState = "unknown"
while ((Get-Date) -lt $deadline) {
  $finalState = Get-AlertState "AgriSenseWorkerDown"
  if ($finalState -in @("inactive", "pending")) { break }
  Start-Sleep -Seconds 10
}
# A final transient API stall should not be reported as the alert's state.
$stableDeadline = (Get-Date).AddSeconds(60)
while ($finalState -eq "unknown" -and (Get-Date) -lt $stableDeadline) {
  Start-Sleep -Seconds 5
  $finalState = Get-AlertState "AgriSenseWorkerDown"
}
Write-Host "==> After restore: AgriSenseWorkerDown = $finalState"
