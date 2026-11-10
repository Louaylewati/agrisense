# Reference training run

These are the metrics from the completed hierarchy run on `feature/ml`. They
document what the promoted checkpoints in `artifacts/` were trained from; the
datasets and checkpoints themselves are git-ignored, so re-run the commands
below to reproduce them.

## Recipe

| Setting | Value |
|---|---|
| Architecture | `efficientnet_b0` (ImageNet weights) |
| Input size | 128 × 128 |
| Batch size | 32 |
| Unfrozen layers | `last_stage` (batch-norm frozen) |
| Optimiser | AdamW + OneCycleLR, label smoothing 0.05 |
| Max epochs / patience | 15 / 4 |
| Seed | 42 |
| Runtime | CPU only, Intel i5-1135G7 (8 threads) |
| PyTorch | 2.14.1+cpu |
| Device | `cpu` |

Every run used the same classifier head; only the task data directory and the
class list changed.

## Datasets

| Task | Train | Val | Test | Source |
|---|---:|---:|---:|---|
| `scene` | 5,990 | 1,826 | 2,086 | built from the task folders below (`build_scene_data.py --max-per-class 600`) |
| `leaf_condition` | 1,322 | 60 | 150 | original Kaggle leaf dataset (reused model, not retrained) |
| `soil_moisture` | 3,682 | 784 | 784 | SoilWet-5 (Zenodo 19200797) |
| `soil_type` | 1,033 | 182 | 340 | Kaggle `jhislainematchouath/soil-types-dataset` |
| `tree_health` | 3,034 | 662 | 672 | Zenodo 13120763 RGB tree health |
| `tree_species` | 635 | 138 | 140 | Kaggle tree-species dataset (Pakistan) |

Augmented siblings are grouped so no original image crosses train/val/test
(see `seeded_group_split` in `scripts/get_extra_data.py`).

## Test metrics

| Task | Classes | Accuracy | Macro F1 | Kappa | Best epoch | Wall time |
|---|---|---:|---:|---:|---:|---:|
| `scene` | leaf / soil / tree | 1.0000 | 1.0000 | 1.0000 | 5 | 699 s |
| `soil_moisture` | Dry / Moderate / Wet | 1.0000 | 1.0000 | 1.0000 | 2 | 296 s |
| `soil_type` | Alluvial / Black / Clay / Red | 0.9559 | 0.9431 | 0.9393 | 9 | 326 s |
| `tree_health` | Healthy / Damaged | 0.8408 | 0.8104 | 0.6245 | 6 | 325 s |
| `tree_species` | Mango / Kikar / Sufaida | 0.9786 | 0.9788 | 0.9678 | 9 | 80 s |
| `leaf_condition` | Healthy / Powdery / Rust | see below | — | — | — | pre-existing |

`leaf_condition` keeps the original `artifacts/best_model.pt`, which is not
retrained by the hierarchy commands.

### Per-class notes

- **`tree_health`** — Healthy recall is 0.64 vs Damaged recall 0.95. The
  training set is imbalanced (1,950 Damaged / 1,084 Healthy), so the model
  favours the majority class. If healthy-tree recall matters more than overall
  accuracy, retrain with class weights or oversampling of `Healthy`.
- **`soil_moisture`** — perfect test scores come from SoilWet-5's controlled
  captures; each original image has seven augmented siblings and all siblings
  stay in one split, but the lighting/background is still very consistent.
  Expect lower accuracy on arbitrary field photos.
- **`scene`** — the three subjects come from visibly different sources
  (close-up leaves, top-down soil, whole-tree drone/camera shots), so routing
  is easy on this data. Real-world mobile photos may be harder; the scene
  confusion matrix is all diagonal here.
- **`soil_type`** — Alluvial is the weakest class (F1 0.88); it is most often
  confused with Clay (4 cases) and Black (1 case).

## Reproduce

From `apps/ml` (see [`DATASETS.md`](DATASETS.md) for the dataset downloads):

```powershell
# 1. datasets
.\venv\Scripts\python.exe scripts\get_data.py
.\venv\Scripts\python.exe scripts\get_extra_data.py --only soil-moisture --soil-moisture-zenodo
.\venv\Scripts\python.exe scripts\get_extra_data.py --only soil-type,tree-species
.\venv\Scripts\python.exe scripts\get_extra_data.py --only tree-health --tree-health-zenodo

# 2. stage-1 scene split
.\venv\Scripts\python.exe scripts\build_scene_data.py --force --max-per-class 600

# 3. train and promote every checkpoint
.\venv\Scripts\python.exe -m src.train --task soil_moisture --promote --epochs 15 --patience 4
.\venv\Scripts\python.exe -m src.train --task soil_type     --promote --epochs 15 --patience 4
.\venv\Scripts\python.exe -m src.train --task tree_health    --promote --epochs 15 --patience 4
.\venv\Scripts\python.exe -m src.train --task tree_species   --promote --epochs 15 --patience 4
.\venv\Scripts\python.exe -m src.train --task scene          --promote --epochs 15 --patience 4
```

Each run writes full metrics to `outputs/runs/<task>/result.json` and promotes
its best checkpoint to `artifacts/<task>_best.pt`.
