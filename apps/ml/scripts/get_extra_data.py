"""Download and normalise the extra datasets for the scene hierarchy.

The original leaf dataset is handled by ``scripts/get_data.py``.  This script
adds the three public Kaggle datasets used by the soil and tree branches and
puts every source in the same ``data/<task>/{split}/{class}`` layout:

    data/
      soil/moisture/{train,val,test}/{Dry,Moderate,Wet}      4,608 images
      soil/type/{train,val,test}/{Alluvial,Black,Clay,Red}    1,555 images
      tree/species/{train,val,test}/{Mango,Kikar,Sufaida}       913 images
      tree/health/{train,val,test}/{Healthy,Damaged}        local folder

Usage (from apps/ml):

    python scripts/get_extra_data.py --only soil-moisture,soil-type,tree-species
    python scripts/get_extra_data.py --only tree-health --tree-health-src D:/data/tree_health

Kaggle credentials are the same ones documented in ``scripts/get_data.py``.
The soil-type archive only ships Train/test, so this script carves a seeded
validation split out of Train.  Tree health has no single small public archive,
so it is copied from any local folder you point at (see docs/DATASETS.md).

If the Kaggle soil-moisture dataset is unavailable, pass
``--soil-moisture-zenodo`` to use SoilWet-5 (Zenodo 19200797) instead.  Its five
wetness levels are mapped to Dry / Moderate / Wet, and augmented siblings are
kept together so train/val/test do not leak.
"""

from __future__ import annotations

import argparse
import csv
import os
import random
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
RAW = DATA / "_raw"

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}

SOIL_MOISTURE_REF = "shaonmondal/soil-moisture-dacope-khulna-bangladesh"
SOIL_TYPE_REF = "jhislainematchouath/soil-types-dataset"
TREE_SPECIES_REF = "muhammadfahadbashir/tree-species-classification-dataset-pakistan"

TREE_HEALTH_RGB_URL = "https://zenodo.org/records/13120763/files/rgb_trees.zip?download=1"
TREE_HEALTH_LABELS_URL = "https://zenodo.org/records/13120763/files/labels.zip?download=1"
# Fallback for the Kaggle soil-moisture dataset, which currently downloads as 404.
# SoilWet-5: 750 originals x 7 variants over five wetness levels.
SOIL_MOISTURE_ZENODO_URL = (
    "https://zenodo.org/records/19200797/files/"
    "Original%20and%20Agumented%20Loam%20Soil%20Dataset.zip?download=1"
)

SOIL_MOISTURE_MAP = {"dry": "Dry", "moderate": "Moderate", "wet": "Wet"}
SOIL_WETNESS_MAP = {
    "verywet": "Wet",
    "very wet": "Wet",
    "wet": "Wet",
    "moisture": "Moderate",
    "moderate": "Moderate",
    "moist": "Moderate",
    "dry": "Dry",
    "verydry": "Dry",
    "very dry": "Dry",
}
SOIL_TYPE_MAP = {
    "alluvial soil": "Alluvial",
    "black soil": "Black",
    "clay soil": "Clay",
    "red soil": "Red",
}
TREE_SPECIES_MAP = {"kikar": "Kikar", "mango": "Mango", "sufaida": "Sufaida"}
TREE_HEALTH_MAP = {
    "healthy": "Healthy",
    "healthy tree": "Healthy",
    "damaged": "Damaged",
    "damaged tree": "Damaged",
    "broken": "Damaged",
    "unhealthy": "Damaged",
    "dead": "Damaged",
}

TASKS = ("soil-moisture", "soil-type", "tree-species", "tree-health")


def fail(message: str) -> None:
    print(f"\nERROR: {message}\n")
    sys.exit(1)


def check_credentials() -> None:
    kaggle_dir = Path(os.environ.get("USERPROFILE", Path.home())) / ".kaggle"
    if os.environ.get("KAGGLE_API_TOKEN"):
        print("credentials: KAGGLE_API_TOKEN environment variable")
        return
    if os.environ.get("KAGGLE_USERNAME") and os.environ.get("KAGGLE_KEY"):
        print("credentials: KAGGLE_USERNAME / KAGGLE_KEY environment variables")
        return
    if (kaggle_dir / "kaggle.json").exists() or (kaggle_dir / "access_token").exists():
        print(f"credentials: {kaggle_dir}")
        return
    fail(
        "No Kaggle credentials found. Create a token at kaggle.com/settings -> API "
        "and save it to %USERPROFILE%\\.kaggle\\access_token, then re-run."
    )


