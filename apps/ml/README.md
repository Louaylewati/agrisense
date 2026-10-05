# AgriSense – Machine Learning Pipeline

A production-ready, CPU-first leaf disease classifier for AgriSense. It classifies leaf images into three disease states: **Healthy**, **Powdery mildew**, and **Rust**. The pipeline runs entirely on local hardware, works out-of-the-box with synthetic data, and transitions to the real Kaggle dataset with zero code changes.

The ML module is self-contained and exposes a single inference function (`predict()`) for the Django backend to consume—no image preprocessing or ML logic is expected on the backend side.

---

## 1. Project Summary

- **Problem:** Automated detection of common leaf diseases from RGB images.
- **Classes (fixed & stable):** `Healthy` (0), `Powdery` (1), `Rust` (2). These IDs are contract-stable and must never be re-ordered.
- **Dataset (target):** [`rashikrahmanpritom/plant-disease-recognition-dataset`](https://www.kaggle.com/datasets/rashikrahmanpritom/plant-disease-recognition-dataset) (3 classes). This project does **not** use PlantVillage (38 classes) by design.
- **Approach:** Transfer learning with ImageNet-pretrained backbones (MobileNetV2, EfficientNet-B0, ResNet34), trained with cross-entropy on logits, evaluated with class-balanced metrics.
- **Deployment model:** Python package/module consumed by `apps/backend` (Django). No AWS services, no Docker, no cloud deployment code in this module.
- **Status:** End-to-end verified with synthetic data. **23 unit/integration tests pass**.

---

## 2. System Requirements

- **OS:** Windows 10/11
- **Python:** 3.13.3
- **Hardware:** CPU-only (no CUDA required). 7–8 GB RAM recommended.
- **Dependencies:** [`requirements.txt`](requirements.txt). Locked versions in [`requirements-lock.txt`](requirements-lock.txt).

Optimized for CPU: `torch.set_num_threads(4)`, `channels_last` where applicable. 8 threads showed oversubscription on this machine.

---

## 3. Environment Setup

### 3.1 Create and activate virtual environment

```powershell
cd apps\ml
python -m venv venv
.\venv\Scripts\Activate.ps1
```

If PowerShell script execution is blocked:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

### 3.2 Install PyTorch (CPU-only)

```powershell
pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu
```

### 3.3 Install project dependencies

```powershell
pip install -r requirements.txt
```

### 3.4 Verify environment

```powershell
python scripts\check_env.py
```

Expected: `torch 2.14.1+cpu`, `torchvision 0.29.1+cpu`, `albumentations 2.0.8`, ImageNet weights available/cached.

---

## 4. Data

Pipeline auto-detects layout: prefers `data/{train,val,test}/<class>/`, falls back to `data/dummy/{train,val,test}/<class>/`.

### 4.1 Synthetic data (no internet/auth)

```powershell
python scripts\make_dummy_data.py
```

Default: 360/120/120 (train/val/test), balanced. For verification only.

### 4.2 Real Kaggle dataset

```powershell
python scripts\get_data.py
```

Requires Kaggle credentials (auto-detected): `KAGGLE_API_TOKEN` env var, `~/.kaggle/access_token`, or `~/.kaggle/kaggle.json`. Downloads, flattens nested folders, prints class counts/imbalance, and runs a cross-split perceptual duplicate/leakage scan.

### 4.3 Exploratory Data Analysis

```powershell
python -m jupyter nbconvert --to notebook --execute --inplace notebooks\00_eda.ipynb
```

Or open `notebooks/00_eda.ipynb` interactively. Auto-detects real vs dummy.

---

## 5. Model Architecture

| Backbone | Params (total) | Trainable (last_stage) | Notes |
|---|---|---|---|
| `mobilenet_v2` | ~2.23M | ~0.80M | Fastest, smallest |
| `efficientnet_b0` | ~4.01M | ~1.13M | Best accuracy/compute (recommended) |
| `resnet34` | ~21.29M | ~13.12M | Heavier, slower on CPU |

**Freeze modes (`--unfreeze`):** `none` (head-only), `last_stage` (recommended), `all` (full fine-tune).

**Key design:** raw logits for `CrossEntropyLoss` (softmax only at inference), BN stays in eval when frozen, fixed sorted class IDs, ImageNet normalization in train+eval, train-only augmentation, Albumentations 2.x tuple size.

---

## 6. Training

Recommended:

```powershell
python scripts\train.py --run-name effnet_b0_laststage --arch efficientnet_b0 --unfreeze last_stage --epochs 30
```

Fast sanity:

```powershell
python scripts\train.py --run-name smoke --arch mobilenet_v2 --unfreeze last_stage --epochs 4 --batch-size 16 --image-size 64
```

Per run saves: `best.pt`, `config.json`, `history.json`, `result.json`, `history.png`, `confusion_matrix*.png` under `outputs/runs/<run-name>/`.

---

## 7. Cross-Validation

Stratified k-fold over train+val:

```powershell
python scripts\cross_validate.py --run-name effnet_b0_cv --folds 5 --arch efficientnet_b0 --unfreeze last_stage --epochs 30
```

Summary: `results/<run-name>_cv.json` (mean ± std accuracy/macro-F1).

---

## 8. Evaluation

```powershell
python scripts\evaluate.py --run effnet_b0_laststage --split test
python scripts\evaluate.py --checkpoint artifacts\best_model.pt --split val
```

Outputs metrics, classification report, confusion matrices (raw+normalized) to `outputs/runs/<run>/eval_<split>/`.

---

## 9. Inference API (Backend Integration)

### 9.1 Promote model

```powershell
python scripts\promote_model.py --run effnet_b0_laststage
```

Copies to `artifacts/best_model.pt` (default path for `predict()`).

### 9.2 Verify contract

```powershell
python scripts\smoke_contract.py
python scripts\smoke_contract.py --json
python scripts\smoke_contract.py --checkpoint artifacts\best_model.pt --image path\to\leaf.jpg
```

### 9.3 Usage

```python
from src.infer import predict, warmup, predict_ensemble

# bytes preferred (multipart upload)
result = predict(image_bytes)

# path/PIL/ndarray also accepted
warmup()  # remove cold-start
result = predict_ensemble([img1,img2], [ckpt1,ckpt2])
```

### 9.4 Response

```json
{
  "predicted_class": "Rust",
  "confidence": 0.8724,
  "class_id": 2,
  "scores": {"Healthy":0.0462,"Powdery":0.0814,"Rust":0.8724},
  "model_version": "effnet_b0_laststage-20261005",
  "arch": "efficientnet_b0",
  "inference_ms": 15.71
}
```

**Fields:** `predicted_class`, `confidence` (0–1), `class_id` (0=Healthy,1=Powdery,2=Rust), `scores` (sum~1.0), `model_version`, `arch`, `inference_ms`.  
**Errors:** undecodable → `TypeError`/PIL (treat 422), missing checkpoint → `FileNotFoundError` (500). Model cached per (checkpoint, device).  
**App thresholds (not enforced in ML):** ≥0.70 confident, 0.45–0.70 tentative (ask another photo), <0.45 re-capture/manual.

---

## 10. Testing

```powershell
python -m pytest tests -q  # 23 passed
python -m pytest tests -v
```

Covers data correctness, sorted/stable IDs, train-only aug, eval determinism, logits vs probs, BN freeze, collation, normalization, stratified folds, checkpoint metadata, contract, input parity, ensemble.

---

## 11. Performance (CPU)

| Backbone | Trainable | s/epoch | 30 epochs | 5-fold (30ep/fold) |
|---|---|---|---|---|
| `mobilenet_v2` | 0.80M | ~24.6s | ~12.3 min | ~1.0 h |
| `efficientnet_b0` | 1.13M | ~38.6s | ~19.3 min | ~1.6 h |
| `resnet34` | 13.12M | ~68.1s | ~34.0 min | ~2.8 h |

Head-only (`none`): MNetV2 ~3.7m, EffNetB0 ~4.3m, ResNet34 ~10.6m. Image size 96→224 scales ~13m→~54.5m (EffNetB0, 30ep). Customize with `python scripts\bench_cpu.py`.

---

## 12. Structure

```text
apps/ml/
├── .gitignore, README.md, requirements*.txt
├── data/.gitkeep, docs/CONTRACT.md, notebooks/00_eda.ipynb
├── scripts/{bench_cpu,check_env,cross_validate,evaluate,get_data,make_dummy_data,promote_model,smoke_contract,train}.py
├── src/{__init__,config,data,evaluate,infer,models,train,utils}.py
├── tests/{conftest,test_data_and_models,test_train_and_infer}.py
├── artifacts/, outputs/, results/  (gitignored)
```

---

## 13. Reproducibility & Correctness

Deterministic seeds + cuDNN settings, no train aug in eval, stratified folds, cross-split duplicate scan, weighted metrics (not per-batch), logits-only training, softmax-only inference, BN-eval when frozen, full checkpoint metadata (prevents train/serve drift), Windows-safe defaults (`num_workers=0`).

---

## 14. Scope, Constraints & Non-Goals

**In scope:** local ML, training/eval/inference, contract, tests, docs (CPU-only).  
**Out of scope:** AWS/Terraform/Docker for ML, cloud creds.  
**No edits to:** `apps/backend/`, `apps/dashboard/`.  
**Never commit:** `data/`, `venv/`, `artifacts/`, `outputs/`, `results/`, weights (`*.pt/*.pth/*.ckpt`), `kaggle.json`, tokens, `.env*`, logs, caches.  
**Discipline:** tune on val only; test exactly once at end. Use fixed 3-class map (discuss before switching datasets).

---

## 15. End-to-End Workflow

1. **Setup** (Section 3)
2. **Data**: `python scripts\get_data.py` (real) or `python scripts\make_dummy_data.py` (synthetic); verify EDA
3. **Baseline**: `python scripts\train.py --run-name effnet_b0_laststage --arch efficientnet_b0 --unfreeze last_stage --epochs 30`
4. **Ablations** (optional): unfreeze modes, backbones, image sizes
5. **CV**: `python scripts\cross_validate.py --run-name effnet_b0_cv --folds 5 --arch efficientnet_b0 --unfreeze last_stage --epochs 30`
6. **Final test (once)**: `python scripts\evaluate.py --run <best> --split test`
7. **Promote**: `python scripts\promote_model.py --run <best>` → `artifacts\best_model.pt`
8. **Verify**: `python scripts\smoke_contract.py` (with real field image if available)
9. **Handoff**: share `artifacts\best_model.pt` (weights, not git) + this README + `docs\CONTRACT.md` with backend. Record metrics/model_version in MODEL_CARD if desired.

---

## 16. Quick Reference

```powershell
cd apps\ml; .\venv\Scripts\Activate.ps1
python scripts\make_dummy_data.py
python scripts\train.py --run-name demo --arch mobilenet_v2 --unfreeze none --epochs 3
python scripts\promote_model.py --run demo
python scripts\smoke_contract.py --json
python -m pytest tests -q
```