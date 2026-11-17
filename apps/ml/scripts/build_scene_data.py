"""Build the stage-1 ``data/scene`` dataset from the task datasets.

The scene model only needs to recognise leaf / soil / tree, so it reuses the
photos already downloaded for the attribute tasks instead of a new dataset:

    data/scene/train/leaf   <- data/train/{Healthy,Powdery,Rust}
    data/scene/train/soil   <- data/soil/moisture/train/* and data/soil/type/train/*
    data/scene/train/tree   <- data/tree/health/train/* and data/tree/species/train/*

Files are hard-linked by default (instant, no extra disk space).  Use
``--copy`` if the target volume does not support hard links.  The script is
safe to re-run with ``--force``: it rebuilds the scene folder from scratch.

Usage (from apps/ml):

    python scripts/build_scene_data.py
    python scripts/build_scene_data.py --force --max-per-class 500
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.taxonomy import (  # noqa: E402
    LEAF_CLASSES,
    SOIL_MOISTURE_CLASSES,
    SOIL_TYPE_CLASSES,
    SUBJECTS,
    TREE_HEALTH_CLASSES,
    TREE_SPECIES_CLASSES,
)

DATA_ROOT = ROOT / "data"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def images_in(folder: Path) -> list[Path]:
    return sorted(
        path for path in folder.rglob("*")
        if path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES
    )


def source_roots(data_root: Path) -> dict[str, list[tuple[str, Path, set[str]]]]:
    """``subject -> [(tag, split-parent folder, accepted class names)]``."""
    return {
        "leaf": [
            ("leaf", data_root, set(LEAF_CLASSES)),
        ],
        "soil": [
            ("soil_moisture", data_root / "soil" / "moisture", set(SOIL_MOISTURE_CLASSES)),
            ("soil_type", data_root / "soil" / "type", set(SOIL_TYPE_CLASSES)),
        ],
        "tree": [
            ("tree_health", data_root / "tree" / "health", set(TREE_HEALTH_CLASSES)),
            ("tree_species", data_root / "tree" / "species", set(TREE_SPECIES_CLASSES)),
        ],
    }


def link_or_copy(source: Path, destination: Path, copy: bool) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        destination.unlink()
    if copy:
        shutil.copy2(source, destination)
        return
    try:
        os.link(source, destination)
    except OSError:
        shutil.copy2(source, destination)


def build_scene(
    data_root: Path | str = DATA_ROOT,
    scene_root: Path | str | None = None,
    force: bool = False,
    copy: bool = False,
    max_per_class: int | None = None,
) -> dict:
    """Create ``scene_root/{split}/{subject}`` and return the per-split counts."""
    data_root = Path(data_root)
    scene_root = Path(scene_root) if scene_root else data_root / "scene"

    if scene_root.exists() and any(scene_root.rglob("*")):
        if not force:
            raise RuntimeError(f"{scene_root} already exists; pass --force to rebuild it")
        shutil.rmtree(scene_root)

    sources = source_roots(data_root)
    counts: dict[str, dict[str, int]] = {}
    missing: list[str] = []

    for split in ("train", "val", "test"):
        counts[split] = {}
        for subject in SUBJECTS:
            destination = scene_root / split / subject
            total = 0
            for tag, parent, accepted in sources[subject]:
                split_dir = parent / split
                if not split_dir.is_dir():
                    continue
                for class_dir in sorted(split_dir.iterdir()):
                    if not class_dir.is_dir() or class_dir.name not in accepted:
                        continue
                    files = images_in(class_dir)
                    if max_per_class:
                        files = files[:max_per_class]
                    for index, source in enumerate(files):
                        name = f"{tag}__{class_dir.name}__{index:06d}_{source.name}"
                        link_or_copy(source, destination / name, copy)
                        total += 1
            counts[split][subject] = total
            if total == 0:
                missing.append(f"{split}/{subject}")
        if sum(counts[split].values()) == 0:
            continue

    manifest = {
        "scene_root": str(scene_root),
        "sources": {
            subject: [tag for tag, _, _ in entries]
            for subject, entries in sources.items()
        },
        "counts": counts,
        "missing": missing,
    }
    scene_root.mkdir(parents=True, exist_ok=True)
    (scene_root / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return {**manifest, "path": str(scene_root)}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Build data/scene from the leaf/soil/tree datasets.")
    parser.add_argument("--data-root", default=str(DATA_ROOT),
                        help="folder holding the task datasets (default: apps/ml/data)")
    parser.add_argument("--scene-root", default=None,
                        help="output folder (default: <data-root>/scene)")
    parser.add_argument("--copy", action="store_true", help="copy files instead of hard-linking")
    parser.add_argument("--force", action="store_true", help="delete and rebuild an existing scene folder")
    parser.add_argument("--max-per-class", type=int, default=None,
                        help="cap source images per class (useful for quick experiments)")
    args = parser.parse_args(argv)

    try:
        result = build_scene(
            data_root=args.data_root,
            scene_root=args.scene_root,
            force=args.force,
            copy=args.copy,
            max_per_class=args.max_per_class,
        )
    except RuntimeError as error:
        print(f"ERROR: {error}")
        return 1

    print(f"scene dataset: {result['path']}")
    for split, subjects in result["counts"].items():
        total = sum(subjects.values())
        if total == 0:
            continue
        detail = "  ".join(f"{subject}={count}" for subject, count in subjects.items())
        print(f"  {split:5s} total={total:6d}  {detail}")
    if result["missing"]:
        print(f"  missing (no source images): {', '.join(result['missing'])}")
    print("\nnext: python -m src.train --task scene --promote")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
