# AgriSense — Machine Learning pipeline

Leaf-disease image classifier for the AgriSense mobile app. This folder is the
ML workstream only; the Django backend (`apps/backend`) and Ionic dashboard
(`apps/dashboard`) belong to a teammate and must not be edited from here.

---

## 1. Quick start (works today, no Kaggle token needed)

```powershell
cd apps\ml
.\venv\Scripts\Activate.ps1

python scripts\make_dummy_data.py                 # synthetic stand-in dataset
python scripts\train.py --run-name demo --arch mobilenet_v2 --unfreeze none --epochs 3
python scripts\promote_model.py --run demo
python scripts\smoke_contract.py
```

Real data drops in with no code change:

```powershell
python scripts\get_data.py                          # needs Kaggle token, see section 3
python scripts\train.py --run-name effnet_b0 --arch efficientnet_b0 --unfreeze last_stage --epochs 30
```

---

## 2. Environment

Verified on: Windows, Python 3.13.3, **CPU-only** (no CUDA device on this machine).

```powershell
python -m venv venv
.\venv\Scripts\Activate.ps1        # if blocked: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu
pip install -r requirements.txt
```

`requirements.txt` pins direct dependencies; `requirements-lock.txt` is the exact
`pip freeze`. Sanity check with `python scripts\check_env.py`.

| package | version | note |
|---|---|---|
| python | 3.13.3 | |
| torch / torchvision | 2.14.1+cpu / 0.29.1+cpu | `pretrained=True` is deprecated — use `weights=` |
| albumentations | **2.0.8** | **2.x API: `RandomResizedCrop(size=(h, w), ...)` needs a tuple** |
| numpy / pandas | 2.5.2 / 3.0.6 | |
| scikit-learn | 1.9.1 | |

ImageNet weights for all three backbones are cached in
`%USERPROFILE%\.cache\torch\hub\checkpoints\`, so training works offline.

---

## 3. Dataset

`rashikrahmanpritom/plant-disease-recognition-dataset` — 3 classes
(`Healthy`, `Powdery`, `Rust`), ~1532 images, published as nested folders
(`Train/Train/...`).

> The onboarding guide suggests PlantVillage (`emmarex/plantdisease`, 38 classes).
> This project deliberately uses the 3-class dataset to match the baseline
> notebook and the published benchmarks. **Do not mix the two.**

```powershell
python scripts\get_data.py
```

Requires Kaggle credentials — the script prints the three supported options if
missing (`KAGGLE_API_TOKEN`, `~/.kaggle/access_token`, `~/.kaggle/kaggle.json`).
It then downloads, flattens `data/{train,val,test}/<class>/`, prints per-class
counts and imbalance, and runs a cross-split md5 duplicate scan that warns on
train/test leakage.

`scripts/make_dummy_data.py` generates a synthetic dataset with an identical
layout so the pipeline can be verified without credentials. Both layouts are
auto-detected by `config.Paths.resolve()`.

---

## 4. Architecture

```
apps/ml/
├── src/                     library code
│   ├── config.py            single source of truth: classes, paths, norm, hyperparams
│   ├── utils.py             seeding + CPU thread/runtime tuning
│   ├── data.py              dataset, augmentation, loaders, stratified k-fold
│   ├── models.py            create_model(), freeze/unfreeze, BN-eval guarantee
│   ├── train.py             train() -> TrainResult, OneCycle, early stopping
│   ├── evaluate.py          metrics, confusion matrix, report figures
│   └── infer.py             predict() — the contract the backend calls
├── scripts/
│   ├── get_data.py          download + normalise + leakage scan
│   ├── make_dummy_data.py   synthetic stand-in dataset
│   ├── check_env.py         environment + API verification
│   ├── bench_cpu.py         backbone / threads / image-size benchmark
│   ├── train.py             CLI: single training run
│   ├── cross_validate.py    CLI: stratified k-fold over train+val
│   ├── evaluate.py          CLI: metrics + figures for a saved checkpoint
│   ├── promote_model.py     copy a run checkpoint to artifacts/best_model.pt
│   └── smoke_contract.py    verify the inference contract end to end
├── tests/                   23 pytest checks
├── docs/CONTRACT.md         ML → Django API contract
├── data/ artifacts/ outputs/ results/    (all gitignored)
```

`config.py` is imported by both `train.py` and `infer.py`, so image size,
normalisation constants and the label map **cannot drift apart** between
training and serving.

---

## 5. Commands

### Train

```powershell
# recommended starting point
python scripts\train.py --run-name effnet_b0_laststage --arch efficientnet_b0 --unfreeze last_stage --epochs 30

# ablation rows for the report table
python scripts\train.py --run-name effnet_b0_frozen  --unfreeze none       --epochs 30
python scripts\train.py --run-name effnet_b0_full    --unfreeze all        --epochs 30
python scripts\train.py --run-name mobilenet_v2_ls   --arch mobilenet_v2  --epochs 30
python scripts\train.py --run-name resnet34_ls       --arch resnet34      --epochs 30