def download(ref: str, dest: Path, force: bool) -> Path:
    """Download and unzip one Kaggle dataset, reusing an existing download."""
    if dest.exists() and any(dest.iterdir()):
        if not force:
            print(f"using existing raw download: {dest}")
            return dest
        shutil.rmtree(dest)
    dest.mkdir(parents=True, exist_ok=True)
    print(f"downloading {ref} -> {dest}")
    command = [
        sys.executable, "-m", "kaggle", "datasets", "download",
        "-d", ref, "-p", str(dest), "--unzip",
    ]
    completed = subprocess.run(command, capture_output=True, text=True)
    if completed.returncode != 0:
        print(completed.stdout)
        print(completed.stderr)
        fail(f"Kaggle download failed for {ref} (usually bad credentials or a 403).")
    return dest


def find_dir(root: Path, *names: str) -> Path | None:
    """Find a folder by name, checking the root and two levels below it."""
    wanted = {name.lower() for name in names}
    if root.name.lower() in wanted:
        return root
    if not root.is_dir():
        return None
    children = [entry for entry in root.iterdir() if entry.is_dir()]
    for entry in children:
        if entry.name.lower() in wanted:
            return entry
    for entry in children:
        for child in entry.iterdir():
            if child.is_dir() and child.name.lower() in wanted:
                return child
    return None


def images_in(folder: Path) -> list[Path]:
    return sorted(
        path for path in folder.rglob("*")
        if path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES
    )


def collect_classes(source: Path, mapping: dict[str, str], strict: bool = True) -> dict[str, list[Path]]:
    """Map ``source/<raw class>`` folders onto the canonical class names."""
    found: dict[str, list[Path]] = {}
    for entry in sorted(source.iterdir()):
        if not entry.is_dir():
            continue
        label = mapping.get(entry.name.strip().lower())
        if label is None:
            if strict:
                fail(
                    f"unexpected class folder '{entry.name}' in {source}. "
                    f"Expected one of {sorted(mapping)}."
                )
            continue
        files = images_in(entry)
        if files:
            found.setdefault(label, []).extend(files)
    return found


def limit_per_class(classes: dict[str, list[Path]], maximum: int | None) -> dict[str, list[Path]]:
    if not maximum:
        return classes
    return {label: files[:maximum] for label, files in classes.items()}


def copy_classes(classes: dict[str, list[Path]], destination: Path) -> int:
    destination.mkdir(parents=True, exist_ok=True)
    total = 0
    for label, files in sorted(classes.items()):
        folder = destination / label
        folder.mkdir(parents=True, exist_ok=True)
        for index, source in enumerate(files):
            shutil.copy2(source, folder / f"{index:06d}_{source.name}")
            total += 1
    return total


def seeded_split(
    classes: dict[str, list[Path]],
    val_ratio: float,
    seed: int,
    test_ratio: float = 0.0,
) -> tuple[dict[str, list[Path]], dict[str, list[Path]], dict[str, list[Path]]]:
    """Stratified, reproducible train/val/test split of in-memory file lists."""
    rng = random.Random(seed)
    train: dict[str, list[Path]] = {}
    val: dict[str, list[Path]] = {}
    test: dict[str, list[Path]] = {}
    for label, files in sorted(classes.items()):
        shuffled = sorted(files)
        rng.shuffle(shuffled)
        count = len(shuffled)
        n_test = max(1, int(round(count * test_ratio))) if test_ratio and count >= 3 else 0
        n_val = max(1, int(round(count * val_ratio))) if count - n_test >= 2 else 0
        if count - n_test - n_val < 2:
            n_val = 0
            n_test = 0
        test[label] = shuffled[:n_test]
        val[label] = shuffled[n_test:n_test + n_val]
        train[label] = shuffled[n_test + n_val:]
    return train, val, test


def _wetness_group(path: Path) -> str:
    """Group an image with its ``*_flipH`` / ``*_rot090`` augmented siblings."""
    marker = "_proc_"
    stem = path.stem
    if marker in stem:
        return stem.split(marker, 1)[0]
    return stem


def _zenodo_tree_group(path: Path) -> str:
    """Group Zenodo tree images by the original, ignoring a leading ``<n>_``."""
    stem = path.stem
    head, sep, tail = stem.partition("_")
    return tail if sep and head.isdigit() else stem


