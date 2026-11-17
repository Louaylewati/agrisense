"""Tests for the optional dataset setup helpers."""

from __future__ import annotations

import importlib.util
from pathlib import Path


def _load_extra_data():
    path = Path(__file__).resolve().parents[1] / "scripts" / "get_extra_data.py"
    spec = importlib.util.spec_from_file_location("get_extra_data", path)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def test_zenodo_health_statuses_map_to_healthy_and_damaged(tmp_path):
    module = _load_extra_data()
    images = {}
    for name in ("asymptomatic.jpg", "mild.jpg", "severe.jpg"):
        path = tmp_path / name
        path.write_bytes(b"image")
        images[name] = path

    labels = tmp_path / "labels"
    labels.mkdir()
    (labels / "health_stat_1.csv").write_text(
        "health_status,RGB_string\n1,asymptomatic.jpg\n", encoding="utf-8"
    )
    (labels / "health_stat_2.csv").write_text(
        "health_status,RGB_string\n2,mild.jpg\n", encoding="utf-8"
    )
    (labels / "health_stat_3+4.csv").write_text(
        "health_status,RGB_string\n3,severe.jpg\n4,missing.jpg\n", encoding="utf-8"
    )

    result = module.collect_tree_health_labels(labels, images)

    assert result["Healthy"] == [images["asymptomatic.jpg"]]
    assert set(result["Damaged"]) == {images["mild.jpg"], images["severe.jpg"]}


def test_seeded_split_is_reproducible_and_disjoint(tmp_path):
    module = _load_extra_data()
    files = []
    for index in range(10):
        path = tmp_path / f"x{index}.jpg"
        path.write_bytes(b"image")
        files.append(path)

    first = module.seeded_split({"Healthy": files}, val_ratio=0.2, test_ratio=0.2, seed=42)
    second = module.seeded_split({"Healthy": files}, val_ratio=0.2, test_ratio=0.2, seed=42)

    assert first == second
    train, val, test = first
    assert not (set(train["Healthy"]) & set(val["Healthy"]))
    assert not (set(train["Healthy"]) & set(test["Healthy"]))
    assert not (set(val["Healthy"]) & set(test["Healthy"]))
    assert len(train["Healthy"]) + len(val["Healthy"]) + len(test["Healthy"]) == 10


def test_soilwet5_levels_map_to_three_moisture_classes(tmp_path):
    module = _load_extra_data()
    for folder in ("VeryWet", "Wet", "Moisture", "Dry", "VeryDry"):
        directory = tmp_path / folder
        directory.mkdir()
        (directory / f"{folder}_proc_256x256.JPG").write_bytes(b"image")

    result = module.collect_wetness_classes(tmp_path)

    assert set(result) == {"Dry", "Moderate", "Wet"}
    assert len(result["Wet"]) == 2
    assert len(result["Dry"]) == 2
    assert len(result["Moderate"]) == 1


def test_grouped_split_keeps_augmented_siblings_together(tmp_path):
    module = _load_extra_data()
    files = []
    for index in range(10):
        for suffix in ("", "_flipH", "_rot090"):
            path = tmp_path / f"IMG_{index}_proc_256x256{suffix}.JPG"
            path.write_bytes(b"image")
            files.append(path)

    train, val, test = module.seeded_group_split(
        {"Dry": files}, module._wetness_group, val_ratio=0.2, test_ratio=0.2, seed=42
    )

    def groups(part):
        return {module._wetness_group(path) for path in part["Dry"]}

    assert not (groups(train) & groups(val))
    assert not (groups(train) & groups(test))
    assert not (groups(val) & groups(test))
    assert len(train["Dry"]) + len(val["Dry"]) + len(test["Dry"]) == 30
    assert all(len(groups(part)) > 0 for part in (train, val, test))


def test_zenodo_tree_group_strips_augmentation_prefix():
    module = _load_extra_data()
    assert module._zenodo_tree_group(Path("1_DJI_abc_RGB_0.JPG")) == "DJI_abc_RGB_0"
    assert module._zenodo_tree_group(Path("DJI_abc_RGB_0.JPG")) == "DJI_abc_RGB_0"
