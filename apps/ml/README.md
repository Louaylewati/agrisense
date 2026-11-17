# AgriSense ML - Leaf, Soil & Tree Classifier

A small, reproducible **PyTorch** pipeline that looks at a photo, decides whether
it is a **leaf**, **soil** or **tree**, and then predicts the condition of that
subject:

- **leaf** → `Healthy`, `Powdery`, `Rust`
- **soil** → moisture `Dry`, `Moderate`, `Wet` **and** type `Alluvial`, `Black`, `Clay`, `Red`
- **tree** → health `Healthy`, `Damaged` **and** species `Mango`, `Kikar`, `Sufaida`

The original 3-class leaf classifier is still fully supported: `predict()` and
`artifacts/best_model.pt` keep working unchanged. The scene-aware API is
`predict_hierarchical()`, described in [section 15](#15-scene-aware-hierarchy-leaf--soil--tree).

The project is deliberately compact: no notebooks, no framework scaffolding, and
only the files needed to download data, train, evaluate, predict and demo the
model. Every file has a single, clear responsibility.

---

## Table of contents

1. [Overview](#1-overview)
2. [Results at a glance](#2-results-at-a-glance)
3. [Project structure](#3-project-structure)
4. [How the pipeline works](#4-how-the-pipeline-works)
5. [Environment and installation](#5-environment-and-installation)
6. [Demo interface (Streamlit)](#6-demo-interface-streamlit)
7. [Common tasks](#7-common-tasks)
8. [Configuration reference](#8-configuration-reference)
9. [Outputs and artifacts](#9-outputs-and-artifacts)
10. [Dataset](#10-dataset)
11. [Model card](#11-model-card)
12. [Inference API contract](#12-inference-api-contract)
13. [Design decisions and Q&A](#13-design-decisions-and-qa)
14. [Troubleshooting](#14-troubleshooting)
15. [Scene-aware hierarchy (leaf / soil / tree)](#15-scene-aware-hierarchy-leaf--soil--tree)

---

## 1. Overview

| | |
|---|---|
| **Tasks** | Stage 1 subject: `leaf` / `soil` / `tree`. Stage 2: condition + attributes per subject. |
| **Classes** | Leaf: `Healthy` (0), `Powdery` (1), `Rust` (2). Soil: `Dry/Moderate/Wet` + `Alluvial/Black/Clay/Red`. Tree: `Healthy/Damaged` + `Mango/Kikar/Sufaida`. |
| **Model** | EfficientNet-B0, ImageNet-pretrained, fine-tuned; one checkpoint per task |
| **Framework** | PyTorch + torchvision, scikit-learn for metrics |
| **Input** | RGB photo (any size; resized internally to 128×128) |
| **Output** | Subject + primary condition + attribute scores + inference time |
| **Interface** | Python API (`predict`, `predict_hierarchical`), Streamlit demo (`app.py`) |
| **Hardware** | CPU-only (no GPU required) |
| **Reproducibility** | fixed seed (42), config saved per run |

The pipeline is a standard **transfer-learning** workflow: start from an
ImageNet model, freeze the backbone, train a small classification head, then
unfreeze the last block so it adapts to leaves.

---

## 2. Results at a glance

These numbers come from the current shipped leaf checkpoint (`artifacts/best_model.pt`).

| Metric | Value |
|---|---|
| Test accuracy | **0.9733** (146/150) |
| Test macro F1 | 0.9733 |
| Test weighted F1 | 0.9733 |
| Cohen's kappa | 0.9600 |
| Mean prediction confidence (test) | 0.9269 |
| Best validation accuracy | 0.9833 (epoch 9) |

Per-class performance on the test split (50 images per class):

| Class | Precision | Recall | F1 | Support |
|---|---|---|---|---|
| Healthy | 0.96 | 1.00 | 0.98 | 50 |
| Powdery | 0.98 | 0.96 | 0.97 | 50 |
| Rust | 0.98 | 0.96 | 0.97 | 50 |

Confusion matrix (rows = true, columns = predicted):

```
              Healthy  Powdery  Rust
  Healthy        50        0      0
  Powdery         1       48      1
  Rust            1        1     48
```

Reproduce with:

```powershell
.\venv\Scripts\python.exe scripts\evaluate.py --split test
```

---

## 3. Project structure

```
apps/ml/
├── src/                         # the ML pipeline (library code)
│   ├── __init__.py              # shared config, helpers, public API re-exports
│   ├── taxonomy.py              # task registry + class order for every branch
│   ├── hierarchy.py             # scene -> leaf/soil/tree attribute routing
│   ├── data.py                  # dataset, transforms, data loaders
│   ├── models.py                # model factory + freeze/unfreeze logic
│   ├── train.py                 # training loop, metrics, checkpoint load, CLI
│   └── infer.py                 # single-image prediction API
├── scripts/                     # standalone command-line entry points
│   ├── get_data.py              # download + normalise + verify the leaf dataset
│   ├── get_extra_data.py        # soil/tree datasets + scene-ready folders
│   ├── build_scene_data.py      # build data/scene from the task datasets
│   ├── predict.py               # classify one photo from the terminal
│   └── evaluate.py              # evaluate a checkpoint, write figures + metrics
├── docs/
│   ├── DATASETS.md              # dataset links, layouts, licensing notes
│   └── RESULTS.md               # reference run metrics + reproduction commands
├── app.py                       # Streamlit demo interface (uses src.hierarchy)
├── predict_api.py               # tiny backend wrapper around src.infer/hierarchy
├── tests/                       # automated tests (38 cases)
│   ├── conftest.py              # adds the project root to sys.path
│   ├── test_data_and_models.py  # data + model correctness
│   ├── test_train_and_infer.py  # end-to-end train + inference contract
│   ├── test_hierarchy.py        # scene routing + scene dataset builder
│   ├── test_extra_data.py       # dataset setup helpers
│   └── test_task_training.py    # task-aware training CLI
├── artifacts/                   # best_model.pt [committed]; hierarchy checkpoints [git-ignored]
├── data/                        # datasets                       [git-ignored]
├── outputs/                     # training runs + evaluation figures [git-ignored]
├── requirements.txt             # direct dependencies (pinned)
├── requirements-lock.txt        # full `pip freeze` for exact reproduction
├── README.md
└── .gitignore
```

### Purpose of each source file

| File | Responsibility | Key contents |
|---|---|---|
| `src/__init__.py` | Single source of truth for configuration + small utilities. Makes `import src` the public API. | `CLASSES`, `LABEL_TO_IDX`, `IMAGENET_MEAN/STD`, `ROOT`/`DATA_ROOT`/`ARTIFACTS_DIR`/`OUTPUTS_DIR`, `TrainConfig`, `Paths`, `seed_everything`, `configure_runtime`, `resolve_device`, `count_parameters`, `write_json` |
| `src/taxonomy.py` | The label registry for the hierarchy. | `SUBJECTS`, per-task class tuples, `TaskSpec`, `TASKS`, `task_spec`, `tasks_for_subject` |
| `src/hierarchy.py` | Two-stage routing at inference time. | `predict_hierarchical`, `resolve_task_checkpoint`, `describe_pipeline` |
| `src/data.py` | Turn image folders into tensors. | `build_transform`, `LeafDataset`, `collate_fn`, `make_loader`, `build_loaders` |
| `src/models.py` | Build a classifier from a name; control which layers train. | `create_model`, `LeafClassifier`, `ARCHITECTURES`, `split_param_groups`, `describe` |
| `src/train.py` | Train, evaluate and load checkpoints. | `train`, `train_from_directories`, `compute_metrics`, `evaluate_checkpoint`, `load_checkpoint`, CLI `main` |
| `src/infer.py` | Predict on a single image; the contract the backend/demo depend on. | `predict`, `predict_ensemble`, `warmup`, `preprocess`, `to_pil`, `load_model` |
| `scripts/get_data.py` | One-time dataset setup from Kaggle. | download → normalise folders → verify counts → duplicate/leakage scan |
| `scripts/get_extra_data.py` | Download soil/tree datasets. | soil moisture, soil type, tree species, tree health (Zenodo or local) → normalised task folders |
| `scripts/build_scene_data.py` | Build stage-1 data from the task folders. | hard-link/copy into `data/scene/{split}/{leaf,soil,tree}` + manifest |
| `scripts/predict.py` | Classify one photo from the terminal. | auto scene routing, `--subject` override, `--json` output |
| `scripts/evaluate.py` | Offline evaluation with plots. | classification report + confusion matrix (counts + normalised) + confidence histogram + misclassified grid + `metrics_*.json` |
| `app.py` | Interactive demo for a supervisor. | upload → auto/forced subject → condition, attributes, scores, time |
| `predict_api.py` | Keeps the web backend decoupled from ML internals. | `predict`, `predict_hierarchical`, `warmup`, `predict_ensemble` |
| `tests/*` | Guard behaviour against regressions. | 38 test cases (see below) |

---

## 4. How the pipeline works

The data flows in one direction; each stage is a separate module.

```
 raw images                LeafDataset              model                 metrics
 data/{split}/{class}  →   resize/normalise     →   EfficientNet-B0   →   accuracy, F1,
                           + augmentation           + classification       kappa, confusion
                           (train only)             head                   matrix
        ↑                                                ↑                     ↑
  scripts/get_data.py                          src/models.py          src/train.py
                             src/data.py                     src/infer.py → app.py
```

### 4.1 Data (`src/data.py`)

- **`LeafDataset`** scans a split directory (`data/<split>/<class>/...`), builds a
  deterministic `class → index` map from `CLASSES`, and raises a clear error if it
  finds an unexpected class folder.
- **Optional RAM cache**: images are decoded and resized once and kept in memory if
  they fit under a 1.5 GB budget (`CACHE_LIMIT_BYTES`). This makes CPU training
  much faster; if the budget is exceeded, it silently falls back to decoding from
  disk.
- **Transforms** are different for training and evaluation:
  - *Evaluation* is deterministic: resize → ImageNet-normalise → tensor.
  - *Training* adds augmentation: random-resized-crop, horizontal/vertical flips,
    rotations, colour jitter, blur, and coarse dropout. Augmentation only ever runs
    on the training split.
- **`collate_fn`** stacks a batch into `{images, labels, paths}` and keeps the file
  paths so error analysis can show which images failed.

### 4.2 Model (`src/models.py`)

- Three backbones are available, all **ImageNet-pretrained**: `resnet34`,
  `efficientnet_b0` (default), `mobilenet_v2`.
- Each backbone has its final classifier removed and a small trainable head added:
  `Dropout → Linear(features, num_classes)`.
- **Freeze modes** (`unfreeze`):
  - `none` — only the head trains (fast, good for tiny data).
  - `last_stage` — head **and** the last feature block train (first choice; adapts
    leaves without overfitting).
  - `all` — the whole network fine-tunes.
- When the backbone is frozen, its **BatchNorm layers are kept in eval mode** even
  during training, so the pretrained statistics are not disturbed.

### 4.3 Training (`src/train.py`)

- **Loss**: `CrossEntropyLoss` with label smoothing (`0.05`) to soften the effect
  of occasional mislabelled / ambiguous images.
- **Optimizer**: `AdamW` with **two parameter groups** — a larger learning rate for
  the head and a smaller one for the backbone (`lr` / `backbone_lr`).
- **Schedule**: `OneCycleLR` (warm-up then decay) for stable convergence.
- **Extras for CPU speed**: channels-last memory format, gradient clipping.
- **Model selection**: the checkpoint with the best **validation accuracy** is saved
  (`best.pt`); training stops early if validation does not improve for `patience`
  epochs.
- The trainer prints per-epoch loss/accuracy and later a test report.

### 4.4 Evaluation (`src/train.py` + `scripts/evaluate.py`)

`compute_metrics` reports **accuracy**, **macro F1**, **weighted F1**,
**Cohen's kappa**, a **confusion matrix**, **per-class precision/recall/F1/support**
and **mean confidence**. `scripts/evaluate.py` renders these as figures and also
saves a JSON file.

### 4.5 Inference (`src/infer.py`)

`predict()` is the single public entry point. It loads the checkpoint once
(`lru_cache`), applies the exact evaluation preprocessing, and returns a fixed
dictionary (see [section 12](#12-inference-api-contract)).

---

## 5. Environment and installation

Verified on **Windows, Python 3.13.3, CPU-only**.

```powershell
cd apps\ml
.\venv\Scripts\Activate.ps1      # or use .\venv\Scripts\python.exe directly
pip install -r requirements.txt
```

> Install **torch, torchvision** from the CPU wheel index first, otherwise pip may
> pull the large CUDA build:
>
> ```powershell
> pip install torch==2.14.1 torchvision==0.29.1 --index-url https://download.pytorch.org/whl/cpu
> pip install -r requirements.txt
> ```

`requirements.txt` lists direct dependencies; `requirements-lock.txt` is a full
`pip freeze` for byte-for-byte reproduction.

| Package | Role |
|---|---|
| torch, torchvision | model, training, ImageNet weights |
| numpy, pillow | arrays, image IO |
| albumentations | augmentation + normalisation pipeline |
| scikit-learn | metrics (F1, kappa, confusion matrix) |
| matplotlib, seaborn | evaluation figures |
| kaggle | dataset download |
| streamlit | demo interface |
| pytest | tests |

---

## 6. Demo interface (Streamlit)

A small web app to demo the trained models. Upload a photo, click **Predict**,
and see the detected subject (leaf / soil / tree), its primary condition, the
per-attribute labels, inference time and the class scores.

- Uses the real `src.hierarchy.predict_hierarchical` and the promoted
  checkpoints in `artifacts/`.
- **Auto-detect** routes through the scene model. Pick **Leaf**, **Soil** or
  **Tree** in the sidebar to skip stage 1 and use that branch directly.
- Nothing is simulated or hardcoded; missing checkpoints, invalid files and
  errors are handled gracefully.
- Lives in `app.py` and does **not** modify the ML pipeline.

```powershell
cd apps\ml
.\venv\Scripts\python.exe -m streamlit run app.py
```

Then open the URL Streamlit prints (default <http://localhost:8501>) and stop the
server with `Ctrl+C`. If `streamlit` is missing:

```powershell
.\venv\Scripts\python.exe -m pip install streamlit
```

Accepted formats: JPG, JPEG, PNG, BMP, WEBP (max 15 MB).

### Classify one photo from the terminal

No server needed:

```powershell
cd apps\ml
.\venv\Scripts\python.exe scripts\predict.py C:\path\to\photo.jpg
.\venv\Scripts\python.exe scripts\predict.py C:\path\to\photo.jpg --subject soil
.\venv\Scripts\python.exe scripts\predict.py C:\path\to\photo.jpg --json
```

`--subject` skips the scene model; `--json` prints the full result contract.
Equivalent Python:

```python
from predict_api import predict_hierarchical

result = predict_hierarchical("C:/path/to/photo.jpg")
print(result["subject"], result["condition"])
```

---

## 7. Common tasks

### Run the tests

```powershell
.\venv\Scripts\python.exe -m pytest tests -q
```

35 tests. They create tiny synthetic datasets in a temp folder, so they do **not**
touch `data/` or `artifacts/`, and they run without a GPU.

### Get the data (only if `data/train` is missing)

Needs Kaggle credentials (the script prints exactly how to provide them).

```powershell
.\venv\Scripts\python.exe scripts\get_data.py
```

The script downloads the dataset, normalises the folder layout to
`data/{train,val,test}/{Healthy,Powdery,Rust}`, prints the class counts and runs an
**MD5 duplicate scan** to detect train/test leakage.

### Get the soil/tree data and build the scene dataset

```powershell
# all three public Kaggle datasets (~7.8 GB compressed)
.\venv\Scripts\python.exe scripts\get_extra_data.py --only soil-moisture,soil-type,tree-species

# if the Kaggle soil-moisture upload 404s, use the SoilWet-5 fallback (~134 MB)
.\venv\Scripts\python.exe scripts\get_extra_data.py --only soil-moisture --soil-moisture-zenodo

# tree health: Zenodo (~2.37 GB) or a local folder
.\venv\Scripts\python.exe scripts\get_extra_data.py --only tree-health --tree-health-zenodo
.\venv\Scripts\python.exe scripts\get_extra_data.py --only tree-health --tree-health-src D:\data\tree_health

# stage-1 data from whatever is available
.\venv\Scripts\python.exe scripts\build_scene_data.py
```

See [`docs/DATASETS.md`](docs/DATASETS.md) for dataset links, layouts, sizes
and licensing notes.

### Train the hierarchy

```powershell
.\venv\Scripts\python.exe -m src.train --task scene --promote
.\venv\Scripts\python.exe -m src.train --task soil_moisture --promote
.\venv\Scripts\python.exe -m src.train --task soil_type --promote
.\venv\Scripts\python.exe -m src.train --task tree_health --promote
.\venv\Scripts\python.exe -m src.train --task tree_species --promote
```

The original leaf command is unchanged and still promotes to
`artifacts/best_model.pt`.

Reference metrics from the completed run (dataset sizes, accuracy/F1 per task,
per-class notes and reproduction commands) are in
[`docs/RESULTS.md`](docs/RESULTS.md).

### Train

```powershell
# writes outputs/runs/<run-name>/best.pt
.\venv\Scripts\python.exe -m src.train --run-name my_run --epochs 30

# same, and copy the best checkpoint to artifacts/best_model.pt for inference/demo
.\venv\Scripts\python.exe -m src.train --run-name my_run --epochs 30 --promote
```

`--promote` is opt-in on purpose: training never silently overwrites the model used
by `predict()` / the demo.

### Evaluate

```powershell
.\venv\Scripts\python.exe scripts\evaluate.py --split test
# or a specific checkpoint:
.\venv\Scripts\python.exe scripts\evaluate.py --checkpoint artifacts\best_model.pt --split test
```

Writes a classification report to the console and figures + `metrics_test.json` to
`outputs/eval_test/`.

### Predict (Python)

```python
from src.infer import predict

result = predict("leaf.jpg")     # also accepts bytes or a PIL image
print(result["predicted_class"], result["confidence"])
```

---

## 8. Configuration reference

All defaults live in `TrainConfig` (`src/__init__.py`).

| Field | Default | Meaning |
|---|---|---|
| `arch` | `efficientnet_b0` | backbone (`resnet34`, `efficientnet_b0`, `mobilenet_v2`) |
| `unfreeze` | `last_stage` | how much of the backbone trains (`none`, `last_stage`, `all`) |
| `image_size` | `128` | square input resolution |
| `batch_size` | `32` | training batch size |
| `epochs` | `30` | maximum epochs |
| `patience` | `8` | early-stopping patience |
| `seed` | `42` | global random seed |
| `lr` | `1e-3` | head learning rate |
| `backbone_lr` | `1e-4` | backbone learning rate |
| `weight_decay` | `1e-4` | AdamW weight decay |
| `dropout` | `0.3` | dropout before the classifier |
| `label_smoothing` | `0.05` | CrossEntropy label smoothing |
| `pct_start` | `0.3` | OneCycleLR warm-up fraction |
| `grad_clip` | `1.0` | gradient-norm clipping |
| `num_workers` | `0` | DataLoader workers |
| `use_cache` | `True` | cache decoded images in RAM |
| `channels_last` | `True` | channels-last memory format (CPU speed) |
| `task` / `subject` | `""` | hierarchy task metadata stored in the checkpoint |

### CLI flags — `python -m src.train`

| Flag | Default | Notes |
|---|---|---|
| `--task` | leaf | `scene`, `leaf_condition`, `soil_moisture`, `soil_type`, `tree_health`, `tree_species` |
| `--classes` | task classes | comma-separated override, e.g. `Alluvial,Black,Clay,Red` |
| `--data-root` | task folder | root containing `train/val/test` (default: `data/<task>`) |
| `--run-name` | task name | output folder under `outputs/runs/` |
| `--arch` | `efficientnet_b0` | |
| `--unfreeze` | `last_stage` | |
| `--image-size` | `128` | |
| `--batch-size` | `32` | |
| `--epochs` | `30` | |
| `--patience` | `8` | |
| `--seed` | `42` | |
| `--lr` / `--backbone-lr` | `1e-3` / `1e-4` | |
| `--weight-decay` | `1e-4` | |
| `--dropout` | `0.3` | |
| `--num-workers` | `0` | |
| `--device` | `auto` | `auto` picks CUDA if available |
| `--no-cache` | off | decode from disk each epoch |
| `--no-test` | off | skip test evaluation |
| `--promote` | off | copy best checkpoint to the task's artifact filename |
| `--promote-to` | off | copy best checkpoint to an explicit path |
| `--quiet` | off | less logging |

---

## 9. Outputs and artifacts

| Path | Written by | Contents |
|---|---|---|
| `outputs/runs/<run>/best.pt` | training | best checkpoint (weights + metadata) |
| `outputs/runs/<run>/history.json` | training | per-epoch loss/accuracy/lr/time |
| `outputs/runs/<run>/config.json` | training | the full `TrainConfig` used |
| `outputs/runs/<run>/result.json` | training | summary incl. test metrics |
| `artifacts/best_model.pt` | `--promote` | leaf model used by `predict()` / the demo |
| `artifacts/<task>_best.pt` | `--promote --task <task>` | scene/soil/tree checkpoints used by `predict_hierarchical()` |
| `outputs/eval_<split>/metrics_<split>.json` | evaluation | accuracy, F1, kappa, confusion, per-class |
| `outputs/eval_<split>/confusion_matrix_<split>.png` | evaluation | counts |
| `outputs/eval_<split>/confusion_matrix_<split>_normalised.png` | evaluation | row-normalised |
| `outputs/eval_<split>/confidence_<split>.png` | evaluation | confidence vs correctness |
| `outputs/eval_<split>/misclassified_<split>.png` | evaluation | grid of wrong predictions |

**The checkpoint** contains everything needed to rebuild the model with no extra
files: `state_dict`, `arch`, `unfreeze`, `image_size`, `class_names`, `task`,
`subject`, `epoch`, `val_accuracy`. Current shipped leaf checkpoint:
`efficientnet_b0`, `image_size=128`, best `epoch=9`, `val_accuracy=0.9833`,
~15.6 MB.

`data/` and `outputs/` are git-ignored. The one exception to "no binaries in git" is
`artifacts/best_model.pt` (~15.6 MB): it is committed because the backend, the worker and
the Docker stack load it, so a fresh clone can diagnose photos without training first.

---

## 10. Dataset

Source: Kaggle **`rashikrahmanpritom/plant-disease-recognition-dataset`**
(plant-disease images grouped into three classes).

After `scripts/get_data.py`:

| Split | Images | Healthy | Powdery | Rust |
|---|---|---|---|---|
| train | 1322 | 458 | 430 | 434 |
| val | 60 | 20 | 20 | 20 |
| test | 150 | 50 | 50 | 50 |

- Layout: `data/<split>/<class>/<image>`.
- Classes are checked against the expected set; an unexpected folder raises an error.
- The MD5 scan flags any exact duplicate that appears in more than one split (a
  leakage canary).

The soil and tree datasets live in `data/soil/...` and `data/tree/...`; the
scene dataset is derived from all of them. Links, sizes, class mappings and
licensing notes are in [`docs/DATASETS.md`](docs/DATASETS.md).

---

## 11. Model card

| | |
|---|---|
| **Architecture** | EfficientNet-B0 (ImageNet `IMAGENET1K_V1` weights) |
| **Head** | Dropout(0.3) → Linear(1280 → 3) |
| **Parameters** | 4.01 M total, ~1.13 M trainable (`last_stage`) |
| **Input** | RGB, resized to 128×128, ImageNet-normalised |
| **Classes** | Healthy, Powdery, Rust |
| **Training** | AdamW + OneCycleLR, CrossEntropy (label smoothing 0.05) |
| **Epochs** | up to 30, early-stopped at 17 (best epoch 9) in ~9.6 min on CPU |
| **Selection** | best validation accuracy |
| **Test accuracy** | 0.9733 (150 images) |
| **Intended use** | Research/demo on the three trained classes |
| **Limitations** | Only these three classes; not a substitute for agronomist advice; performance on images far from the training distribution is unknown |

---

## 12. Inference API contract

`src.infer.predict(image, checkpoint=None, device="cpu")` accepts a file path,
raw bytes, or a PIL image (EXIF orientation is corrected) and returns:

```python
{
    "predicted_class": "Rust",       # one of CLASSES
    "confidence": 0.993,             # probability of predicted_class
    "class_id": 2,                   # index into CLASSES
    "scores": {"Healthy": 0.001, "Powdery": 0.006, "Rust": 0.993},
    "model_version": "best_model-20261011-7b3b5f9e",
    "arch": "efficientnet_b0",
    "inference_ms": 74.3,
}
```

Also available:

- `predict_ensemble(images, checkpoints)` — averages scores across several models.
- `warmup(checkpoint)` — loads the model and reports average inference time.
- `predict_hierarchical(image, ...)` — scene-aware prediction (see
  [section 15](#15-scene-aware-hierarchy-leaf--soil--tree)).

The web backend imports it through a stable facade so ML internals can change
without touching the API:

```python
from predict_api import predict              # -> from src.infer import predict
from predict_api import predict_hierarchical # -> from src.hierarchy import ...
```

---

## 13. Design decisions and Q&A

Use this section to answer common questions about the project.

**Why transfer learning instead of training from scratch?**
The dataset is small (1322 training images). An ImageNet-pretrained backbone
already knows generic edges/textures, so we only need to adapt it, which trains
fast on CPU and generalises better.

**Why EfficientNet-B0?**
Best accuracy-per-parameter among the available backbones and light enough for CPU
inference (~75 ms/image). `resnet34` and `mobilenet_v2` are kept as alternatives.

**Why freeze the backbone, then unfreeze only the last stage?**
Training all 4 M parameters on ~1300 images overfits. Freezing first and unfreezing
only the last block (`last_stage`) adapts the model to leaf features while keeping
the pretrained early features intact.

**Why 128×128?**
It is a good speed/accuracy trade-off on CPU; the disease patterns are large enough
to survive the downscale.

**Why augmentation?**
Flips, crops, colour jitter, blur and dropout increase the effective diversity of a
small dataset and reduce overfitting. It is applied to the training split only.

**Why label smoothing?**
Leaf images can be ambiguous or slightly mislabelled; smoothing (0.05) prevents the
model from becoming over-confident.

**Why OneCycleLR + AdamW + two learning rates?**
OneCycle warms up then decays for stable convergence; AdamW regularises; the head
trains faster than the pretrained backbone.

**Why early stopping?**
Validation accuracy plateaus early; stopping avoids wasting epochs and overfitting.

**Why macro F1 as well as accuracy?**
Unlike accuracy, macro F1 weights every class equally, so it exposes weak classes
even when class counts are imbalanced.

**Why is the class order fixed?**
`CLASSES = ("Healthy", "Powdery", "Rust")` gives stable label ids (0/1/2) used by
training, the checkpoint and inference — so a predicted `class_id` always means the
same thing everywhere.

**How do you check for data leakage?**
`scripts/get_data.py` hashes every image (MD5) and reports duplicates that appear
across splits.

**Why is the data not in git?**
It is large (~1.3 GB) and reproducible with `scripts/get_data.py`; `.gitignore` excludes
`data/` and `outputs/`. The shipped checkpoint `artifacts/best_model.pt` (~15.6 MB) is
committed so the backend works straight after cloning.

**Why does training not overwrite the demo model automatically?**
Promotion is opt-in (`--promote`) so an experiment cannot silently replace the
model the demo and backend depend on.

---

## 14. Troubleshooting

| Symptom | Fix |
|---|---|
| `streamlit` not found | `.\venv\Scripts\python.exe -m pip install streamlit` |
| `no checkpoint at ...best_model.pt` | train and promote: `python -m src.train --promote` |
| `no scene checkpoint at ...scene_best.pt` | `python -m src.train --task scene --promote`, or pass `subject=` to skip routing |
| `could not find split 'train'` | download data: `python scripts/get_data.py` |
| soil/tree task folder missing | run `scripts/get_extra_data.py` then `scripts/build_scene_data.py` |
| Kaggle 403/401 during download | refresh credentials (see `scripts/get_data.py` header) |
| Model loads CUDA build / huge download | reinstall torch from the CPU wheel index (section 5) |
| Streamlit port in use | `python -m streamlit run app.py --server.port 8502` |
| Out-of-memory / very slow | train with `--image-size 96 --batch-size 16 --no-cache` |

---

## 15. Scene-aware hierarchy (leaf / soil / tree)

### 15.1 Architecture

One photo is routed through two stages:

```
                      ┌──────────────────────────┐
  photo ───────────►  │  scene model             │
                      │  leaf / soil / tree      │
                      └───────┬──────────────────┘
                              │
          ┌───────────────────┼───────────────────┐
          ▼                   ▼                   ▼
   leaf_condition      soil_moisture       tree_health
   Healthy/Powdery/    Dry/Moderate/       Healthy/Damaged
   Rust                Wet
                       soil_type           tree_species
                       Alluvial/Black/     Mango/Kikar/
                       Clay/Red            Sufaida
```

Each box is an independent checkpoint. The leaf box is the original model, so
`artifacts/best_model.pt` and `predict()` continue to work.

The label order is fixed in [`src/taxonomy.py`](src/taxonomy.py):

| Task | Classes (index = label id) | Primary? |
|---|---|---|
| `scene` | `leaf`, `soil`, `tree` | — |
| `leaf_condition` | `Healthy`, `Powdery`, `Rust` | yes |
| `soil_moisture` | `Dry`, `Moderate`, `Wet` | yes |
| `soil_type` | `Alluvial`, `Black`, `Clay`, `Red` | no |
| `tree_health` | `Healthy`, `Damaged` | yes |
| `tree_species` | `Mango`, `Kikar`, `Sufaida` | no |

### 15.2 Data

The leaf dataset uses `data/{split}/{class}`. The new tasks use nested folders:

```
data/soil/moisture/{train,val,test}/{Dry,Moderate,Wet}
data/soil/type/{train,val,test}/{Alluvial,Black,Clay,Red}
data/tree/health/{train,val,test}/{Healthy,Damaged}
data/tree/species/{train,val,test}/{Mango,Kikar,Sufaida}
```

The scene dataset is built automatically from those folders:

```powershell
.\venv\Scripts\python.exe scripts\build_scene_data.py
```

It creates `data/scene/{train,val,test}/{leaf,soil,tree}` using hard links, so it
costs almost no extra disk space. Dataset links, sizes and class mappings are in
[`docs/DATASETS.md`](docs/DATASETS.md).

### 15.3 Training

```powershell
# stage 1
.\venv\Scripts\python.exe -m src.train --task scene --promote

# stage 2
.\venv\Scripts\python.exe -m src.train --task leaf_condition --promote
.\venv\Scripts\python.exe -m src.train --task soil_moisture --promote
.\venv\Scripts\python.exe -m src.train --task soil_type --promote
.\venv\Scripts\python.exe -m src.train --task tree_health --promote
.\venv\Scripts\python.exe -m src.train --task tree_species --promote
```

The default data root is the task folder (`data/soil/moisture`, and so on). Use
`--data-root`, `--classes`, `--promote-to` for custom datasets or output paths.
Every checkpoint stores its `task`, `subject`, `class_names` and `image_size`.

### 15.4 Inference

```python
from predict_api import predict_hierarchical

result = predict_hierarchical("field.jpg")
```

Example output for a soil photo:

```python
{
    "subject": "soil",
    "subject_display": "Soil",
    "subject_confidence": 0.9821,
    "subject_scores": {"leaf": 0.004, "soil": 0.982, "tree": 0.014},
    "condition": "Wet",
    "condition_confidence": 0.9143,
    "condition_task": "soil_moisture",
    "attributes": {
        "soil_moisture": {
            "task": "soil_moisture",
            "title": "Soil moisture",
            "primary": True,
            "label": "Wet",
            "confidence": 0.9143,
            "class_id": 2,
            "scores": {"Dry": 0.02, "Moderate": 0.07, "Wet": 0.91},
            # model_version, arch, inference_ms also included
        },
        "soil_type": {
            "task": "soil_type",
            "title": "Soil type",
            "primary": False,
            "label": "Black",
            "confidence": 0.7712,
            # ...
        },
    },
    "missing_tasks": [],
    "model_version": "scene_best-...-... + soil_moisture_best-...-...",
    "inference_ms": 212.4,
    "scene": { ... raw predict() output for the scene model ... },
}
```

Useful options:

- `subject="leaf"` / `"soil"` / `"tree"` skips the scene model (useful when the
  caller already knows the subject, or when only some checkpoints exist).
- `checkpoints={"soil_moisture": "path/to/model.pt"}` points a task at a custom
  checkpoint without promoting it.
- Missing attribute checkpoints are listed in `missing_tasks` instead of
  crashing; the primary condition comes from the first available primary task.

### 15.5 Backward compatibility and limitations

- `predict()` keeps its exact contract and still defaults to
  `artifacts/best_model.pt`.
- The leaf checkpoint can be trained with the old command
  (`python -m src.train --promote`); it is recorded as `leaf_condition`.
- The hierarchy is only as good as its weakest checkpoint. The scene model
  should be trained on the scene split, and each attribute model needs its own
  images. If a soil checkpoint is missing, soil photos still route correctly but
  `attributes` will be empty and `condition` will be `None`.
- This is a research/demo tool, not a substitute for agronomist advice.

---

## License / attribution

Dataset: Kaggle `rashikrahmanpritom/plant-disease-recognition-dataset`.
Additional soil/tree datasets are listed in [`docs/DATASETS.md`](docs/DATASETS.md).
Model weights derived from torchvision ImageNet checkpoints
(`EfficientNet_B0_Weights.IMAGENET1K_V1`).
