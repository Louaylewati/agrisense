"""One tiny end-to-end run through the task-aware training CLI."""

from __future__ import annotations

from pathlib import Path

import numpy as np
import torch
from PIL import Image

from src.taxonomy import SOIL_MOISTURE_CLASSES


def _write_split(root: Path, split: str, count: int) -> None:
    rng = np.random.default_rng(3)
    for index, label in enumerate(SOIL_MOISTURE_CLASSES):
        folder = root / split / label
        folder.mkdir(parents=True, exist_ok=True)
        for number in range(count):
            array = rng.integers(0, 255, (32, 32, 3), dtype=np.uint8)
            array[:, :, index] = 200
            Image.fromarray(array).save(folder / f"{label}_{number}.jpg")


def test_task_cli_trains_and_promotes_with_metadata(tmp_path, monkeypatch):
    data_root = tmp_path / "soil_moisture"
    _write_split(data_root, "train", 2)
    _write_split(data_root, "val", 2)

    import src.train as train_module

    monkeypatch.setattr(train_module, "OUTPUTS_DIR", tmp_path / "outputs")
    promote = tmp_path / "artifacts" / "soil_moisture_best.pt"

    code = train_module.main([
        "--task", "soil_moisture",
        "--data-root", str(data_root),
        "--arch", "mobilenet_v2",
        "--unfreeze", "none",
        "--image-size", "32",
        "--batch-size", "2",
        "--epochs", "1",
        "--patience", "0",
        "--no-cache",
        "--no-test",
        "--promote-to", str(promote),
        "--quiet",
    ])

    assert code == 0
    assert promote.exists()
    payload = torch.load(promote, map_location="cpu", weights_only=False)
    assert payload["task"] == "soil_moisture"
    assert payload["subject"] == "soil"
    assert payload["class_names"] == list(SOIL_MOISTURE_CLASSES)
    assert payload["image_size"] == 32