def seeded_group_split(
    classes: dict[str, list[Path]],
    group_key,
    val_ratio: float,
    seed: int,
    test_ratio: float = 0.0,
) -> tuple[dict[str, list[Path]], dict[str, list[Path]], dict[str, list[Path]]]:
    """Seeded split that keeps every group (augmented siblings) in one split."""
    rng = random.Random(seed)
    train: dict[str, list[Path]] = {}
    val: dict[str, list[Path]] = {}
    test: dict[str, list[Path]] = {}
    for label, files in sorted(classes.items()):
        groups: dict[str, list[Path]] = {}
        for path in sorted(files):
            groups.setdefault(group_key(path), []).append(path)
        keys = sorted(groups)
        rng.shuffle(keys)
        count = len(keys)
        n_test = max(1, int(round(count * test_ratio))) if test_ratio and count >= 3 else 0
        n_val = max(1, int(round(count * val_ratio))) if count - n_test >= 2 else 0
        if count - n_test - n_val < 1:
            n_val = 0
            n_test = 0
        test[label] = [path for key in keys[:n_test] for path in groups[key]]
        val[label] = [path for key in keys[n_test:n_test + n_val] for path in groups[key]]
        train[label] = [path for key in keys[n_test + n_val:] for path in groups[key]]
    return train, val, test


def prepare_destination(destination: Path, force: bool) -> bool:
    if destination.exists() and any(destination.rglob("*")):
        if not force:
            print(f"  {destination} already populated; use --force to rebuild")
            return False
        shutil.rmtree(destination)
    destination.mkdir(parents=True, exist_ok=True)
    return True


def mirror_splits(
    source_root: Path,
    destination: Path,
    mapping: dict[str, str],
    maximum: int | None,
    force: bool,
) -> None:
    """Copy an existing train/val/test archive, renaming the classes."""
    if not prepare_destination(destination, force):
        return
    for split in ("train", "val", "test"):
        source = find_dir(source_root, split)
        if source is None:
            print(f"  warning: no '{split}' split under {source_root}")
            continue
        classes = limit_per_class(collect_classes(source, mapping), maximum)
        count = copy_classes(classes, destination / split)
        print(f"  {split:5s} {count:5d} images")


def collect_wetness_classes(source: Path) -> dict[str, list[Path]]:
    """Map SoilWet-5 folders (VeryWet/Wet/Moisture/Dry/VeryDry) to 3 classes."""
    found: dict[str, list[Path]] = {}
    for entry in sorted(source.iterdir()):
        if not entry.is_dir():
            continue
        label = SOIL_WETNESS_MAP.get(entry.name.strip().lower())
        if label is None:
            continue
        files = images_in(entry)
        if files:
            found.setdefault(label, []).extend(files)
    return found


def install_soil_moisture_zenodo(destination: Path, args) -> None:
    """Use SoilWet-5 when the original Kaggle soil-moisture dataset is unavailable."""
    raw = RAW / "soil_moisture_zenodo"
    archive = download_url(SOIL_MOISTURE_ZENODO_URL, raw / "soilwet5.zip", args.force)
    extracted = raw / "extracted"
    with zipfile.ZipFile(archive) as bundle:
        bundle.extractall(extracted)

    processed = next(
        (path for path in extracted.rglob("*") if path.is_dir() and path.name.lower() == "processed"),
        extracted,
    )
    classes = collect_wetness_classes(processed)
    if not classes:
        fail(
            f"no wetness class folders found under {processed}. "
            "Delete data/_raw/soil_moisture_zenodo and retry."
        )
    classes = limit_per_class(classes, args.max_per_class)
    if not prepare_destination(destination, args.force):
        return

    train, val, test = seeded_group_split(
        classes, _wetness_group, val_ratio=0.15, test_ratio=0.15, seed=args.seed
    )
    print(f"  train {copy_classes(train, destination / 'train'):5d} images")
    print(f"  val   {copy_classes(val, destination / 'val'):5d} images")
    print(f"  test  {copy_classes(test, destination / 'test'):5d} images")


def install_soil_moisture(destination: Path, args) -> None:
    if args.soil_moisture_zenodo:
        print("  source: Zenodo 19200797 (SoilWet-5)")
        install_soil_moisture_zenodo(destination, args)
        return
    raw = download(SOIL_MOISTURE_REF, RAW / "soil_moisture", args.force)
    base = find_dir(raw, "dataset_split_1mb", "soil_moisture")
    if base is None:
        base = raw
    mirror_splits(base, destination, SOIL_MOISTURE_MAP, args.max_per_class, args.force)


