"""Dataset construction, augmentation pipelines and dataloader factories.

Design rules enforced here:
  * class ids come from the sorted class-name list in config, never os.listdir
  * augmentation is applied to the training split only
  * decoded images are cached in RAM when the split is small enough
"""

from __future__ import annotations

from pathlib import Path
from typing import Sequence

import albumentations as A
import numpy as np
import torch
from albumentations.pytorch.transforms import ToTensorV2
from PIL import Image, ImageOps
from sklearn.model_selection import StratifiedKFold
from torch.utils.data import DataLoader, Dataset

from .config import CACHE_LIMIT_BYTES, IMAGENET_MEAN, IMAGENET_STD, TrainConfig
from .utils import seed_everything

IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def build_transform(image_size: int, training: bool) -> A.Compose:
    """Deterministic eval pipeline, or the augmented training pipeline.

    albumentations 2.x requires RandomResizedCrop size as a tuple.
    """
    if not training:
        return A.Compose([
            A.Resize(height=image_size, width=image_size),
            A.Normalize(mean=IMAGENET_MEAN, std=IMAGENET_STD),
            ToTensorV2(),
        ])

    return A.Compose([
        A.RandomResizedCrop(size=(image_size, image_size), scale=(0.75, 1.0)),
        A.HorizontalFlip(p=0.5),
        A.VerticalFlip(p=0.5),
        A.RandomRotate90(p=0.5),
        A.ColorJitter(brightness=0.2, contrast=0.2, saturation=0.2, hue=0.05, p=0.5),
        A.OneOf([
            A.GaussianBlur(blur_limit=(3, 5)),
            A.MotionBlur(blur_limit=5),
        ], p=0.2),
        A.CoarseDropout(
            num_holes_range=(1, 3),
            hole_height_range=(0.05, 0.15),
            hole_width_range=(0.05, 0.15),
            p=0.3,
        ),
        A.Normalize(mean=IMAGENET_MEAN, std=IMAGENET_STD),
        ToTensorV2(),
    ])


def collate_fn(batch: list[dict]) -> dict:
    """Stack tensors directly instead of round-tripping through Python lists."""
    return {
        "images": torch.stack([item["image"] for item in batch]),
        "labels": torch.tensor([item["label"] for item in batch], dtype=torch.long),
        "paths": [item["path"] for item in batch],
    }


class LeafDataset(Dataset):
    """Image-folder dataset with a deterministic label map and optional RAM cache."""

    def __init__(
        self,
        root: Path | str,
        image_size: int,
        class_names: Sequence[str],
        training: bool,
        cache: bool = True,
        cache_limit_bytes: int = CACHE_LIMIT_BYTES,
    ) -> None:
        self.root = Path(root)
        self.image_size = image_size
        self.class_names = tuple(class_names)
        self.class_to_idx = {name: i for i, name in enumerate(self.class_names)}
        self.training = training
        self.transform = build_transform(image_size, training)
        self.samples = self._scan()
        self.targets = [label for _, label in self.samples]
        self.cache: list[np.ndarray] | None = None

        if not self.samples:
            raise RuntimeError(f"no images found under {self.root}")

        if cache:
            self.cache = self._try_build_cache(cache_limit_bytes)

    def _scan(self) -> list[tuple[Path, int]]:
        found: list[tuple[Path, int]] = []
        for entry in sorted(self.root.iterdir()):
            if not entry.is_dir():
                continue
            if entry.name not in self.class_to_idx:
                raise ValueError(
                    f"unexpected class directory '{entry.name}' in {self.root}. "
                    f"Expected one of {list(self.class_names)}."
                )
            label = self.class_to_idx[entry.name]
            for image_path in sorted(entry.rglob("*")):
                if image_path.suffix.lower() in IMAGE_SUFFIXES:
                    found.append((image_path, label))
        if not found:
            raise RuntimeError(f"no images with suffixes {sorted(IMAGE_SUFFIXES)} in {self.root}")
        return found

    def _try_build_cache(self, limit: int) -> list[np.ndarray] | None:
        needed = len(self.samples) * self.image_size * self.image_size * 3
        if needed > limit:
            return None
        return [self._decode_resized(path) for path, _ in self.samples]

    def _decode_resized(self, path: Path) -> np.ndarray:
        with Image.open(path) as handle:
            handle = ImageOps.exif_transpose(handle).convert("RGB")
            handle = handle.resize((self.image_size, self.image_size), Image.BILINEAR)
            return np.asarray(handle, dtype=np.uint8)

    def __len__(self) -> int:
        return len(self.samples)

    def __getitem__(self, index: int) -> dict:
        path, label = self.samples[index]
        array = self.cache[index] if self.cache is not None else self._decode_resized(path)
        image = self.transform(image=array)["image"]
        return {"image": image, "label": label, "path": str(path)}

    def class_counts(self) -> dict[str, int]:
        counts = {name: 0 for name in self.class_names}
        for _, label in self.samples:
            counts[self.class_names[label]] += 1
        return counts


