"""End-to-end: train one epoch on a tiny set, then check the inference contract."""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pytest
import torch
from PIL import Image

from src.config import CLASSES, TrainConfig
from src.data import build_loaders
from src.infer import predict, preprocess, to_pil
from src.train import train


@pytest.fixture(scope="module")
def dataset_root(tmp_path_factory) -> Path:
    rng = np.random.default_rng(1)
    root = tmp_path_factory.mktemp("e2e")
    for split, count in (("train", 12), ("val", 6), ("test", 6)):
        for class_index, label in enumerate(CLASSES):
            folder = root / split / label
            folder.mkdir(parents=True, exist_ok=True)
            for index in range(count):
                base = np.zeros((48, 48, 3), dtype=np.uint8)
                base[:, :] = (40 + class_index * 60, 120, 60)
                noise = rng.integers(0, 40, (48, 48, 3), dtype=np.uint8)
                Image.fromarray(np.clip(base.astype(int) + noise, 0, 255).astype(np.uint8)).save(
                    folder / f"{label}_{index}.jpg"
                )
    return root


@pytest.fixture(scope="module")
def trained(dataset_root, tmp_path_factory) -> dict:
    cfg = TrainConfig(
        arch="mobilenet_v2",
        unfreeze="none",
        image_size=64,
        batch_size=4,
        epochs=2,
        patience=0,
        use_cache=True,
        run_name="pytest_run",
    )
    loaders = build_loaders(cfg, dataset_root / "train", dataset_root / "val", dataset_root / "test")
    result = train(cfg, loaders["train"], loaders["val"], verbose=False)
    return {"result": result, "cfg": cfg, "checkpoint": Path(result.checkpoint)}


def test_training_produces_finite_losses(trained):
    history = trained["result"].history
    assert len(history) == 2
    for record in history:
        assert np.isfinite(record.train_loss)
        assert np.isfinite(record.val_loss)
        assert 0.0 <= record.train_accuracy <= 1.0
        assert 0.0 <= record.val_accuracy <= 1.0


def test_checkpoint_is_saved_with_metadata(trained):
    checkpoint = trained["checkpoint"]
    assert checkpoint.exists()
    payload = torch.load(checkpoint, map_location="cpu", weights_only=False)
    assert payload["arch"] == "mobilenet_v2"
    assert payload["class_names"] == list(CLASSES)
    assert payload["image_size"] == 64
    assert "state_dict" in payload


def test_infer_returns_contract_keys(trained, monkeypatch):
    monkeypatch.setenv("AGRISENSE_CHECKPOINT", str(trained["checkpoint"]))
    import src.infer as infer

    infer.load_model.cache_clear()

    rng = np.random.default_rng(2)
    image = Image.fromarray(rng.integers(0, 255, (40, 55, 3), dtype=np.uint8))
    result = predict(image, checkpoint=str(trained["checkpoint"]))

    expected = {"predicted_class", "confidence", "class_id", "scores",
                "model_version", "arch", "inference_ms"}
    assert expected <= set(result)
    assert result["predicted_class"] in CLASSES
    assert 0.0 <= result["confidence"] <= 1.0
    assert 0.0 <= result["class_id"] < len(CLASSES)
    assert set(result["scores"]) == set(CLASSES)
    assert abs(sum(result["scores"].values()) - 1.0) < 0.05


def test_infer_accepts_bytes_and_path(trained, dataset_root):
    checkpoint = str(trained["checkpoint"])
    sample = next((dataset_root / "test" / "Rust").glob("*.jpg"))
    raw = sample.read_bytes()

    from_path = predict(str(sample), checkpoint=checkpoint)
    from_bytes = predict(raw, checkpoint=checkpoint)

    assert from_path["predicted_class"] == from_bytes["predicted_class"]
    assert from_path["confidence"] == pytest.approx(from_bytes["confidence"], abs=1e-4)


def test_preprocess_shape_and_range():
    tensor = preprocess(Image.fromarray(np.full((37, 61, 3), 200, dtype=np.uint8)), 64)
    assert tensor.shape == (1, 3, 64, 64)
    assert tensor.dtype == torch.float32
    assert torch.isfinite(tensor).all()


def test_to_pil_rejects_unsupported_types():
    with pytest.raises(TypeError):
        to_pil(12345)


def test_predict_without_checkpoint_raises(monkeypatch, tmp_path):
    import src.infer as infer

    infer.load_model.cache_clear()
    with pytest.raises(FileNotFoundError, match="no checkpoint"):
        predict(Image.new("RGB", (32, 32)), checkpoint=str(tmp_path / "missing.pt"))


def test_predict_ensemble_averages_scores(trained):
    from src.infer import predict_ensemble

    checkpoint = str(trained["checkpoint"])
    image = Image.fromarray(np.zeros((32, 32, 3), dtype=np.uint8))
    result = predict_ensemble([image, image], [checkpoint, checkpoint])

    assert set(result["scores"]) == set(CLASSES)
    assert abs(sum(result["scores"].values()) - 1.0) < 0.05
    assert result["predicted_class"] == predict(image, checkpoint=checkpoint)["predicted_class"]
    assert "+" in result["model_version"]


def test_predict_ensemble_rejects_length_mismatch(trained):
    from src.infer import predict_ensemble

    checkpoint = str(trained["checkpoint"])
    with pytest.raises(ValueError, match="same length"):
        predict_ensemble([Image.new("RGB", (16, 16))], [checkpoint, checkpoint])