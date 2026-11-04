# AgriSense

**An AI-powered crop health monitoring and advisory platform.**

AgriSense lets a farmer photograph a symptomatic leaf, receive an AI-assisted
diagnosis with a confidence score and treatment advisory, and escalate the case
to an agronomist when needed. Agronomists get a shared backend and a web
dashboard to validate diagnoses, correct mistakes and monitor regional trends.

Final-year Computer Science Engineering capstone project.

---

## Repository status

| Component | Stack | Folder | Status |
|---|---|---|---|
| Leaf disease classifier | PyTorch (EfficientNet-B0) | `apps/ml` | **Done** — 97.3% test accuracy |
| ML inference API | FastAPI | `apps/ml/serve.py` | **Done** |
| Farmer mobile app | Flutter | `apps/mobile` | **Done** — demo-ready |
| Backend REST API | Django REST Framework | `apps/backend` | Planned |
| Agronomist dashboard | Ionic | `apps/dashboard` | Planned |
| Cloud deployment | AWS (S3, RDS, EC2) | `infra/` | Planned |

---

## Architecture

```
                    ┌──────────────────────┐
   leaf photo ─────►│  Flutter farmer app  │
                    │  camera / gallery    │
                    │  offline-first queue │
                    └──────────┬───────────┘
                               │ HTTP (multipart)
                    ┌──────────▼───────────┐
                    │  ML inference API    │  apps/ml/serve.py
                    │  FastAPI + PyTorch   │
                    │  best_model.pt       │
                    └──────────┬───────────┘
                               │
                    ┌──────────▼───────────┐
                    │  Django REST API     │  (next phase)
                    │  auth · submissions  │
                    │  corrections · stats │
                    └──────┬────────┬──────┘
                           │        │
                 ┌─────────▼──┐  ┌──▼──────────────┐
                 │ PostgreSQL │  │  S3 image store │
                 │   (RDS)    │  │                 │
                 └────────────┘  └─────────────────┘
                           ▲
                           │ REST
                    ┌──────┴───────────────┐
                    │ Ionic agronomist     │  (next phase)
                    │ dashboard            │
                    └──────────────────────┘
```

The ML service and the mobile app are complete and runnable today. The Django
API and Ionic dashboard are the next phase; the mobile app is written so that
switching from its local demo data layer to the real API is a contained change
(see `apps/mobile/README.md`, section 12).

---

## ML results at a glance

| Metric | Value |
|---|---|
| Model | EfficientNet-B0, ImageNet-pretrained, fine-tuned |
| Classes | Healthy, Powdery mildew, Rust |
| Input | RGB leaf image, resized to 128×128 |
| Test accuracy | **0.9733** |
| Macro F1 | **0.9733** |
| Cohen's kappa | 0.96 |
| Test set | 150 images |
| Inference | CPU, sub-second |

Full dataset, training, evaluation and model-card documentation:
**[`apps/ml/README.md`](apps/ml/README.md)**

---

## Quick start

### 1. Start the ML inference API

```powershell
cd apps/ml
.\venv\Scripts\python.exe -m uvicorn serve:app --host 0.0.0.0 --port 8000
```

Health check: <http://127.0.0.1:8000/health>

> No virtual environment yet? See `apps/ml/README.md` §5 for installation.

### 2. Run the Flutter farmer app

```powershell
cd apps/mobile
flutter pub get
flutter run
```

- Android emulator: works out of the box (`10.0.2.2:8000`).
- Physical phone: `flutter run --dart-define=ML_ENDPOINT=http://<your-lan-ip>:8000`.
- Without the ML service: the app still works; submissions are queued for expert
  review instead of receiving an AI result.

Demo account: `demo@agrisense.app` / `demo1234` (also available via
**Try the demo account**).

### 3. Demo flow (oral defence)

1. Sign in or create an account.
2. Tap **Check a sick crop**.
3. Take or choose a leaf photo, select crop and region, add symptoms.
4. Submit: the real EfficientNet-B0 model returns a class, confidence and
   probabilities; a curated advisory is shown.
5. Open **Request history**, filter by status, reopen the case.
6. Open **Chat with expert** to discuss the case.
7. Open the hamburger menu to show navigation and the profile page.

If the ML service is stopped, step 4 becomes **“Queued for expert review”** —
demonstrating the graceful offline behaviour rather than a fabricated result.

---

## Repository layout

```
agrisense/
├── README.md                 # this file
├── apps/
│   ├── ml/                   # PyTorch pipeline, evaluation, Streamlit demo, FastAPI API
│   │   ├── src/              # data, model, train, eval, infer, utils
│   │   ├── scripts/          # dataset download / preparation
│   │   ├── tests/            # 22 pytest tests
│   │   ├── app.py            # Streamlit demo
│   │   ├── serve.py          # FastAPI /health + /predict
│   │   └── artifacts/        # best_model.pt + model_meta.json (git-ignored)
│   └── mobile/               # Flutter farmer app
│       ├── lib/
│       │   ├── core/         # config, theme, formatters, validators
│       │   ├── models/       # user, request, diagnosis, message
│       │   ├── services/     # local store, auth, reviews, ML client, API client
│       │   ├── widgets/      # drawer, cards, buttons, states
│       │   └── screens/      # auth, dashboard, review, history, chat, profile
│       ├── test/             # widget + unit tests
│       └── README.md         # full mobile documentation
└── ...
```

---

## Requirements coverage

### Mobile (FR-MOB)

| ID | Requirement | Status |
|---|---|---|
| FR-MOB-1 | Camera/gallery capture, crop and location tagging | Implemented |
| FR-MOB-2 | Offline queue, no submission loss, sync on reconnection | Local-first persistence + automatic AI retry; Django sync hook prepared |
| FR-MOB-3 | Diagnosis, confidence and advisory display | Implemented with the real model |
| FR-MOB-4 | Per-farmer submission history | Implemented with status filters |

### Machine learning (FR-ML)

| ID | Requirement | Status |
|---|---|---|
| FR-ML-1 | Transfer-learned CNN classifier | EfficientNet-B0 |
| FR-ML-2 | Documented accuracy/F1 + confusion matrix | 0.9733 accuracy, macro F1 0.9733 |
| FR-ML-3 | Inference endpoint returning class + confidence | FastAPI `/predict` |
| FR-ML-4 | Log predictions for analysis | Structured prediction records in `outputs/` |

### Still to deliver

- Django REST backend (auth, submissions, corrections, statistics, OpenAPI).
- Ionic agronomist dashboard (review queue, correction workflow, trend charts).
- AWS deployment (S3, RDS, EC2) with CloudWatch monitoring.
- ER diagram, final report, and the extension roadmap.

---

## Design principles

1. **Honest AI.** The app never fabricates a prediction. A failed or skipped
   inference becomes a pending expert-review case.
2. **Separation of concerns.** The Flutter app talks to the model over HTTP; the
   ML pipeline is untouched by the UI.
3. **Local-first.** Submissions and photos survive crashes and connectivity loss.
4. **Human in the loop.** Every AI diagnosis can be confirmed or corrected by an
   agronomist, producing ground truth for future retraining.
5. **Small, explicit dependencies.** No unnecessary packages; the demo runs on a
   phone without a backend.

---

## Documentation

- ML pipeline, model card, inference contract: [`apps/ml/README.md`](apps/ml/README.md)
- Flutter app, screens, configuration, backend migration: [`apps/mobile/README.md`](apps/mobile/README.md)

---

## License

Academic capstone project. Public PlantVillage-derived dataset; see the ML
documentation for attribution and usage notes.
