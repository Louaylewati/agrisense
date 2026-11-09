"""Tests for the scene -> attribute hierarchy and the scene dataset builder."""

from __future__ import annotations

import importlib.util
from pathlib import Path

import pytest

from src import hierarchy, taxonomy
from src.taxonomy import (
    SOIL_MOISTURE_CLASSES,
    SOIL_TYPE_CLASSES,
    SUBJECTS,
    TREE_HEALTH_CLASSES,
    TREE_SPECIES_CLASSES,
    task_spec,
    tasks_for_subject,
)


def test_taxonomy_defines_one_task_per_subject_attribute():
    assert SUBJECTS == ("leaf", "soil", "tree")
    assert task_spec("scene").classes == SUBJECTS
    assert task_spec("soil_moisture").classes == SOIL_MOISTURE_CLASSES
    assert task_spec("soil_type").classes == SOIL_TYPE_CLASSES
    assert task_spec("tree_health").classes == TREE_HEALTH_CLASSES
    assert task_spec("tree_species").classes == TREE_SPECIES_CLASSES

    assert [spec.name for spec in tasks_for_subject("leaf")] == ["leaf_condition"]
    assert [spec.name for spec in tasks_for_subject("soil")] == ["soil_moisture", "soil_type"]
    assert [spec.name for spec in tasks_for_subject("tree")] == ["tree_health", "tree_species"]


def test_unknown_task_and_subject_are_rejected():
    with pytest.raises(KeyError, match="unknown task"):
        taxonomy.task_spec("banana")
    with pytest.raises(ValueError, match="unknown subject"):
        tasks_for_subject("water")


def test_describe_pipeline_covers_every_checkpoint():
    rows = hierarchy.describe_pipeline()
    assert [row["task"] for row in rows][0] == "scene"
    assert {row["task"] for row in rows} == {
        "scene", "leaf_condition", "soil_moisture", "soil_type", "tree_health", "tree_species"
    }
    assert all(row["classes"] for row in rows)


class FakePredictor:
    """Stand-in for ``src.infer.predict`` that answers by checkpoint name."""

    def __init__(self, responses: dict[str, str]) -> None:
        self.responses = responses
        self.calls: list[str] = []

    def __call__(self, image, checkpoint=None, device="cpu"):
        name = Path(checkpoint).stem
        self.calls.append(name)
        label = self.responses[name]
        return {
            "predicted_class": label,
            "confidence": 0.91,
            "class_id": 0,
            "scores": {label: 0.91},
            "model_version": f"{name}-v1",
            "arch": "mobilenet_v2",
            "inference_ms": 1.5,
        }


@pytest.fixture()
def checkpoints(tmp_path):
    paths = {}
    for name in ("scene", "leaf_condition", "soil_moisture", "soil_type"):
        path = tmp_path / f"{name}.pt"
        path.write_bytes(b"not a real checkpoint")
        paths[name] = path
    return paths


def test_predict_hierarchical_routes_scene_to_soil_attributes(monkeypatch, checkpoints):
    fake = FakePredictor({"scene": "soil", "soil_moisture": "Wet", "soil_type": "Black"})
    monkeypatch.setattr(hierarchy, "predict", fake)

    result = hierarchy.predict_hierarchical(
        object(), checkpoints=checkpoints, artifacts_dir=checkpoints["scene"].parent
    )

    assert result["subject"] == "soil"
    assert result["subject_display"] == "Soil"
    assert result["condition"] == "Wet"
    assert result["condition_task"] == "soil_moisture"
    assert set(result["attributes"]) == {"soil_moisture", "soil_type"}
    assert result["attributes"]["soil_type"]["label"] == "Black"
    assert result["missing_tasks"] == []
    assert result["scene"]["predicted_class"] == "soil"
    assert result["inference_ms"] == pytest.approx(4.5)


def test_subject_override_skips_scene_model(monkeypatch, checkpoints):
    fake = FakePredictor({"leaf_condition": "Rust"})
    monkeypatch.setattr(hierarchy, "predict", fake)

    result = hierarchy.predict_hierarchical(
        object(), subject="leaf", checkpoints=checkpoints, artifacts_dir=checkpoints["scene"].parent
    )

    assert result["subject"] == "leaf"
    assert result["condition"] == "Rust"
    assert "scene" not in result
    assert fake.calls == ["leaf_condition"]


def test_missing_attribute_checkpoint_is_reported(monkeypatch, checkpoints):
    fake = FakePredictor({"scene": "soil", "soil_moisture": "Dry"})
    monkeypatch.setattr(hierarchy, "predict", fake)
    checkpoints.pop("soil_type")

    result = hierarchy.predict_hierarchical(
        object(), checkpoints=checkpoints, artifacts_dir=checkpoints["scene"].parent
    )

    assert result["condition"] == "Dry"
    assert result["missing_tasks"] == ["soil_type"]
    assert set(result["attributes"]) == {"soil_moisture"}


def test_missing_scene_checkpoint_explains_how_to_fix(tmp_path):
    with pytest.raises(FileNotFoundError, match="no scene checkpoint"):
        hierarchy.predict_hierarchical(object(), artifacts_dir=tmp_path)


def test_invalid_subject_is_rejected():
    with pytest.raises(ValueError, match="unknown subject"):
        hierarchy.predict_hierarchical(object(), subject="water")


def _load_scene_builder():
    path = Path(__file__).resolve().parents[1] / "scripts" / "build_scene_data.py"
    spec = importlib.util.spec_from_file_location("build_scene_data", path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def test_build_scene_links_each_source_into_the_right_subject(tmp_path):
    builder = _load_scene_builder()
    data_root = tmp_path / "data"

    samples = {
        "train/Healthy/leaf_a.jpg": b"leaf",
        "soil/moisture/train/Dry/dry_a.jpg": b"dry",
        "soil/type/train/Black/black_a.jpg": b"black",
        "tree/species/train/Mango/mango_a.jpg": b"mango",
        "tree/health/train/Damaged/damaged_a.jpg": b"damaged",
    }
    for relative, payload in samples.items():
        path = data_root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(payload)

    scene_root = tmp_path / "scene"
    result = builder.build_scene(data_root=data_root, scene_root=scene_root, force=True, copy=True)

    assert result["counts"]["train"] == {"leaf": 1, "soil": 2, "tree": 2}
    assert len(list((scene_root / "train" / "leaf").iterdir())) == 1
    assert len(list((scene_root / "train" / "soil").iterdir())) == 2
    assert len(list((scene_root / "train" / "tree").iterdir())) == 2
    assert (scene_root / "manifest.json").exists()
    assert (data_root / "soil" / "moisture" / "train" / "Dry" / "dry_a.jpg").read_bytes() == b"dry"


def test_build_scene_refuses_to_overwrite_without_force(tmp_path):
    builder = _load_scene_builder()
    data_root = tmp_path / "data"
    scene_root = tmp_path / "scene"
    (scene_root / "train" / "leaf").mkdir(parents=True)
    (scene_root / "train" / "leaf" / "old.jpg").write_bytes(b"old")

    with pytest.raises(RuntimeError, match="--force"):
        builder.build_scene(data_root=data_root, scene_root=scene_root, force=False)
