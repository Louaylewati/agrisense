"""Inference API: the contract the Django backend calls.

Contract (see docs/CONTRACT.md):

    predict(image) -> {
        "predicted_class": "Rust",
        "confidence": 0.94,
        "class_id": 2,
        "scores": {"Healthy": 0.03, "Powdery": 0.03, "Rust": 0.94},
        "model_version": "...",
        "arch": "efficientnet_b0",
        "inference_ms": 41.2
    }

The model returns logits; softmax is applied here, exactly once.
"""

from __future__ import annotations

import hashlib
import io
import time
from datetime import datetime, timezone
from functools import lru_cache
from pathlib import Path

import numpy as np
import torch
from PIL import Image, ImageOps

from .config import ARTIFACTS_DIR, IMAGENET_MEAN, IMAGENET_STD
from .utils import resolve_device

CHECKPOINT_NAME = "best_model.pt"
META_NAME = "model_meta.json"


def _default_checkpoint() -> Path:
    return ARTIFACTS_DIR / CHECKPOINT_NAME


def preprocess(image: Image.Image, image_size: int) -> torch.Tensor:
    """PIL image -> normalised CHW float tensor. Mirrors training exactly."""
    if image.mode != "RGB":
        image = image.convert("RGB")
    image = image.resize((image_size, image_size), Image.BILINEAR)
    array = np.asarray(image, dtype=np.float32) / 255.0
    array = (array - np.asarray(IMAGENET_MEAN, dtype=np.float32)) / np.asarray(IMAGENET_STD, dtype=np.float32)
    return torch.from_numpy(np.transpose(array, (2, 0, 1))).unsqueeze(0)


def to_pil(image) -> Image.Image:
    """Accept bytes, a path, a PIL image or a numpy array."""
    if isinstance(image, Image.Image):
        return image
    if isinstance(image, (bytes, bytearray, memoryview)):
        return Image.open(io.BytesIO(bytes(image)))
    if isinstance(image, (str, Path)):
        return Image.open(image)
    if isinstance(image, np.ndarray):
        return Image.fromarray(image.astype("uint8"))
    raise TypeError(f"unsupported image type: {type(image)!r}")


@lru_cache(maxsize=4)
def load_model(checkpoint: str | None = None, device: str = "cpu"):
    """Load and cache the model. Called once per process, not per request."""
    from .models import create_model

    path = Path(checkpoint) if checkpoint else _default_checkpoint()
    if not path.exists():
        raise FileNotFoundError(
            f"no checkpoint at {path}. Train one first:\n"
            "  python scripts/train.py --run-name baseline"
        )

    resolved = resolve_device(device)
    payload = torch.load(path, map_location="cpu", weights_only=False)
    arch = payload["arch"]
    class_names = list(payload["class_names"])

    model = create_model(arch=arch, num_classes=len(class_names), dropout=0.0,
                         unfreeze=payload.get("unfreeze", "last_stage"))
    model.load_state_dict(payload["state_dict"])
    model.eval().to(resolved)

    image_size = int(payload.get("image_size", 128))
    version = payload.get("version") or _derive_version(path)
    meta = {
        "arch": arch,
        "class_names": class_names,
        "image_size": image_size,
        "version": version,
        "trained_at": payload.get("trained_at"),
        "val_accuracy": payload.get("val_accuracy"),
        "epoch": payload.get("epoch"),
    }
    return model, meta, resolved


def _derive_version(path: Path) -> str:
    digest = hashlib.sha256(path.read_bytes()).hexdigest()[:8]
    stamp = datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc).strftime("%Y%m%d")
    return f"{path.stem}-{stamp}-{digest}"


def predict(image, checkpoint: str | None = None, device: str = "cpu") -> dict:
    """Classify one image. This is the function the backend calls."""
    model, meta, resolved = load_model(checkpoint, device)
    pil = ImageOps.exif_transpose(to_pil(image))

    started = time.perf_counter()
    tensor = preprocess(pil, meta["image_size"])
    with torch.no_grad():
        logits = model(tensor.to(resolved))
        probabilities = torch.softmax(logits, dim=1)[0]
    elapsed_ms = (time.perf_counter() - started) * 1000

    scores = {
        name: round(float(probabilities[i]), 4)
        for i, name in enumerate(meta["class_names"])
    }
    best_index = int(probabilities.argmax())
    return {
        "predicted_class": meta["class_names"][best_index],
        "confidence": round(float(probabilities[best_index]), 4),
        "class_id": best_index,
        "scores": scores,
        "model_version": meta["version"],
        "arch": meta["arch"],
        "inference_ms": round(elapsed_ms, 2),
    }


def predict_ensemble(images: list, checkpoints: list[str], device: str = "cpu") -> dict:
    """Average softmax scores across several checkpoints."""
    if len(images) != len(checkpoints):
        raise ValueError("images and checkpoints must be the same length")

    per_image: list[dict] = [predict(img, ckpt, device) for img, ckpt in zip(images, checkpoints)]

    class_names = list(per_image[0]["scores"].keys())
    averaged = {
        name: round(float(np.mean([r["scores"][name] for r in per_image])), 4)
        for name in class_names
    }
    best = max(averaged, key=averaged.get)
    return {
        "predicted_class": best,
        "confidence": averaged[best],
        "class_id": class_names.index(best),
        "scores": averaged,
        "model_version": "+".join(r["model_version"] for r in per_image),
        "arch": per_image[0]["arch"],
        "inference_ms": round(float(np.mean([r["inference_ms"] for r in per_image])), 2),
    }


def warmup(checkpoint: str | None = None, device: str = "cpu") -> dict:
    """Load the model and time one dummy pass, to measure cold-start latency."""
    model, meta, resolved = load_model(checkpoint, device)
    dummy = torch.zeros(1, 3, meta["image_size"], meta["image_size"])
    with torch.no_grad():
        model(dummy.to(resolved))
    started = time.perf_counter()
    with torch.no_grad():
        for _ in range(10):
            model(dummy.to(resolved))
    per_image_ms = (time.perf_counter() - started) * 1000 / 10
    return {
        "loaded": True,
        "arch": meta["arch"],
        "class_names": meta["class_names"],
        "image_size": meta["image_size"],
        "model_version": meta["version"],
        "device": str(resolved),
        "avg_inference_ms": round(per_image_ms, 2),
    }