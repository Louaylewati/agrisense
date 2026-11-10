# Datasets for the scene-aware AgriSense model

The ML pipeline answers two questions for one photo:

1. **Subject** — is this a photo of a **leaf**, **soil**, or **tree**? (`scene` task)
2. **Condition / attributes** — what is the state of that subject?

| Subject | Task | Classes | Used as |
|---|---|---|---|
| leaf | `leaf_condition` | `Healthy`, `Powdery`, `Rust` | primary condition |
| soil | `soil_moisture` | `Dry`, `Moderate`, `Wet` | primary condition |
| soil | `soil_type` | `Alluvial`, `Black`, `Clay`, `Red` | extra attribute |
| tree | `tree_health` | `Healthy`, `Damaged` | primary condition |
| tree | `tree_species` | `Mango`, `Kikar`, `Sufaida` | extra attribute |
| stage 1 | `scene` | `leaf`, `soil`, `tree` | routing |

The class order above is the **label id** used by training, checkpoints and
inference. It is defined once in [`src/taxonomy.py`](../src/taxonomy.py).

---

## 1. Dataset summary

| Task | Public source | Size | Raw layout used by the script |
|---|---|---|---|
| leaf | Kaggle [`rashikrahmanpritom/plant-disease-recognition-dataset`](https://www.kaggle.com/datasets/rashikrahmanpritom/plant-disease-recognition-dataset) | ~1.3 GB | `{Train,Validation,Test}/{Healthy,Powdery,Rust}` |
| soil moisture | Kaggle [`shaonmondal/soil-moisture-dacope-khulna-bangladesh`](https://www.kaggle.com/datasets/shaonmondal/soil-moisture-dacope-khulna-bangladesh) (currently a broken/empty upload) | ~4.65 GB | `dataset_split_1mb/{train,val,test}/{dry,moderate,wet}` |
| soil moisture (fallback) | Zenodo [`10.5281/zenodo.19200797`](https://doi.org/10.5281/zenodo.19200797) (SoilWet-5) | ~134 MB | `Processed/{VeryWet,Wet,Moisture,Dry,VeryDry}` |
| soil type | Kaggle [`jhislainematchouath/soil-types-dataset`](https://www.kaggle.com/datasets/jhislainematchouath/soil-types-dataset) | ~209 MB | `Dataset/{Train,test}/<class>` |
| tree species | Kaggle [`muhammadfahadbashir/tree-species-classification-dataset-pakistan`](https://www.kaggle.com/datasets/muhammadfahadbashir/tree-species-classification-dataset-pakistan) | ~2.89 GB | `Tree Species Classification Dataset/{train,val,test}/{kikar,mango,sufaida}` |
| tree health (recommended automatic) | Zenodo [`10.5281/zenodo.13120763`](https://doi.org/10.5281/zenodo.13120763) | ~2.37 GB + 27 KB labels | `rgb_trees.zip` + `labels/health_stat_*.csv` |
| tree health (local) | any folder you provide | your choice | `{train,val,test}/{Healthy,Damaged}` or flat classes |
| tree health (structural damage) | Zenodo [`10.5281/zenodo.17180646`](https://doi.org/10.5281/zenodo.17180646) | 13 MB healthy / 7.3 GB broken | healthy JPG zip + broken-tree zip |
| tree health (aerial forest) | Hugging Face [`Voxel51/Larch_Tree_Damage`](https://huggingface.co/datasets/Voxel51/Larch_Tree_Damage) | 1,536 images | FiftyOne detection dataset |
| tree health (urban drone) | Mendeley [`10.17632/dn8rj26kzm.4`](https://data.mendeley.com/datasets/dn8rj26kzm/4) | 200×200 drone crops | CSV tags |

Kaggle licenses and terms are shown on each dataset page; check them before
redistributing images or trained weights.

### Notes on each source

- **Leaf** — the original dataset. `scripts/get_data.py` keeps the
  `data/{train,val,test}/{class}` layout and runs a duplicate/leakage scan.
- **Soil moisture** — the Kaggle dataset has 4,608 RGB images, 1,536 per class,
  already split 70/15/15 group-wise, but its current Kaggle upload downloads as
  a 404. Use the fallback:
  `--soil-moisture-zenodo` downloads **SoilWet-5** (750 originals × 7
  augmented variants over five wetness levels) and maps
  `VeryWet/Wet → Wet`, `Moisture → Moderate`, `Dry/VeryDry → Dry`. All variants
  of the same original image stay in the same split, so there is no augment
  leakage. Result: 5,250 images (3,682 / 784 / 784).
- **Soil type** — 1,555 images over four classes. The archive only has
  `Train` and `test`, so the setup script carves a **seeded 15 % validation
  split** out of `Train` (seed 42). Raw class folders are renamed:
  `Alluvial soil → Alluvial`, `Black Soil → Black`, `Clay soil → Clay`,
  `Red soil → Red`.
- **Tree species** — 913 photos of whole trees in Pakistan, already split into
  `train`/`val`/`test`, classes `kikar`, `mango`, `sufaida`.
- **Tree health (Zenodo 13120763)** — drone RGB tree images with per-image
  health labels. The script maps the original statuses
  **1 = Asymptomatic → `Healthy`** and **2/3/4 = symptoms → `Damaged`**, then
  creates a seeded train/val/test split. Downloading the RGB archive is
  opt-in because it is ~2.37 GB.
- **Tree health (local)** — use this when you have your own photos or a
  different public dataset. Supported folder names include `healthy`,
  `healthy tree`, `damaged`, `damaged tree`, `broken`, `unhealthy`, `dead`;
  they are normalised to `Healthy` / `Damaged`.
- **Tree health (structural damage)** — Zenodo 17180646 labels cracks and
  broken branches. The small archive only contains 33 healthy JPGs; the broken
  archive is 7.3 GB. This is a good **second** tree-health source, but not
  enough on its own.
- **Larch / Mendeley** — useful alternatives, but they need extra conversion
  (annotations or CSV tags) before they fit the folder layout.

---

## 2. Folder layout after setup

```
apps/ml/data/
├── train/{Healthy,Powdery,Rust}/...          # existing leaf dataset
├── val/...
├── test/...
├── soil/
│   ├── moisture/{train,val,test}/{Dry,Moderate,Wet}/...
│   └── type/{train,val,test}/{Alluvial,Black,Clay,Red}/...
├── tree/
│   ├── health/{train,val,test}/{Healthy,Damaged}/...
│   └── species/{train,val,test}/{Mango,Kikar,Sufaida}/...
└── scene/                                    # generated, never edited by hand
    ├── train/{leaf,soil,tree}/...
    ├── val/{leaf,soil,tree}/...
    ├── test/{leaf,soil,tree}/...
    └── manifest.json
```

`data/` is git-ignored. The scene folder is built from the task folders with
hard links, so it uses almost no extra disk space.

---

## 3. Setup commands

Run everything from `apps/ml` (the virtualenv is assumed to be active, or use
`.\venv\Scripts\python.exe` instead of `python`).

### 3.1 Leaf dataset (only if `data/train` is missing)

```powershell
python scripts/get_data.py
```

### 3.2 Soil and tree attribute datasets

```powershell
# download and normalise all three Kaggle datasets (~7.8 GB compressed)
python scripts/get_extra_data.py --only soil-moisture,soil-type,tree-species

# or pick only what you need
python scripts/get_extra_data.py --only soil-moisture
python scripts/get_extra_data.py --only soil-type,tree-species
```

Kaggle credentials are the same as for `scripts/get_data.py`; the script prints
the exact location if they are missing.

If the Kaggle soil-moisture dataset fails with a 404 (its current upload is
empty), use the SoilWet-5 fallback:

```powershell
python scripts/get_extra_data.py --only soil-moisture --soil-moisture-zenodo
```

### 3.3 Tree health

Recommended automatic path:

```powershell
python scripts/get_extra_data.py --only tree-health --tree-health-zenodo
```

This downloads the ~2.37 GB RGB archive and the 27 KB labels archive, extracts
the images, maps the labels to `Healthy`/`Damaged`, and writes a seeded split.
Use `--max-per-class 500` if you want a smaller, faster training set (the
download is still the full archive).

Local folder path:

```powershell
# expected: D:\data\tree_health\train\Healthy\..., train\Damaged\...
# or flat:   D:\data\tree_health\Healthy\..., Damaged\...
python scripts/get_extra_data.py --only tree-health --tree-health-src D:\data\tree_health
```

If your folder has a different class spelling, add it to `TREE_HEALTH_MAP` in
`scripts/get_extra_data.py` (for example `"diseased": "Damaged"`).

### 3.4 Quick / low-disk mode

Every downloader accepts `--max-per-class N`. Useful for a smoke test or a
CPU-only training run:

```powershell
python scripts/get_extra_data.py --only soil-type,tree-species --max-per-class 150
python scripts/get_extra_data.py --only tree-health --tree-health-zenodo --max-per-class 200
```

Raw archives are deleted after normalisation unless you pass `--keep-raw`.
Use `--force` to rebuild an already-populated task folder.

### 3.5 Build the scene dataset

```powershell
python scripts/build_scene_data.py
# rebuild after adding a new task dataset
python scripts/build_scene_data.py --force
```

The builder combines every available source:

- `leaf` ← existing `data/{split}/{Healthy,Powdery,Rust}`
- `soil` ← `data/soil/moisture/{split}/*` and `data/soil/type/{split}/*`
- `tree` ← `data/tree/health/{split}/*` and `data/tree/species/{split}/*`

It hard-links files by default; `--copy` is available for volumes that do not
support hard links. `--max-per-class N` caps each source class. The generated
`data/scene/manifest.json` records counts and source tags.

---

## 4. Train every branch

Each task is an independent classifier. Train them in this order (scene first,
then the attributes you have data for):

```powershell
# stage 1: leaf / soil / tree
python -m src.train --task scene --promote

# stage 2: attributes
python -m src.train --task leaf_condition --promote
python -m src.train --task soil_moisture --promote
python -m src.train --task soil_type --promote
python -m src.train --task tree_health --promote
python -m src.train --task tree_species --promote
```

`--promote` copies the best checkpoint to the task's filename in
`artifacts/`:

| Task | Promoted checkpoint |
|---|---|
| `scene` | `artifacts/scene_best.pt` |
| `leaf_condition` | `artifacts/best_model.pt` (backwards compatible) |
| `soil_moisture` | `artifacts/soil_moisture_best.pt` |
| `soil_type` | `artifacts/soil_type_best.pt` |
| `tree_health` | `artifacts/tree_health_best.pt` |
| `tree_species` | `artifacts/tree_species_best.pt` |

Use `--promote-to PATH` to write a checkpoint somewhere else, or `--data-root`
to train on a dataset outside `apps/ml/data`.

Once the checkpoints exist:

```python
from predict_api import predict_hierarchical

result = predict_hierarchical("photo.jpg")
print(result["subject"])              # leaf / soil / tree
print(result["condition"])            # the primary condition
print(result["attributes"])           # soil moisture + type, tree health + species, ...
```

The leaf-only API still works and still uses `artifacts/best_model.pt`:

```python
from predict_api import predict
predict("leaf.jpg")
```

---

## 5. Custom datasets

Any image folder that follows the split/class layout can be used:

```
my_dataset/
├── train/<class>/...
├── val/<class>/...
└── test/<class>/...
```

Train it with an explicit task and data root:

```powershell
python -m src.train --task soil_type --data-root D:\data\my_soil --classes Alluvial,Black,Clay,Red --promote
```

The `--classes` order is the label order. Keep it consistent between training
and inference; the checkpoint stores the exact order it was trained with.

For the scene model, the subject folders must be named `leaf`, `soil`, `tree`
(lowercase). For the attribute models, class names are free-form, but keeping
the taxonomy names makes the report and API easier to read.

---

## 6. Common pitfalls

- **Do not mix sources with different meanings into one task.** For example,
  `soil_type` and `soil_moisture` are separate heads on purpose.
- **Validation must not leak.** The soil-type archive has no validation split,
  so the setup script creates one with seed 42. Do not copy test images into
  train.
- **Domain shift.** Leaf photos are close-ups, soil moisture photos are field
  surfaces, tree species photos are whole trees, and tree-health drone images
  are aerial. The scene model learns from all of them, but a photo from a very
  different camera will be less reliable.
- **Class balance.** Moisture is balanced (1,536 per class); soil type and tree
  species are smaller. Check `data/scene/manifest.json` and the training log
  before trusting a metric.
- **Licenses.** Kaggle and Zenodo datasets have their own terms. This repository
  only downloads them; it does not redistribute the images.
- **Disk.** The full automatic setup is roughly 8 GB of downloads plus the
  extracted data. `--max-per-class` and `--keep-raw` control the trade-off.

---

## 7. Source links

- Leaf disease: <https://www.kaggle.com/datasets/rashikrahmanpritom/plant-disease-recognition-dataset>
- Soil moisture: <https://www.kaggle.com/datasets/shaonmondal/soil-moisture-dacope-khulna-bangladesh>
- Soil moisture fallback (SoilWet-5): <https://doi.org/10.5281/zenodo.19200797>
- Soil types: <https://www.kaggle.com/datasets/jhislainematchouath/soil-types-dataset>
- Tree species (Pakistan): <https://www.kaggle.com/datasets/muhammadfahadbashir/tree-species-classification-dataset-pakistan>
- Tree health RGB + labels: <https://doi.org/10.5281/zenodo.13120763>
- Tree health structural damage: <https://doi.org/10.5281/zenodo.17180646>
- Forest damages (larch): <https://huggingface.co/datasets/Voxel51/Larch_Tree_Damage>
- Deep Green Diagnostics: <https://data.mendeley.com/datasets/dn8rj26kzm/4>