def install_soil_type(destination: Path, args) -> None:
    raw = download(SOIL_TYPE_REF, RAW / "soil_type", args.force)
    base = find_dir(raw, "Dataset") or raw
    train_source = find_dir(base, "Train", "train")
    test_source = find_dir(base, "test", "Test")
    if train_source is None:
        fail(f"could not find the Train split under {base}")
    if not prepare_destination(destination, args.force):
        return

    train_classes = limit_per_class(collect_classes(train_source, SOIL_TYPE_MAP), args.max_per_class)
    train, val, _ = seeded_split(train_classes, val_ratio=0.15, seed=args.seed)
    print(f"  train {copy_classes(train, destination / 'train'):5d} images")
    print(f"  val   {copy_classes(val, destination / 'val'):5d} images")
    if test_source is not None:
        test_classes = limit_per_class(collect_classes(test_source, SOIL_TYPE_MAP), args.max_per_class)
        print(f"  test  {copy_classes(test_classes, destination / 'test'):5d} images")
    else:
        print("  warning: no test split in the archive")


def install_tree_species(destination: Path, args) -> None:
    raw = download(TREE_SPECIES_REF, RAW / "tree_species", args.force)
    base = find_dir(raw, "Tree Species Classification Dataset")
    if base is None:
        base = raw
    mirror_splits(base, destination, TREE_SPECIES_MAP, args.max_per_class, args.force)


def download_url(url: str, destination: Path, force: bool) -> Path:
    if destination.exists() and destination.stat().st_size > 0 and not force:
        print(f"using existing download: {destination}")
        return destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    print(f"downloading {url}")
    urllib.request.urlretrieve(url, destination)
    return destination


def extract_images(archive: Path, destination: Path) -> dict[str, Path]:
    """Extract only image members and index them by basename."""
    destination.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as bundle:
        for member in bundle.infolist():
            if member.is_dir() or Path(member.filename).suffix.lower() not in IMAGE_SUFFIXES:
                continue
            bundle.extract(member, destination)
    index: dict[str, Path] = {}
    for path in destination.rglob("*"):
        if path.is_file() and path.suffix.lower() in IMAGE_SUFFIXES:
            index.setdefault(path.name, path)
    return index


def collect_tree_health_labels(labels_dir: Path, index: dict[str, Path]) -> dict[str, list[Path]]:
    """Map Zenodo ``health_stat_*.csv`` rows to Healthy/Damaged image paths."""
    classes: dict[str, set[Path]] = {"Healthy": set(), "Damaged": set()}
    for csv_path in sorted(labels_dir.rglob("*.csv")):
        with csv_path.open(newline="", encoding="utf-8-sig") as handle:
            for row in csv.DictReader(handle):
                status = (row.get("health_status") or "").strip()
                filename = (row.get("RGB_string") or row.get("filename") or "").strip()
                source = index.get(Path(filename).name)
                if source is None or status not in {"1", "2", "3", "4"}:
                    continue
                label = "Healthy" if status == "1" else "Damaged"
                classes[label].add(source)
    return {label: sorted(files) for label, files in classes.items() if files}


def install_tree_health_zenodo(destination: Path, args) -> None:
    """Use the labelled RGB tree-health dataset from Zenodo 13120763.

    ``health_status`` 1 = Asymptomatic -> Healthy, 2/3/4 = symptoms -> Damaged.
    The RGB archive is ~2.4 GB, so this is opt-in.
    """
    raw = RAW / "tree_health_zenodo"
    rgb_archive = download_url(TREE_HEALTH_RGB_URL, raw / "rgb_trees.zip", args.force)
    labels_archive = download_url(TREE_HEALTH_LABELS_URL, raw / "labels.zip", args.force)
    index = extract_images(rgb_archive, raw / "images")
    labels_dir = raw / "labels"
    with zipfile.ZipFile(labels_archive) as bundle:
        bundle.extractall(labels_dir)

    prepared = collect_tree_health_labels(labels_dir, index)
    if not prepared:
        fail(
            "Zenodo tree-health extraction produced no labelled images. "
            "Delete data/_raw/tree_health_zenodo and retry, or use --tree-health-src."
        )
    prepared = limit_per_class(prepared, args.max_per_class)
    if not prepare_destination(destination, args.force):
        return
    train, val, test = seeded_group_split(
        prepared, _zenodo_tree_group, val_ratio=0.15, test_ratio=0.15, seed=args.seed
    )
    print(f"  train {copy_classes(train, destination / 'train'):5d} images")
    print(f"  val   {copy_classes(val, destination / 'val'):5d} images")
    print(f"  test  {copy_classes(test, destination / 'test'):5d} images")


