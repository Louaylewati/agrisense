"""Central configuration: every invariant the pipeline shares.

Training and inference both import this module, so image size, normalisation
constants and the label map can never drift apart.
"""

from __future__ import annotations

from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Sequence

ROOT = Path(__file__).resolve().parent.parent
DATA_ROOT = ROOT / "data"
ARTIFACTS_DIR = ROOT / "artifacts"
OUTPUTS_DIR = ROOT / "outputs"
RESULTS_DIR = ROOT / "results"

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
            "Run scripts/get_data.py (real data) or scripts/make_dummy_data.py (synthetic)."
        )


def default_paths(root: Path | str | None = None) -> Paths:
    return Paths(root=Path(root) if root else DATA_ROOT)