class SubsetWithTransform(Dataset):
    """Re-wrap a base dataset with a different transform (used for CV folds)."""

    def __init__(self, base: LeafDataset, indices: Sequence[int], training: bool) -> None:
        self.base = base
        self.indices = list(indices)
        self.transform = build_transform(base.image_size, training)

    def __len__(self) -> int:
        return len(self.indices)

    def __getitem__(self, index: int) -> dict:
        source_index = self.indices[index]
        item = self.base[source_index]
        array = self.base.cache[source_index] if self.base.cache is not None \
            else self.base._decode_resized(Path(item["path"]))
        item["image"] = self.transform(image=array)["image"]
        return item

    @property
    def targets(self) -> list[int]:
        return [self.base.targets[i] for i in self.indices]


def make_loader(
    dataset: Dataset,
    batch_size: int,
    shuffle: bool,
    num_workers: int,
    seed: int,
    pin_memory: bool | None = None,
) -> DataLoader:
    generator = None
    if shuffle:
        generator = torch.Generator()
        generator.manual_seed(seed)
    return DataLoader(
        dataset=dataset,
        batch_size=batch_size,
        shuffle=shuffle,
        num_workers=num_workers,
        pin_memory=torch.cuda.is_available() if pin_memory is None else pin_memory,
        collate_fn=collate_fn,
        generator=generator,
        drop_last=False,
        persistent_workers=num_workers > 0,
    )


def build_loaders(
    cfg: TrainConfig,
    train_dir: Path,
    val_dir: Path,
    test_dir: Path | None = None,
) -> dict:
    """Create train/val/test datasets and loaders with train-only augmentation."""
    seed_everything(cfg.seed)
    classes = cfg.resolved_classes()

    train_ds = LeafDataset(train_dir, cfg.image_size, classes, training=True, cache=cfg.use_cache)
    val_ds = LeafDataset(val_dir, cfg.image_size, classes, training=False, cache=cfg.use_cache)
    loaders = {
        "train": make_loader(train_ds, cfg.batch_size, True, cfg.num_workers, cfg.seed),
        "val": make_loader(val_ds, cfg.batch_size * 2, False, cfg.num_workers, cfg.seed),
        "datasets": {"train": train_ds, "val": val_ds},
        "counts": {"train": train_ds.class_counts(), "val": val_ds.class_counts()},
    }

    if test_dir is not None:
        test_ds = LeafDataset(test_dir, cfg.image_size, classes, training=False, cache=cfg.use_cache)
        loaders["test"] = make_loader(test_ds, cfg.batch_size * 2, False, cfg.num_workers, cfg.seed)
        loaders["datasets"]["test"] = test_ds
        loaders["counts"]["test"] = test_ds.class_counts()

    return loaders


def build_fold_loaders(cfg: TrainConfig, train_dir: Path, val_dir: Path, n_splits: int, fold: int):
    """Stratified k-fold over train+val combined, for a reliable val estimate."""
    seed_everything(cfg.seed)
    classes = cfg.resolved_classes()

    train_pool = LeafDataset(train_dir, cfg.image_size, classes, training=False, cache=cfg.use_cache)
    val_pool = LeafDataset(val_dir, cfg.image_size, classes, training=False, cache=cfg.use_cache)
    combined = torch.utils.data.ConcatDataset([train_pool, val_pool])
    targets = list(train_pool.targets) + list(val_pool.targets)
    samples = list(train_pool.samples) + list(val_pool.samples)

    splitter = StratifiedKFold(n_splits=n_splits, shuffle=True, random_state=cfg.seed)
    splits = list(splitter.split(np.zeros(len(targets)), np.asarray(targets)))
    if not 0 <= fold < n_splits:
        raise ValueError(f"fold must be in [0, {n_splits - 1}], got {fold}")
    train_idx, val_idx = splits[fold]

    merged = _MergedPool(samples, cfg.image_size, classes, cfg.use_cache)
    train_ds = SubsetWithTransform(merged, train_idx, training=True)
    val_ds = SubsetWithTransform(merged, val_idx, training=False)

    return {
        "train": make_loader(train_ds, cfg.batch_size, True, cfg.num_workers, cfg.seed),
        "val": make_loader(val_ds, cfg.batch_size * 2, False, cfg.num_workers, cfg.seed),
        "counts": {
            "train_fold": _counts(train_ds.targets, classes),
            "val_fold": _counts(val_ds.targets, classes),
        },
        "fold": fold,
        "n_splits": n_splits,
    }


class _MergedPool(LeafDataset):
    """A LeafDataset over the concatenated train+val file list."""

    def __init__(self, samples, image_size, class_names, cache):
        self.root = Path("<merged>")
        self.image_size = image_size
        self.class_names = tuple(class_names)
        self.class_to_idx = {name: i for i, name in enumerate(self.class_names)}
        self.training = False
        self.transform = build_transform(image_size, training=False)
        self.samples = samples
        self.targets = [label for _, label in samples]
        self.cache = [self._decode_resized(path) for path, _ in samples] if cache else None


def _counts(targets: Sequence[int], class_names: Sequence[str]) -> dict[str, int]:
    counts = {name: 0 for name in class_names}
    for label in targets:
        counts[class_names[label]] += 1
    return counts