def install_tree_health(destination: Path, args) -> None:
    if args.tree_health_zenodo:
        print("  source: Zenodo 13120763 (labelled RGB tree health)")
        install_tree_health_zenodo(destination, args)
        return
    if not args.tree_health_src:
        print("  skipped: pass --tree-health-src PATH or --tree-health-zenodo")
        return
    source = Path(args.tree_health_src).expanduser()
    if not source.is_dir():
        fail(f"--tree-health-src is not a folder: {source}")
    if not prepare_destination(destination, args.force):
        return

    split_sources = {split: find_dir(source, split) for split in ("train", "val", "test")}
    if split_sources["train"] is not None:
        for split, split_source in split_sources.items():
            if split_source is None:
                print(f"  warning: no '{split}' split under {source}")
                continue
            classes = limit_per_class(collect_classes(split_source, TREE_HEALTH_MAP), args.max_per_class)
            count = copy_classes(classes, destination / split)
            print(f"  {split:5s} {count:5d} images")
        return

    # Flat folder of class directories: carve our own splits.
    classes = limit_per_class(collect_classes(source, TREE_HEALTH_MAP), args.max_per_class)
    train, val, test = seeded_split(classes, val_ratio=0.15, test_ratio=0.15, seed=args.seed)
    print(f"  train {copy_classes(train, destination / 'train'):5d} images")
    print(f"  val   {copy_classes(val, destination / 'val'):5d} images")
    print(f"  test  {copy_classes(test, destination / 'test'):5d} images")


def inventory() -> None:
    print("\n--- inventory ---")
    targets = {
        "soil-moisture": DATA / "soil" / "moisture",
        "soil-type": DATA / "soil" / "type",
        "tree-species": DATA / "tree" / "species",
        "tree-health": DATA / "tree" / "health",
    }
    for name, root in targets.items():
        if not root.is_dir():
            print(f"{name:14s} (missing)")
            continue
        parts = []
        for split in ("train", "val", "test"):
            folder = root / split
            if folder.is_dir():
                parts.append(f"{split}={sum(len(images_in(child)) for child in folder.iterdir() if child.is_dir())}")
        print(f"{name:14s} {root}  {'  '.join(parts)}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Download and normalise the soil/tree scene datasets.")
    parser.add_argument("--only", default="all",
                        help=f"comma list of {', '.join(TASKS)} or 'all'")
    parser.add_argument("--tree-health-src", default=None,
                        help="local folder with tree health photos (train/val/test or flat classes)")
    parser.add_argument("--tree-health-zenodo", action="store_true",
                        help="download the labelled RGB tree-health dataset from Zenodo (~2.4 GB)")
    parser.add_argument("--soil-moisture-zenodo", action="store_true",
                        help="use SoilWet-5 from Zenodo (~134 MB) if the Kaggle dataset is unavailable")
    parser.add_argument("--max-per-class", type=int, default=None,
                        help="cap images per class (useful for quick experiments)")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--force", action="store_true", help="overwrite existing data and raw downloads")
    parser.add_argument("--keep-raw", action="store_true", help="do not delete data/_raw afterwards")
    args = parser.parse_args(argv)

    selected = TASKS if args.only.strip().lower() == "all" else tuple(
        part.strip().lower() for part in args.only.split(",") if part.strip()
    )
    unknown = sorted(set(selected) - set(TASKS))
    if unknown:
        fail(f"unknown task(s) {unknown}. Choose from {TASKS} or 'all'.")

    print("AgriSense :: extra dataset setup")
    print("=" * 60)
    if any(task != "tree-health" for task in selected):
        check_credentials()

    if "soil-moisture" in selected:
        print("\n[soil moisture] dry / moderate / wet")
        install_soil_moisture(DATA / "soil" / "moisture", args)
    if "soil-type" in selected:
        print("\n[soil type] alluvial / black / clay / red")
        install_soil_type(DATA / "soil" / "type", args)
    if "tree-species" in selected:
        print("\n[tree species] mango / kikar / sufaida")
        install_tree_species(DATA / "tree" / "species", args)
    if "tree-health" in selected:
        print("\n[tree health] healthy / damaged")
        install_tree_health(DATA / "tree" / "health", args)

    inventory()

    if not args.keep_raw:
        for folder in ("soil_moisture", "soil_type", "tree_species"):
            raw = RAW / folder
            if raw.is_dir() and raw.name.replace("_", "-") in selected:
                shutil.rmtree(raw, ignore_errors=True)
        if "soil-moisture" in selected and args.soil_moisture_zenodo:
            shutil.rmtree(RAW / "soil_moisture_zenodo", ignore_errors=True)
        if "tree-health" in selected and args.tree_health_zenodo:
            shutil.rmtree(RAW / "tree_health_zenodo", ignore_errors=True)
        if RAW.is_dir() and not any(RAW.iterdir()):
            RAW.rmdir()

    print("\nnext: python scripts/build_scene_data.py")
    print("then: python -m src.train --task soil_moisture --promote")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
