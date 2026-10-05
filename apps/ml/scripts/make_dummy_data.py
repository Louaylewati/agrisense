"""Generate a synthetic stand-in dataset with the same folder layout as the real one.

Lets the whole pipeline be verified before Kaggle credentials exist. Swap to the
real data by running scripts/get_data.py; no code changes.

    python scripts/make_dummy_data.py
"""

from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import CLASSES, DATA_ROOT  # noqa: E402

BACKGROUNDS = {
    "Healthy": (74, 128, 52),
    "Powdery": (70, 122, 50),
    "Rust": (82, 118, 44),
}


def _leaf_canvas(rng: np.random.Generator, size: int) -> Image.Image:
    """A leaf-ish shape: green base, elliptical blade, darker midrib and veins."""
    base = np.array(BACKGROUNDS["Healthy"], dtype=np.float32)
    array = np.zeros((size, size, 3), dtype=np.float32) + base
    array += rng.normal(0, 8, (size, size, 3))
    canvas = Image.fromarray(np.clip(array, 0, 255).astype(np.uint8))

    draw = ImageDraw.Draw(canvas, "RGBA")
    draw.ellipse(
        [size * 0.08, size * 0.06, size * 0.92, size * 0.94],
        fill=tuple(int(c) for c in base),
        outline=(48, 92, 36, 255),
        width=max(1, size // 90),
    )

    midrib_x = size * 0.5
    draw.line([(midrib_x, size * 0.10), (midrib_x, size * 0.90)], fill=(60, 104, 40, 210),
              width=max(1, size // 110))
    for i in range(1, 7):
        y = size * (0.14 + i * 0.11)
        spread = size * 0.34 * (1 - abs(i - 3.5) / 6)
        draw.line([(midrib_x, y), (midrib_x - spread, y - size * 0.07)], fill=(66, 110, 44, 150),
                  width=max(1, size // 150))
        draw.line([(midrib_x, y), (midrib_x + spread, y - size * 0.07)], fill=(66, 110, 44, 150),
                  width=max(1, size // 150))

    canvas = canvas.filter(ImageFilter.GaussianBlur(radius=size / 220))
    return canvas


def _add_powdery(canvas: Image.Image, rng: np.random.Generator, size: int) -> Image.Image:
    draw = ImageDraw.Draw(canvas, "RGBA")
    for _ in range(rng.integers(40, 75)):
        cx = rng.uniform(0.12, 0.88) * size
        cy = rng.uniform(0.10, 0.90) * size
        r = rng.uniform(0.020, 0.062) * size
        shade = int(rng.integers(205, 246))
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(shade, shade, shade, int(rng.integers(140, 215))))
    return canvas.filter(ImageFilter.GaussianBlur(radius=size / 400))


def _add_rust(canvas: Image.Image, rng: np.random.Generator, size: int) -> Image.Image:
    draw = ImageDraw.Draw(canvas, "RGBA")
    for _ in range(rng.integers(35, 70)):
        cx = rng.uniform(0.14, 0.86) * size
        cy = rng.uniform(0.12, 0.88) * size
        r = rng.uniform(0.018, 0.055) * size
        colour = (
            int(rng.integers(150, 205)),
            int(rng.integers(70, 115)),
            int(rng.integers(20, 55)),
            int(rng.integers(150, 225)),
        )
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=colour)
    return canvas.filter(ImageFilter.GaussianBlur(radius=size / 500))


def render(label: str, rng: np.random.Generator, size: int) -> Image.Image:
    canvas = _leaf_canvas(rng, size)
    if label == "Powdery":
        canvas = _add_powdery(canvas, rng, size)
    elif label == "Rust":
        canvas = _add_rust(canvas, rng, size)
    array = np.asarray(canvas, dtype=np.float32)
    array += rng.normal(0, 5, array.shape)
    return Image.fromarray(np.clip(array, 0, 255).astype(np.uint8))


def generate(root: Path, per_class: dict[str, int], seed: int, min_size: int, max_size: int) -> None:
    rng = np.random.default_rng(seed)
    for split, counts in per_class.items():
        for label in CLASSES:
            target_dir = root / split / label
            target_dir.mkdir(parents=True, exist_ok=True)
            for index in range(counts[label]):
                size = int(rng.integers(min_size, max_size + 1))
                image = render(label, rng, size)
                image.save(target_dir / f"{label.lower()}_{split}_{index:04d}.jpg", quality=92)
        total = sum(counts.values())
        print(f"  {split:5s} {total:5d} images -> {root / split}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=str(DATA_ROOT / "dummy"))
    parser.add_argument("--train-per-class", type=int, default=120)
    parser.add_argument("--val-per-class", type=int, default=40)
    parser.add_argument("--test-per-class", type=int, default=40)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--min-size", type=int, default=128)
    parser.add_argument("--max-size", type=int, default=256)
    parser.add_argument("--force", action="store_true", help="overwrite existing dummy data")
    args = parser.parse_args()

    root = Path(args.root)
    if root.exists() and any(root.iterdir()):
        if not args.force:
            print(f"{root} already exists. Re-run with --force to regenerate.")
            return
        import shutil

        shutil.rmtree(root)

    print(f"generating synthetic dataset at {root} (seed {args.seed})")
    generate(
        root,
        {
            "train": {label: args.train_per_class for label in CLASSES},
            "val": {label: args.val_per_class for label in CLASSES},
            "test": {label: args.test_per_class for label in CLASSES},
        },
        args.seed,
        args.min_size,
        args.max_size,
    )
    print(f"\ndone. Layout matches the real dataset, so no code changes are needed later.")
    print("train with:  python scripts/train.py --run-name dummy_effnet --arch efficientnet_b0 --epochs 5")


if __name__ == "__main__":
    main()