# AgriSense

AgriSense is a Turborepo monorepo with a Django API and an Angular dashboard.

## First-time setup

Install the JavaScript dependencies from the repository root:

```bash
npm install
```

Prepare the backend venv if it does not already exist:

```bash
cd apps/backend
python3 -m venv venv
./venv/bin/pip install -r requirements.txt
```

Create `apps/backend/.env` with the local Django settings:

```dotenv
SECRET_KEY=replace-with-a-random-secret
DEBUG=True
ALLOWED_HOSTS=localhost,127.0.0.1
```

## Run both apps with one command

From the repository root:

```bash
npm run dev
```

Turborepo starts:

- Django API at <http://localhost:8000>
- Angular dashboard at <http://localhost:4200>. It proxies `/api` and `/media` to Django
  (`apps/dashboard/proxy.conf.json`), so open the dashboard on port 4200, not 8000.

The `dev` script applies migrations first. These seed the crops and the three disease classes
the model predicts (Healthy, Powdery, Rust). Regions and extra crops can be added in the Django
admin at <http://localhost:8000/admin/>.

Stop both processes with `Ctrl+C`.

## Accounts and roles

Sign-up offers the farmer and agronomist roles. To make an admin, run:

```bash
cd apps/backend
./venv/bin/python manage.py createsuperuser
```

| Role | Dashboard pages |
| --- | --- |
| Farmer | New request (photo, crop, region, location), My submissions |
| Agronomist | Dashboard (trends, filters, training-set export), Review queue, submission review |
| Admin | Everything an agronomist has, plus Users and Audit log |

A submission moves `submitted → diagnosed → reviewed → closed`. Closed cases appear in the
training-set CSV with their agronomist-verified label.

The model needs a trained checkpoint at `apps/ml/artifacts/best_model.pt` (see
`apps/ml/README.md`). Without one, submissions are still saved with status `submitted`, and an
agronomist can re-run the model from the submission page once the checkpoint is in place.

## API

The endpoint contract, which the Flutter app needs too, is in [`docs/API.md`](docs/API.md).
The OpenAPI schema is served at <http://localhost:8000/api/schema/>.

## Other Turborepo commands

```bash
npm run build
npm test
```

`npm test` runs the Django test suite (one test per business rule from the project
overview, plus the workflow, stats, audit and permission tests) and the Angular Vitest specs.

Code-quality checks used for the ISO/IEC 25010 table:

```bash
cd apps/backend
./venv/bin/ruff check .
./venv/bin/bandit -q -r accounts core config -x '*/tests.py,*/migrations/*'
npm audit --omit=dev --prefix ../dashboard
```
