# AgriSense ML - Leaf Disease Classifier

Simple ML pipeline that classifies leaf images into 3 classes: **Healthy**, **Powdery**, **Rust**.

## Structure

```
apps/ml/
  src/
    __init__.py    # shared config + helper functions
    data.py        # load and prepare data
    models.py      # define the model
    train.py       # train and save the model, evaluate a checkpoint
    infer.py       # predict the class of an image
  scripts/
    get_data.py    # download/prepare the dataset
    evaluate.py    # evaluate the trained model
  tests/           # essential tests
  artifacts/       # trained model (best_model.pt)
  data/            # dataset (train/val/test)
```

## Classes
- Healthy (0)
- Powdery (1)
- Rust (2)

## Setup

```powershell
cd apps\ml
.\venv\Scripts\Activate.ps1      # or use .\venv\Scripts\python.exe directly
pip install -r requirements.txt
```

## Run tests

```powershell
.\venv\Scripts\python.exe -m pytest tests -q
```

## Get the data (only if `data/train` is missing)

Needs Kaggle credentials (see `scripts/get_data.py` for details).

```powershell
.\venv\Scripts\python.exe scripts\get_data.py
```

## Train

```powershell
# writes outputs/runs/<run-name>/best.pt, then copies it to artifacts/best_model.pt
.\venv\Scripts\python.exe -m src.train --run-name my_run --epochs 30 --promote
```

Useful flags: `--arch {resnet34,efficientnet_b0,mobilenet_v2}`, `--unfreeze {none,last_stage,all}`,
`--image-size`, `--batch-size`, `--data-root`.

## Evaluate

```powershell
.\venv\Scripts\python.exe scripts\evaluate.py --split test
```

Writes a classification report, confusion matrix, confidence histogram and a
misclassified-samples grid to `outputs/eval_test/`.

## Predict

```python
from src.infer import predict

result = predict("leaf.jpg")          # also accepts bytes or a PIL image
# {
#   "predicted_class": "Rust", "confidence": 0.94, "class_id": 2,
#   "scores": {...}, "model_version": "...", "arch": "efficientnet_b0",
#   "inference_ms": 41.2
# }
```

The backend can also import it from `predict_api.py`:

```python
from predict_api import predict
```

## Model
- EfficientNet-B0 fine-tuned on the Kaggle plant-disease dataset
  (`rashikrahmanpritom/plant-disease-recognition-dataset`).
- Test accuracy ≈ 0.97 on Healthy/Powdery/Rust.
- Saved at `artifacts/best_model.pt` (override with `predict(image, checkpoint=...)`).