# 128 px for ablations, 160 px for the final model
python scripts\train.py --run-name effnet_160 --image-size 160 --epochs 30
```

Each run writes `outputs/runs/<name>/` with `best.pt`, `config.json`,
`history.json`, `result.json`, `history.png`, `confusion_matrix.png`,
`confusion_matrix_normalised.png`.

### Cross-validate (more reliable than the 60-image val split)

```powershell
python scripts\cross_validate.py --run-name effnet_b0_laststage --folds 5
```

### Evaluate an existing checkpoint

```powershell
python scripts\evaluate.py --run effnet_b0_laststage --split test
python scripts\evaluate.py --checkpoint artifacts/best_model.pt --split val
```

### Serve / hand off

```powershell
python scripts\promote_model.py --run effnet_b0_laststage   # -> artifacts/best_model.pt
python scripts\smoke_contract.py                            # verify the contract
```

From Python (this is what Django calls):

```python
from src.infer import predict
predict(image_bytes)
# {'predicted_class': 'Rust', 'confidence': 0.8724, 'class_id': 2,
#  'scores': {...}, 'model_version': '...', 'arch': 'efficientnet_b0',
#  'inference_ms': 15.7}
```

Full contract: `docs/CONTRACT.md`.

### Tests

```powershell
python -m pytest tests -q        # 23 passed
```

---

## 6. Measured training cost on this machine

`scripts/bench_cpu.py` — batch 32, 1322 images, 42 batches/epoch.
Full fine-tune, 30 epochs, 128 px, `channels_last`, `torch.set_num_threads(4)`:

| backbone | params | s/epoch | 30 epochs | 5-fold CV |
|---|---|---|---|---|
| mobilenet_v2 | 2.2 M | 24.6 | **12.3 min** | 1.0 h |
| efficientnet_b0 | 4.0 M | 38.6 | **19.3 min** | 1.6 h |
| resnet34 | 21.3 M | 68.1 | 34.0 min | 2.8 h |

Frozen linear probe (head only), 30 epochs: mobilenet_v2 3.7 min ·
efficientnet_b0 4.3 min · resnet34 10.6 min.

Image size (efficientnet_b0, 30 epochs): 96 px 13.0 min · 128 px 20.5 ·
160 px 29.9 · 192 px 40.1 · 224 px 54.5

Notes:
- `channels_last` is worth ~30% wall-clock.
- **8 threads is slower than 4** on this machine (oversubscription); the
  measured optimum was 5, so `NUM_THREADS = 4` is set in `config.py`.
- Local CPU training is viable; Colab is a fallback, not a requirement.

---

## 7. Defects fixed relative to the baseline notebook

The Kaggle baseline (`vad13irt/plant-disease-classification`) had these problems.
Each is now covered by a test.

| # | Defect | Fix | Guard |
|---|---|---|---|
| 1 | `Softmax` inside the model, then `CrossEntropyLoss` | head is a bare `nn.Linear`; softmax only in `infer.predict` | `test_model_outputs_logits_not_probabilities` |
| 2 | augmentation applied to validation **and** test | `training=` flag per split; eval transform is deterministic | `test_eval_split_is_deterministic` |
| 3 | class ids from unsorted `os.listdir` | ids from `config.CLASSES`; unknown dirs rejected | `test_class_ids_are_sorted_and_stable` |
| 4 | frozen backbone still updated BatchNorm stats | `LeafClassifier.train()` forces BN to eval when frozen | `test_frozen_backbone_keeps_batchnorm_in_eval` |
| 5 | metrics averaged per batch, not weighted by batch size | weighted by `labels.size(0)` | — |
| 6 | `collate_fn` round-tripped tensors through `.tolist()` | `torch.stack` | `test_collate_stacks_tensors` |
| 7 | no ImageNet normalisation | `A.Normalize` in both transforms, constants in `config` | `test_transform_output_is_normalised` |
| 8 | `torch.cuda.empty_cache()` inside the batch loop | removed | — |
| 9 | `cudnn.deterministic=True` then `benchmark=True` | `deterministic=True, benchmark=False` | — |
| 10 | `pretrained=True` | `weights=..._Weights.IMAGENET1K_V1` | — |
| 11 | no test evaluation, no F1, no confusion matrix | `evaluate.py` + `scripts/evaluate.py` | `test_metrics_reward_correct_predictions` |
| 12 | nothing saved | `best.pt` + `config.json` + `history.json` per run | `test_checkpoint_is_saved_with_metadata` |
| 13 | val split only 60 images | `scripts/cross_validate.py` stratified k-fold | `test_fold_loaders_are_stratified` |
| 14 | `ReduceLROnPlateau` driven by a noisy val loss | `OneCycleLR` | — |

---

## 8. Scope — do not do these

- **No AWS.** No S3, SageMaker, EC2, Lambda, CloudFront, API Gateway, no
  Terraform or Docker for the ML service, no cloud credentials. Deployment here
  is: Python module → teammate's Django → REST → Flutter app.
- **No edits to `apps/backend/` or `apps/dashboard/`.** Do not write Django
  views; deliver `predict()` plus `docs/CONTRACT.md`.
- **Never commit** `data/`, `venv/`, weights, logs, or `kaggle.json`.
- **Do not tune on the test split.** Validation drives every decision; test is
  touched once at the end.
- **No CUDA torch build** — no GPU on this machine.
- **Do not silently switch to PlantVillage** — changes the label map, the API
  contract and the product story. Raise it first.

Weights are shared with the teammate via a drive link; `MODEL_CARD.md` records
where to find them.

---

## 9. Next steps

1. `python scripts/get_data.py` (Kaggle token)
2. EDA in `notebooks/00_eda.ipynb` — class counts, sample grids, dimensions,
   near-duplicate scan
3. Baseline run → ablation table (`scripts/train.py` with different flags)
4. 5-fold CV for the headline number (`scripts/cross_validate.py`)
5. Final test-set evaluation once, with error analysis
6. `MODEL_CARD.md` + share weights with the teammate
7. Confirm `docs/CONTRACT.md` with them, then build `apps/mobile`