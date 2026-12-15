# Installs local DevOps tools on Windows (winget required).
# Run in an elevated PowerShell if prompted by installers.
$ErrorActionPreference = "Stop"

function Has($name) { return [bool](Get-Command $name -ErrorAction SilentlyContinue) }

if (-not (Has winget)) { throw "winget is required. Install App Installer from Microsoft Store." }

if (-not (Has docker)) {
  Write-Host "Installing Docker Desktop..."
  winget install --id Docker.DockerDesktop -e --accept-source-agreements --accept-package-agreements
} else { Write-Host "docker already installed" }

if (-not (Has kubectl)) {
  Write-Host "Installing kubectl..."
  winget install --id Kubernetes.kubectl -e --accept-source-agreements --accept-package-agreements
} else { Write-Host "kubectl already installed" }

if (-not (Has kind)) {
  Write-Host "Installing kind..."
  winget install --id Kubernetes.kind -e --accept-source-agreements --accept-package-agreements
} else { Write-Host "kind already installed" }

if (-not (Has helm)) {
  Write-Host "Installing Helm..."
  winget install --id Helm.Helm -e --accept-source-agreements --accept-package-agreements
} else { Write-Host "helm already installed" }

if (-not (Has minikube)) {
  Write-Host "Installing minikube (optional)..."
  winget install --id Kubernetes.minikube -e --accept-source-agreements --accept-package-agreements
} else { Write-Host "minikube already installed" }

Write-Host "Done. Restart your terminal to refresh PATH."
Write-Host "Then start Docker Desktop and run: ./deploy/scripts/demo-kind.ps1"
