"""Guards against the specific defects the baseline notebook had."""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pytest
import torch
import torch.nn as nn
from PIL import Image

from src.config import CLASSES, LABEL_TO_IDX, TrainConfig
from src.data import LeafDataset, build_transform, collate_fn
from src.evaluate import compute_metrics
from src.models import create_model, describe, split_param_groups


@pytest.fixture(scope="module")
def tiny_dataset(tmp_path_factory) -> Path:
    rng = np.random.default_rng(0)
    root = tmp_path_factory.mktemp("tiny")
    for split, count in (("train", 9), ("val", 6), ("test", 6)):
        for label in CLASSES:
            folder = root / split / label
            folder.mkdir(parents=True, exist_ok=True)
            for index in range(count):
                array = rng.integers(0, 255, (40, 40, 3), dtype=np.uint8)
                Image.fromarray(array).save(folder / f"{label}_{index}.jpg")
    return root


def test_class_ids_are_sorted_and_stable(tiny_dataset):
    dataset = LeafDataset(tiny_dataset / "train", 32, CLASSES, training=False, cache=False)
    assert list(dataset.class_to_idx) == list(CLASSES)
    assert LABEL_TO_IDX == {"Healthy": 0, "Powdery": 1, "Rust": 2}
    assert len(dataset) == 27
    assert dataset.class_counts() == {"Healthy": 9, "Powdery": 9, "Rust": 9}


def test_eval_split_is_deterministic(tiny_dataset):
    dataset = LeafDataset(tiny_dataset / "val", 32, CLASSES, training=False, cache=True)
    first = dataset[0]["image"]
    second = dataset[0]["image"]
    assert torch.equal(first, second), "evaluation transform must not randomise"


def test_train_split_is_augmented(tiny_dataset):
    plain = LeafDataset(tiny_dataset / "train", 32, CLASSES, training=False, cache=False)
    augmented = LeafDataset(tiny_dataset / "train", 32, CLASSES, training=True, cache=False)
    torch.manual_seed(0)
    a = augmented[0]["image"]
    torch.manual_seed(1)
    b = augmented[0]["image"]
    assert not torch.equal(a, b), "training transform should randomise"
    assert plain[0]["image"].shape == a.shape


def test_collate_stacks_tensors(tiny_dataset):
    dataset = LeafDataset(tiny_dataset / "train", 32, CLASSES, training=False, cache=True)
    batch = collate_fn([dataset[i] for i in range(4)])
    assert batch["images"].shape == (4, 3, 32, 32)
    assert batch["labels"].shape == (4,)
    assert batch["labels"].dtype == torch.int64
    assert len(batch["paths"]) == 4


@pytest.mark.parametrize("arch", ["efficientnet_b0", "mobilenet_v2"])
def test_model_outputs_logits_not_probabilities(arch):
    model = create_model(arch, num_classes=len(CLASSES), unfreeze="none")
    model.eval()
    with torch.no_grad():
        logits = model(torch.randn(2, 3, 64, 64))
    assert logits.shape == (2, len(CLASSES))
    assert (logits < 0).any(), "logits must not be pre-softmaxed"


def test_frozen_backbone_keeps_batchnorm_in_eval():
    model = create_model("efficientnet_b0", num_classes=len(CLASSES), unfreeze="none")
    model.train()
    batchnorms = [m for m in model.backbone.modules() if isinstance(m, nn.BatchNorm2d)]
    assert batchnorms, "expected BatchNorm layers in the backbone"
    assert all(not m.training for m in batchnorms), "frozen backbone must keep BN in eval mode"


def test_unfreeze_modes_control_trainable_parameters():
    head_only = create_model("efficientnet_b0", num_classes=3, unfreeze="none")
    last_stage = create_model("efficientnet_b0", num_classes=3, unfreeze="last_stage")
    full = create_model("efficientnet_b0", num_classes=3, unfreeze="all")

    def trainable(model):
        return sum(p.numel() for p in model.parameters() if p.requires_grad)

    assert trainable(head_only) < trainable(last_stage) < trainable(full)
    assert describe(head_only)["freeze_bn"] is True
    assert describe(full)["freeze_bn"] is False


def test_head_and_backbone_params_are_disjoint():
    model = create_model("efficientnet_b0", num_classes=3, unfreeze="last_stage")
    head, backbone = split_param_groups(model)
    head_ids = {id(p) for p in head}
    assert all(id(p) not in head_ids for p in backbone)


def test_transform_output_is_normalised():
    transform = build_transform(64, training=False)
    array = np.full((80, 80, 3), 128, dtype=np.uint8)
    tensor = transform(image=array)["image"]
    assert tensor.shape == (3, 64, 64)
    assert tensor.dtype == torch.float32
    assert abs(float(tensor.mean())) < 1.0, "ImageNet normalisation should centre the tensor"


def test_metrics_reward_correct_predictions():
    class_names = list(CLASSES)
    collected = {
        "y_true": np.array([0, 1, 2, 0, 1, 2]),
        "y_pred": np.array([0, 1, 2, 0, 2, 2]),
        "confidence": np.array([0.9, 0.8, 0.7, 0.6, 0.4, 0.95]),
    }
    metrics = compute_metrics(collected, class_names)
    assert metrics["accuracy"] == pytest.approx(5 / 6, abs=1e-3)
    assert 0.0 < metrics["macro_f1"] <= 1.0
    assert np.asarray(metrics["confusion_matrix"]).shape == (3, 3)
    assert metrics["n_samples"] == 6
    assert set(metrics["per_class"]) == set(class_names)


def test_unknown_class_directory_is_rejected(tmp_path):
    folder = tmp_path / "train" / "Mildew"
    folder.mkdir(parents=True)
    Image.fromarray(np.zeros((10, 10, 3), dtype=np.uint8)).save(folder / "x.jpg")
    with pytest.raises(ValueError, match="unexpected class directory"):
        LeafDataset(tmp_path / "train", 32, CLASSES, training=False, cache=False)


def test_train_config_roundtrips_to_dict():
    cfg = TrainConfig(arch="mobilenet_v2", unfreeze="all", image_size=96)
    payload = cfg.to_dict()
    assert payload["arch"] == "mobilenet_v2"
    assert payload["class_names"] == list(CLASSES)
    assert payload["norm_mean"] == [0.485, 0.456, 0.406]
    assert payload["image_size"] == 96


def test_fold_loaders_are_stratified(tiny_dataset):
    from src.data import build_fold_loaders

    cfg = TrainConfig(image_size=32, batch_size=4)
    total_samples = 9 * 3 + 6 * 3
    seen_indices: list[int] = []

    for fold in range(3):
        loaders = build_fold_loaders(
            cfg, tiny_dataset / "train", tiny_dataset / "val", n_splits=3, fold=fold
        )
        train_ds = loaders["train"].dataset
        val_ds = loaders["val"].dataset

        assert len(train_ds) + len(val_ds) == total_samples
        assert not set(train_ds.indices) & set(val_ds.indices), "train and val must not overlap"
        counts = loaders["counts"]["val_fold"]
        assert set(counts) == set(CLASSES)
        assert max(counts.values()) - min(counts.values()) <= 1, "folds must be stratified"
        seen_indices.extend(val_ds.indices)

        batch = next(iter(loaders["val"]))
        assert batch["images"].shape[1:] == (3, 32, 32)
        assert batch["images"].shape[0] == len(batch["paths"])

    assert sorted(seen_indices) == list(range(total_samples)), \
        "every sample is validated exactly once across folds"