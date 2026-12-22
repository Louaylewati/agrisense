# AgriSense

AgriSense lets a farmer photograph a crop leaf and get a disease diagnosis (Healthy, Powdery,
Rust) from a deep learning model; agronomists check each result on a web dashboard and talk to
the farmer about the case.

It is a Turborepo monorepo with four apps:

| Folder | What it is |
| --- | --- |
| `apps/backend` | Django REST API, the prediction worker, and the data (SQLite locally, PostgreSQL in Docker) |
| `apps/dashboard` | Angular web dashboard for agronomists and admins (farmers can use it too) |
| `apps/mobile` | Flutter app for farmers (Android, iOS, browser) |
| `apps/ml` | PyTorch training and inference; the trained model is `apps/ml/artifacts/best_model.pt` |

`docs/API.md` is the API contract and `report_agrisense/` holds the LaTeX project report.

| Command (from the root) | What it does |
| --- | --- |
| `npm run dev` | Django API, prediction worker and dashboard |
| `npm run dev:all` | The same, plus the Flutter app in the browser (needs `flutter` on your `PATH`) |
| `npm test` | Django, dashboard and Flutter tests |
| `npm run build` | Dashboard and Flutter web builds |
| `docker compose up --build` | The whole web stack in containers |

## Run the whole stack with Docker

```bash
cp .env.example .env   # then replace the secrets
docker compose up --build
```

Open <http://localhost:8080> (set `DASHBOARD_PORT` in `.env` if that port is taken). Compose starts PostgreSQL, the Django API (gunicorn), the prediction
worker, and the dashboard behind nginx (which also serves `/api`, `/admin`, `/media` and
`/static`). The admin account comes from the `ADMIN_*` values in `.env`. For predictions,
the trained `apps/ml/artifacts/best_model.pt` (committed) is mounted read-only into the backend
and the worker. Data lives in the `postgres` and `media` volumes; `docker compose down -v`
deletes it.

**Firebase (mobile sign-in and push).** Add to `.env`:

```dotenv
FIREBASE_PROJECT_ID=agrisense-262ea
# Push notifications only: the service-account key, mounted into the containers
FIREBASE_CREDENTIALS=/run/secrets/firebase-service-account.json
```

Put the key at `secrets/firebase-service-account.json` (git-ignored; see
`apps/mobile/README.md` for where to get it) and copy `docker-compose.override.example.yml` to
`docker-compose.override.yml`, which mounts it. Without the override and key the stack still
starts; push notifications are simply skipped. After changing `.env` or Python dependencies,
rebuild with `docker compose up -d --build backend worker` (migrations run on start).

## First-time setup

Install the JavaScript dependencies from the repository root:

```bash
npm install
```

Prepare the backend venv if it does not already exist:

```bash
cd apps/backend
python3 -m venv venv
./venv/bin/pip install -r requirements-dev.txt   # runtime + test/lint/audit tools
```

Create `apps/backend/.env` with the local Django settings:

```dotenv
SECRET_KEY=replace-with-a-random-secret
DEBUG=True
ALLOWED_HOSTS=localhost,127.0.0.1

# Optional: admin account created on `npm run dev` if it does not exist yet
ADMIN_USERNAME=admin
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=choose-a-password-of-12-or-more-characters

# Optional: demo farmer account, created the same way
FARMER_USERNAME=farmer
FARMER_EMAIL=farmer@example.com
FARMER_PASSWORD=choose-a-password-of-12-or-more-characters

# Optional: demo agronomist account, created the same way
AGRONOMIST_USERNAME=agronomist
AGRONOMIST_EMAIL=agronomist@example.com
AGRONOMIST_PASSWORD=choose-a-password-of-12-or-more-characters

# Optional: mobile app sign-in (Firebase) and push notifications
FIREBASE_PROJECT_ID=agrisense-262ea
FIREBASE_CREDENTIALS=/absolute/path/to/agrisense/secrets/firebase-service-account.json
```

## Run it locally

From the repository root:

```bash
npm run dev
```

Turborepo applies migrations, then starts:

- Django API at <http://localhost:8000>
- The prediction worker (`manage.py db_worker`). Uploads return straight away and the worker runs
  the model; the dashboard updates when the diagnosis is ready.
- Angular dashboard at <http://localhost:4200>. It proxies `/api` and `/media` to Django
  (`apps/dashboard/proxy.conf.json`), so open the dashboard on port 4200, not 8000.

Without `POSTGRES_DB` in the environment the local setup uses SQLite (`apps/backend/db.sqlite3`,
not committed). Set `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_HOST` and
`POSTGRES_PORT` in `apps/backend/.env` to use PostgreSQL instead.

The migrations seed the crops and the three disease classes
the model predicts (Healthy, Powdery, Rust). Regions and extra crops can be added in the Django
admin at <http://localhost:8000/admin/>.

Stop them all with `Ctrl+C`.

## Accounts and roles

