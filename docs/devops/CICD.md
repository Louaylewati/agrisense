# CI/CD (GitHub Actions)

Workflow: `.github/workflows/ci.yml`

## Triggers

- `push` to `main`
- `pull_request`
- `workflow_dispatch` (manual; optional `deploy=true` input)

## Jobs

### 1. Backend (lint, security, tests)
- Ruff lint
- Bandit security scan
- `manage.py makemigrations --check --dry-run`
- Django tests on PostgreSQL service with coverage (fails under 80% per project config)
- `pip-audit`

### 2. Dashboard (build, tests, audit)
- `npm ci`
- Angular build
- dashboard tests
- `npm audit --omit=dev --audit-level=high`

### 3. Docker images build
- Builds backend and dashboard Docker images with Buildx (no push) to validate Dockerfiles.

### 4. Kubernetes manifests validate
- `python deploy/k8s/validate.py` (offline structural/safety checks)

### 5. Publish images to GHCR (main push, or manual deploy)
- Logs into GHCR using `GITHUB_TOKEN`
- Pushes backend/dashboard images to GHCR with tags:
  - `sha-<commit>`
  - branch tag
  - `latest` (default branch)

### 6. Deploy to Kubernetes (manual/controlled)
- Runs only on `workflow_dispatch` with `deploy=true`
- Uses `environment: production` (recommended GitHub environment protection)
- Requires `KUBECONFIG_B64` secret (base64 kubeconfig)
- Writes `deploy/k8s/overlays/ci/secrets.env` from GitHub Secrets (never committed)
- Creates a GHCR image-pull secret and patches the default ServiceAccount
- Rewrites the CI overlay to the exact `sha-<commit>` tags pushed to GHCR
- Applies `deploy/k8s/overlays/ci`, waits for migrations/rollouts, loads `best_model.pt` into the model PVC, and runs a readiness smoke check

## Required GitHub Secrets / Settings

- `KUBECONFIG_B64` (only for deploy job)
- `SECRET_KEY`, `POSTGRES_PASSWORD`, `ADMIN_PASSWORD` (required for deploy)
- Optional: `ADMIN_USERNAME`, `ADMIN_EMAIL` (default to `admin` / `admin@example.com`)
- Repository/packages permissions allow GHCR push (`GITHUB_TOKEN` with `packages: write`)

## Observed remote run

Commit `e5b0cc3` triggered [run #1](https://github.com/Louaylewati/agrisense/actions/runs/49493157681) on `main`. The workflow parsed and all six jobs were created, but GitHub did not start any runner: the check-run annotation is "The job was not started because your account is locked due to a billing issue." This must be resolved in the GitHub account/billing settings; no workflow change can work around it. Older runs in the repository show the same startup failure.

## Local-safe behavior

- PRs do not publish or deploy.
- Push to main publishes images but does not auto-deploy to a real cluster.
- Deployment is explicit/manual and requires cluster credentials.

## Suggested production extension

- Add environment-specific overlays (`deploy/k8s/overlays/staging`, `prod`)
- Use image digest pinning/SHA tags in overlays
- Add `kubectl diff` / kubeconform / conftest checks
- Add signed images (cosign) and SBOM generation
