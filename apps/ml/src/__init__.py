"""AgriSense ML pipeline.

Holds the shared configuration (classes, normalisation, paths), the
reproducibility helpers, and re-exports the public API of the submodules.
"""
from __future__ import annotations

import json
import os
import random
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Sequence

import numpy as np
import torch

ROOT = Path(__file__).resolve().parent.parent
DATA_ROOT = ROOT / "data"
ARTIFACTS_DIR = ROOT / "artifacts"
OUTPUTS_DIR = ROOT / "outputs"

CLASSES: tuple[str, ...] = ("Healthy", "Powdery", "Rust")
NUM_CLASSES = len(CLASSES)
LABEL_TO_IDX: dict[str, int] = {name: i for i, name in enumerate(CLASSES)}

IMAGENET_MEAN: tuple[float, float, float] = (0.485, 0.456, 0.406)
IMAGENET_STD: tuple[float, float, float] = (0.229, 0.224, 0.225)

SEED = 42
NUM_THREADS = 4
CACHE_LIMIT_BYTES = 1_500_000_000


@dataclass
class TrainConfig:
    """Everything needed to reproduce one training run."""

    arch: str = "efficientnet_b0"
    unfreeze: str = "last_stage"
    image_size: int = 128
    batch_size: int = 32
    epochs: int = 30
    patience: int = 8
    seed: int = SEED

    lr: float = 1e-3
    backbone_lr: float = 1e-4
    weight_decay: float = 1e-4
    dropout: float = 0.3
    label_smoothing: float = 0.05
    pct_start: float = 0.3
    grad_clip: float = 1.0

    num_workers: int = 0
    use_cache: bool = True
    channels_last: bool = True
    class_names: Sequence[str] = field(default_factory=lambda: list(CLASSES))
    run_name: str = "run"
    # Which task in the hierarchy this run belongs to (see src/taxonomy.py).
    # Both are stored in the checkpoint so inference can route without guessing.
    task: str = ""
    subject: str = ""

    def resolved_classes(self) -> tuple[str, ...]:
        return tuple(self.class_names)

    def num_classes(self) -> int:
        return len(self.resolved_classes())

    def to_dict(self) -> dict:
        data = asdict(self)
        data["class_names"] = list(self.class_names)
        data["norm_mean"] = list(IMAGENET_MEAN)
        data["norm_std"] = list(IMAGENET_STD)
        data["seed_global"] = SEED
        data["num_threads"] = NUM_THREADS
        return data


@dataclass
class Paths:
    """Resolved split directories, tolerant of both real and dummy layouts."""

    root: Path = DATA_ROOT
    train: str = "train"
    val: str = "val"
    test: str = "test"

    def candidate(self, split: str) -> Path:
        return self.root / getattr(self, split)

    def resolve(self, split: str) -> Path:
        for candidate in (self.candidate(split), self.root / "dummy" / getattr(self, split)):
            if candidate.is_dir():
                return candidate
        raise FileNotFoundError(
            f"could not find split '{split}'. Looked in:\n"
            f"  {self.candidate(split)}\n"
            f"  {self.root / 'dummy' / getattr(self, split)}\n"
            "Run scripts/get_data.py to download the dataset."
        )


def default_paths(root: Path | str | None = None) -> Paths:
    return Paths(root=Path(root) if root else DATA_ROOT)


def seed_everything(seed: int) -> None:
    random.seed(seed)
    os.environ["PYTHONHASHSEED"] = str(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    torch.backends.cudnn.deterministic = True
    torch.backends.cudnn.benchmark = False


def configure_runtime(threads: int = NUM_THREADS) -> None:
    torch.set_num_threads(max(1, threads))
    try:
        torch.set_num_interop_threads(1)
    except RuntimeError:
        pass


def resolve_device(prefer: str | torch.device | None = "auto") -> torch.device:
    if isinstance(prefer, torch.device):
        return prefer
    if prefer is None or prefer == "auto":
        return torch.device("cuda" if torch.cuda.is_available() else "cpu")
    return torch.device(prefer)


def count_parameters(model: torch.nn.Module) -> tuple[int, int]:
    total = sum(p.numel() for p in model.parameters())
    trainable = sum(p.numel() for p in model.parameters() if p.requires_grad)
    return total, trainable


def write_json(path: Path, payload: dict) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, indent=2, default=str), encoding="utf-8")
    return path


from .infer import predict, predict_ensemble, warmup  # noqa: E402
from .models import create_model  # noqa: E402
from .hierarchy import (  # noqa: E402
    describe_pipeline,
    predict_hierarchical,
    resolve_task_checkpoint,
)
from .taxonomy import (  # noqa: E402
    LEAF_CLASSES,
    SCENE,
    SOIL_MOISTURE,
    SOIL_MOISTURE_CLASSES,
    SOIL_TYPE,
    SOIL_TYPE_CLASSES,
    SUBJECTS,
    SUBJECT_DISPLAY,
    SUBJECT_LABEL_TO_IDX,
    TASKS,
    TREE_HEALTH,
    TREE_HEALTH_CLASSES,
    TREE_SPECIES,
    TREE_SPECIES_CLASSES,
    TaskSpec,
    task_spec,
    tasks_for_subject,
)

__all__ = [
    "ARTIFACTS_DIR",
    "CACHE_LIMIT_BYTES",
    "CLASSES",
    "DATA_ROOT",
    "IMAGENET_MEAN",
    "IMAGENET_STD",
    "LABEL_TO_IDX",
    "LEAF_CLASSES",
    "NUM_CLASSES",
    "OUTPUTS_DIR",
    "Paths",
    "ROOT",
    "SCENE",
    "SOIL_MOISTURE",
    "SOIL_MOISTURE_CLASSES",
    "SOIL_TYPE",
    "SOIL_TYPE_CLASSES",
    "SUBJECTS",
    "SUBJECT_DISPLAY",
    "SUBJECT_LABEL_TO_IDX",
    "TASKS",
    "TREE_HEALTH",
    "TREE_HEALTH_CLASSES",
    "TREE_SPECIES",
    "TREE_SPECIES_CLASSES",
    "TaskSpec",
    "TrainConfig",
    "configure_runtime",
    "count_parameters",
    "create_model",
    "default_paths",
    "describe_pipeline",
    "predict",
    "predict_ensemble",
    "predict_hierarchical",
    "resolve_device",
    "resolve_task_checkpoint",
    "seed_everything",
    "task_spec",
    "tasks_for_subject",
    "warmup",
    "write_json",
]
