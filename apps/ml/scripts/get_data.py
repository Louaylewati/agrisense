"""Download + normalise the AgriSense leaf-disease dataset.

Usage (from apps/ml):
    python scripts/get_data.py

Requires Kaggle credentials. Create them at:
    https://www.kaggle.com/settings  ->  API -> Create New Token
which writes %USERPROFILE%\\.kaggle\\kaggle.json

Then re-run this script.
"""

from __future__ import annotations

import hashlib
import os
import shutil
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

DATASET = "rashikrahmanpritom/plant-disease-recognition-dataset"
EXPECTED_CLASSES = ["Healthy", "Powdery", "Rust"]

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "data" / "_raw"
DATA = ROOT / "data"

# raw folder name -> normalised split name
SPLITS = {
    "Train": "train",
    "Validation": "val",
    "Test": "test",
}

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def fail(msg: str) -> None:
    print(f"\nERROR: {msg}\n")
    sys.exit(1)


def check_credentials() -> Path:
    kaggle_dir = Path(os.environ["USERPROFILE"]) / ".kaggle"

    if os.environ.get("KAGGLE_API_TOKEN"):
        print("credentials: KAGGLE_API_TOKEN environment variable")
        return kaggle_dir

    env_user, env_key = os.environ.get("KAGGLE_USERNAME"), os.environ.get("KAGGLE_KEY")
    if env_user and env_key:
        print("credentials: KAGGLE_USERNAME / KAGGLE_KEY environment variables")
        return kaggle_dir

    legacy = kaggle_dir / "kaggle.json"
    if legacy.exists():
        print(f"credentials: {legacy}")
        return kaggle_dir

    modern = kaggle_dir / "access_token"
    if modern.exists():
        print(f"credentials: {modern}")
        return kaggle_dir

    fail(
        "No Kaggle credentials found.\n"
        "  Option A (env var):\n"
        "    kaggle.com/settings -> API -> copy the token, then\n"
        "    $env:KAGGLE_API_TOKEN = \"<token>\"\n"
        "  Option B (file):\n"
        "    save the token to %USERPROFILE%\\.kaggle\\access_token\n"
        "  Option C (legacy):\n"
        "    Create New Token -> move kaggle.json to %USERPROFILE%\\.kaggle\\kaggle.json\n"
        "  Then re-run: python scripts/get_data.py"
    )
    return kaggle_dir


def download() -> None:
    print(f"downloading {DATASET} -> {RAW}")
    RAW.mkdir(parents=True, exist_ok=True)
    cmd = [
        sys.executable, "-m", "kaggle", "datasets", "download",
        "-d", DATASET, "-d", str(RAW), "--unzip",
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        print(proc.stdout)
        print(proc.stderr)
        fail(
            "kaggle download failed (usually a 403 = bad or missing credentials, "
            "or 401 = token not yet accepted)."
        )
    print("download complete")


def locate_split_dir(split: str) -> Path | None:
    """The published archive nests folders: Train/Train/Healthy/..."""
    candidates = [RAW / split / split, RAW / split]
    for c in candidates:
        if c.is_dir() and any(p.is_dir() for p in c.iterdir()):
            return c
    return None


def normalise() -> dict[str, Path]:
    out: dict[str, Path] = {}
    for raw_name, split in SPLITS.items():
        src = locate_split_dir(raw_name)
        if src is None:
            print(f"  warning: could not find a '{raw_name}' split in {RAW}")
            continue
        dst = DATA / split
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
        out[split] = dst
        print(f"  {raw_name:11s} -> data/{split}")
    return out


def verify(splits: dict[str, Path]) -> None:
    print("\n--- inventory ---")
    total = 0
    label_totals: Counter[str] = Counter()

    for split, path in splits.items():
        classes = sorted(p.name for p in path.iterdir() if p.is_dir())
        counts = {}
        for c in classes:
            counts[c] = sum(1 for f in (path / c).iterdir() if f.suffix.lower() in IMAGE_SUFFIXES)
        n = sum(counts.values())
        total += n
        label_totals.update(counts)

        flag = "" if set(classes) == set(EXPECTED_CLASSES) else "  <-- UNEXPECTED LABELS"
        print(f"\n{split}  ({n} images)")
        for c in classes:
            print(f"    {c:10s} {counts[c]:5d}")
        print(f"    imbalance (max/min): {max(counts.values()) / max(1, min(counts.values())):.2f}x{flag}")

    print(f"\ntotal images: {total}")
    print(f"class order used everywhere (index = label id): {sorted(label_totals)}")

    missing = set(EXPECTED_CLASSES) - set(label_totals)
    if missing:
        print(f"warning: expected classes not found: {sorted(missing)}")


def check_duplicates(splits: dict[str, Path]) -> None:
    """Exact-duplicate md5 scan across splits (cheap leakage canary)."""
    print("\n--- exact duplicate scan (md5) ---")
    hashes: dict[str, list[str]] = defaultdict(list)
    for split, path in splits.items():
        for f in path.rglob("*"):
            if f.suffix.lower() not in IMAGE_SUFFIXES:
                continue
            h = hashlib.md5(f.read_bytes()).hexdigest()
            hashes[h].append(str(f.relative_to(DATA)))

    dupes = {h: v for h, v in hashes.items() if len(v) > 1}
    print(f"  unique images      : {len(hashes)}")
    print(f"  duplicate hashes   : {len(dupes)}")
    cross_split = {h: v for h, v in dupes.items() if len({p.split(os.sep)[0] for p in v}) > 1}
    print(f"  duplicates spanning >1 split : {len(cross_split)}")
    if cross_split:
        print("  !! train/test leakage detected - do not trust held-out metrics")
        for h, v in list(cross_split.items())[:5]:
            print(f"     {h[:8]}  {v}")
    else:
        print("  no cross-split duplicates (good)")


def main() -> None:
    print("AgriSense :: dataset setup")
    print("=" * 60)
    check_credentials()

    if any((DATA / s).is_dir() for s in SPLITS.values()):
        print("\ndata/ already populated; delete it or re-run to overwrite.")
        answer = input("re-download and overwrite? [y/N] ").strip().lower()
        if answer != "y":
            print("aborted.")
            return

    download()
    splits = normalise()
    if not splits:
        fail("no splits found after extraction - inspect data/_raw manually")
    verify(splits)
    check_duplicates(splits)

    shutil.rmtree(RAW, ignore_errors=True)
    print(f"\ndone. cleaned up {RAW}")
    print("next: python -m src.train --promote   (or demo: python -m streamlit run app.py)")


if __name__ == "__main__":
    main()