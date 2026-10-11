# AgriSense ML - Simple Leaf Disease Classifier

Simple, clean ML module to classify leaf images into 3 classes: Healthy, Powdery, Rust.

## Classes
- Healthy (0)
- Powdery (1)
- Rust (2)

## Structure
- src/data.py - Data loading & preprocessing
- src/models.py - Model definition
- src/train.py - Training logic
- src/infer.py - Prediction API
- src/config.py, utils.py, evaluate.py - Support files
- scripts/ - Train/eval/data utilities
- tests/ - 23 tests
- artifacts/best_model.pt - Trained model

## Quick Start
`powershell
cd apps\ml
.\venv\Scripts\python.exe -m pytest tests -q
.\venv\Scripts\python.exe scripts\smoke_contract.py --json
`

## Backend API
`python
from src.infer import predict
result = predict(image_bytes)
`

## Real Model
- Model: real_effnet-20261006 (EfficientNet-B0)
- Val accuracy: ~98.3%
- Trained on Kaggle dataset (rashikrahmanpritom/plant-disease-recognition-dataset)
- Classes: Healthy/Powdery/Rust (1322/60/150)

All 23 tests pass. API contract preserved for backend compatibility.
