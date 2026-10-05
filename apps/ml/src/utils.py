"""Reproducibility and CPU runtime tuning."""

from __future__ import annotations

import json
import os
import random
from pathlib import Path

import numpy as np
import torch

from .config import NUM_THREADS


def seed_everything(seed: int) -> None:
    """Seed every RNG that can affect a run."""
    random.seed(seed)
    os.environ["PYTHONHASHSEED"] = str(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)
    torch.backends.cudnn.deterministic = True
    torch.backends.cudnn.benchmark = False


def configure_runtime(threads: int = NUM_THREADS) -> None:
    """Pin torch to the thread count measured as fastest on this machine.

    Oversubscription was measured to be slower than 4 threads here, so the
    default is deliberately not os.cpu_count().
    """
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