Sign-up creates farmer accounts (on the dashboard with a password, in the mobile app through Firebase); an admin promotes accounts to agronomist from the Users page. The admin account comes from the `ADMIN_*`
variables in `apps/backend/.env`, and optional demo farmer and agronomist accounts from the `FARMER_*` and `AGRONOMIST_*` variables:
`npm run dev` runs `manage.py bootstrap_admin`, which creates them the first time and leaves them
alone afterwards (changing `ADMIN_PASSWORD` later does not
reset an existing account). Without those variables the step is skipped. With `DEBUG=True`, the login page shows a card for each
of these accounts; clicking one fills in the form. You can also make an
admin by hand:

```bash
cd apps/backend
./venv/bin/python manage.py createsuperuser
```

| Role | Dashboard pages |
| --- | --- |
| Farmer | New request (photo, crop, region, location), My submissions |
| Agronomist | Dashboard (trends, filters, training-set export), Review queue, submission review, Map, Model performance |
| Admin | Everything an agronomist has, plus Users and Audit log |

A submission moves `submitted → diagnosed → reviewed → closed`. Closed cases appear in the
training-set CSV with their agronomist-verified label.

The model needs a trained checkpoint at `apps/ml/artifacts/best_model.pt` (see
`apps/ml/README.md`). Without one, submissions are still saved with status `submitted`; the worker
retries for a few minutes, and an agronomist can re-run the model from the submission page once
the checkpoint is in place.

## Languages

The dashboard is in English and Arabic (right to left), switched from the navbar or the sign-in
page; the choice is saved in the browser and the page reloads in that language. Strings live in
`apps/dashboard/src/app/i18n/en.ts` and `ar.ts`; the build fails if `ar.ts` is missing a key. Seeded
crop and disease names are translated with the `name.*` keys. Messages that come from the API
(validation errors, disease advice text) are still in English.

## Mobile app (Flutter)

The farmer app lives in `apps/mobile` and talks to the same Django API as the dashboard. It is
for farmers only; agronomists and admins use the dashboard.

- **Sign-in:** Firebase Authentication (email/password or Google, project `agrisense-262ea`).
  The app trades the Firebase ID token for AgriSense tokens at `/api/auth/token/firebase/`;
  Django finds or creates the farmer in its own database, and the app then uses Bearer tokens.
  The dashboard keeps its cookie sign-in, and mobile accounts have no AgriSense password.
- **Push notifications** (Firebase Cloud Messaging) when a photo is received, the diagnosis is
  ready, a case is reviewed, and an agronomist replies. Needs `FIREBASE_CREDENTIALS`.
- **Also:** English, French and Arabic (right to left), light and dark theme, both chosen in
  Settings and remembered; a Conversations inbox with one chat per case.

**In the browser.** `npm run dev:all` starts everything `npm run dev` does plus the app at
<http://localhost:5000> (it needs `flutter` on your `PATH`, which is why plain `npm run dev`
leaves it out). The browser app calls Django from another origin, so allow it once in
`apps/backend/.env`:

```dotenv
CORS_EXTRA_ORIGINS=http://localhost:5000,http://127.0.0.1:5000
```

Firebase is configured for Android only so far, so in the browser the app opens but cannot sign
in yet (see `apps/mobile/README.md`, "In the browser").

`npm run test` and `npm run build` include the app (`flutter test`, `flutter build web`).

**On Android.** With `npm run dev` running, start it on an emulator, which reaches your computer
at `10.0.2.2`:

```bash
cd apps/mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

Against the Docker stack, use the dashboard port instead (`http://10.0.2.2:8080`, or your
`DASHBOARD_PORT`). Add `10.0.2.2` (or your computer's LAN IP, for a physical phone) to
`ALLOWED_HOSTS`. Google sign-in only works for builds signed with a key registered in Firebase.
See `apps/mobile/README.md` for the Firebase details.

## API

The endpoint contract, which the Flutter app needs too, is in [`docs/API.md`](docs/API.md).
The OpenAPI schema is served at <http://localhost:8000/api/schema/>.

## Tests, builds and CI

```bash
npm run build
npm test
```

`npm test` runs the Django test suite (one test per business rule from the project
overview, plus the workflow, stats, audit and permission tests), the Angular Vitest specs and the
Flutter tests. `npm run build` builds the dashboard and the Flutter web app.

The model has its own Python environment and tests; see `apps/ml/README.md` for training,
evaluation and the dataset (`apps/ml/data/` is not committed: download it with
`scripts/get_data.py`).

GitHub Actions (`.github/workflows/ci.yml`) runs on every pull request and on `main`: Ruff,
Bandit, a missing-migrations check, the Django tests on PostgreSQL with coverage (fails under
80%), pip-audit, the dashboard build, tests and `npm audit`, and a Docker image build.

Code-quality checks used for the ISO/IEC 25010 table:

```bash
cd apps/backend
./venv/bin/ruff check .
./venv/bin/bandit -q -r accounts core config -x '*/tests.py,*/migrations/*'
npm audit --omit=dev --prefix ../dashboard
```
