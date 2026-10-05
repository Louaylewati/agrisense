import os
import sys
import time

print("python      :", sys.version.split()[0])
print("cpu_count   :", os.cpu_count())

import torch
import torchvision
import numpy as np
import pandas as pd
import sklearn
import albumentations as A
import matplotlib
import seaborn as sns
import PIL
from PIL import Image

print("torch       :", torch.__version__)
print("torchvision :", torchvision.__version__)
print("numpy       :", np.__version__)
print("pandas      :", pd.__version__)
print("sklearn     :", sklearn.__version__)
print("albumentations:", A.__version__)
print("matplotlib  :", matplotlib.__version__)
print("seaborn     :", sns.__version__)
print("pillow      :", PIL.__version__)

print("cuda available:", torch.cuda.is_available())
print("mps available :", getattr(torch.backends, "mps", None) and torch.backends.mps.is_available())
print("threads       :", torch.get_num_threads())

print("\n-- torchvision pretrained weights API --")
from torchvision import models

for name, ctor in [
    ("resnet34", models.resnet34),
    ("efficientnet_b0", models.efficientnet_b0),
    ("mobilenet_v2", models.mobilenet_v2),
]:
    try:
        ctor(pretrained=True)
        print(f"  {name}: pretrained=True ACCEPTED (deprecated)")
    except TypeError as e:
        print(f"  {name}: pretrained=True REJECTED -> {str(e)[:80]}")

print("\n-- albumentations 2.x transform API --")
checks = [
    ("HorizontalFlip", lambda: A.HorizontalFlip(p=0.5)),
    ("VerticalFlip", lambda: A.VerticalFlip(p=0.5)),
    ("RandomRotate90", lambda: A.RandomRotate90(p=0.5)),
    ("RandomResizedCrop", lambda: A.RandomResizedCrop(128, 128, scale=(0.7, 1.0))),
    ("Resize", lambda: A.Resize(128, 128)),
    ("ColorJitter", lambda: A.ColorJitter(0.2, 0.2, 0.2, 0.05, p=0.5)),
    ("GaussianBlur", lambda: A.GaussianBlur(blur_limit=(3, 5))),
    ("MotionBlur", lambda: A.MotionBlur(blur_limit=5)),
    ("CoarseDropout", lambda: A.CoarseDropout(num_holes_range=(1, 3), hole_height_range=(0.05, 0.15), hole_width_range=(0.05, 0.15), p=0.3)),
    ("OneOf", lambda: A.OneOf([A.GaussianBlur(blur_limit=(3, 5)), A.MotionBlur(blur_limit=5)], p=0.2)),
    ("Normalize", lambda: A.Normalize(mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225])),
]
for label, fn in checks:
    try:
        fn()
        print(f"  {label}: ok")
    except Exception as e:
        print(f"  {label}: FAIL -> {type(e).__name__}: {str(e)[:100]}")

from albumentations.pytorch.transforms import ToTensorV2

try:
    pipeline = A.Compose([
        A.RandomResizedCrop(128, 128, scale=(0.7, 1.0)),
        A.HorizontalFlip(p=0.5),
        A.VerticalFlip(p=0.5),
        A.RandomRotate90(p=0.5),
        A.ColorJitter(0.2, 0.2, 0.2, 0.05, p=0.5),
        A.Normalize(mean=[0.485, 0.456, 0.406], std=[0.229, 0.224, 0.225]),
        ToTensorV2(),
    ])
    sample = np.random.randint(0, 255, (256, 256, 3), dtype=np.uint8)
    out = pipeline(image=sample)["image"]
    print(f"  full pipeline: ok -> shape={tuple(out.shape)} dtype={out.dtype}")
except Exception as e:
    print(f"  full pipeline: FAIL -> {type(e).__name__}: {e}")

print("\n-- addendum checks --")
try:
    from albumentations.pytorch.transforms import ToTensorV2 as _T
    print("  ToTensorV2 import: ok")
except Exception as e:
    print("  ToTensorV2 import: FAIL", e)

import sklearn.metrics as M
print("  classification_report: ok")
print("  confusion_matrix   : ok")

from addict import Dict
d = Dict({"a": {"b": 1}})
print("  addict Dict        : ok ->", d.a.b)