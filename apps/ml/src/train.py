"""Training loop: discriminative learning rates, OneCycle schedule, early stopping.

Each run is addressed by a run directory under outputs/runs/<run_name>/ holding
the best checkpoint, the resolved config and a history JSON.
"""

from __future__ import annotations

import json
import math
import time
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
from torch.optim.lr_scheduler import OneCycleLR

from .config import OUTPUTS_DIR, TrainConfig
from .data import build_loaders
from .models import create_model, describe, split_param_groups
from .utils import configure_runtime, count_parameters, resolve_device, seed_everything, write_json


@dataclass
class EpochRecord:
    epoch: int
    train_loss: float
    train_accuracy: float
    val_loss: float | None = None
    val_accuracy: float | None = None
    lr_head: float | None = None
    lr_backbone: float | None = None
    seconds: float | None = None


@dataclass
class TrainResult:
    run_name: str
    arch: str
    unfreeze: str
    image_size: int
    epochs_run: int
    best_epoch: int
    best_val_accuracy: float
    history: list[EpochRecord] = field(default_factory=list)
    model_summary: dict = field(default_factory=dict)
    run_dir: str | None = None
    checkpoint: str | None = None
    test_metrics: dict | None = None
    elapsed_seconds: float = 0.0
    extra: dict = field(default_factory=dict)

    def to_dict(self) -> dict:
        return {
            "run_name": self.run_name,
            "arch": self.arch,
            "unfreeze": self.unfreeze,
            "image_size": self.image_size,
            "epochs_run": self.epochs_run,
            "best_epoch": self.best_epoch,
            "best_val_accuracy": round(self.best_val_accuracy, 4),
            "history": [vars(record) for record in self.history],
            "model_summary": self.model_summary,
            "run_dir": self.run_dir,
            "checkpoint": self.checkpoint,
            "test_metrics": self.test_metrics,
            "elapsed_seconds": round(self.elapsed_seconds, 1),
            "extra": self.extra,
        }


def _run_dir(run_name: str, base: Path | None = None) -> Path:
    root = base or (OUTPUTS_DIR / "runs")
    path = root / run_name
    path.mkdir(parents=True, exist_ok=True)
    return path


def _accuracy(logits: torch.Tensor, targets: torch.Tensor) -> float:
    return (logits.argmax(dim=1) == targets).float().mean().item()


def train_one_epoch(model, loader, criterion, optimizer, scheduler, device, grad_clip, channels_last):
    model.train()
    loss_sum = 0.0
    correct = 0
    total = 0

    for batch in loader:
        images = batch["images"].to(device, non_blocking=True)
        labels = batch["labels"].to(device, non_blocking=True)
        if channels_last:
            images = images.contiguous(memory_format=torch.channels_last)

        optimizer.zero_grad(set_to_none=True)
        logits = model(images)
        loss = criterion(logits, labels)
        loss.backward()
        if grad_clip:
            torch.nn.utils.clip_grad_norm_(model.parameters(), grad_clip)
        optimizer.step()
        if scheduler is not None:
            scheduler.step()

        batch_size = labels.size(0)
        loss_sum += loss.item() * batch_size
        correct += (logits.argmax(dim=1) == labels).sum().item()
        total += batch_size

    return loss_sum / total, correct / total


@torch.no_grad()
def evaluate_accuracy(model, loader, criterion, device, channels_last) -> tuple[float, float]:
    model.eval()
    loss_sum = 0.0
    correct = 0
    total = 0

    for batch in loader:
        images = batch["images"].to(device, non_blocking=True)
        labels = batch["labels"].to(device, non_blocking=True)
        if channels_last:
            images = images.contiguous(memory_format=torch.channels_last)

        logits = model(images)
        loss = criterion(logits, labels)
        batch_size = labels.size(0)
        loss_sum += loss.item() * batch_size
        correct += (logits.argmax(dim=1) == labels).sum().item()
        total += batch_size

    return loss_sum / total, correct / total


def train(
    cfg: TrainConfig,
    train_loader,
    val_loader,
    run_name: str | None = None,
    device: torch.device | str = "auto",
    verbose: bool = True,
) -> TrainResult:
    """Train one configuration and return its result plus the best checkpoint path."""
    run_name = run_name or cfg.run_name
    seed_everything(cfg.seed)
    configure_runtime()
    device = resolve_device(device) if isinstance(device, str) else device

    model = create_model(
        arch=cfg.arch,
        num_classes=cfg.num_classes(),
        dropout=cfg.dropout,
        unfreeze=cfg.unfreeze,
    ).to(device)
    if cfg.channels_last:
        model = model.to(memory_format=torch.channels_last)

    head_params, backbone_params = split_param_groups(model)
    groups = [{"params": head_params, "lr": cfg.lr}]
    max_lrs = [cfg.lr]
    if backbone_params:
        groups.append({"params": backbone_params, "lr": cfg.backbone_lr})
        max_lrs.append(cfg.backbone_lr)

    optimizer = torch.optim.AdamW(groups, lr=cfg.lr, weight_decay=cfg.weight_decay)
    criterion = nn.CrossEntropyLoss(label_smoothing=cfg.label_smoothing)

    steps_per_epoch = max(1, len(train_loader))
    scheduler = None
    if cfg.epochs > 1:
        scheduler = OneCycleLR(
            optimizer,
            max_lr=max_lrs,
            epochs=cfg.epochs,
            steps_per_epoch=steps_per_epoch,
            pct_start=cfg.pct_start,
        )

    total, trainable = count_parameters(model)
    summary = describe(model)
    summary.update({"total_params": total, "trainable_params": trainable})

    run_dir = _run_dir(run_name)
    checkpoint_path = run_dir / "best.pt"

    history: list[EpochRecord] = []
    best_val = -math.inf
    best_epoch = 0
    epochs_without_improvement = 0
    started = time.perf_counter()

    if verbose:
        print(f"\nrun '{run_name}'  arch={cfg.arch}  unfreeze={cfg.unfreeze}  "
              f"size={cfg.image_size}  device={device}")
        print(f"params: {total / 1e6:.2f}M total, {trainable / 1e6:.2f}M trainable, "
              f"batch_norm_frozen={model.freeze_bn}")

    for epoch in range(1, cfg.epochs + 1):
        epoch_start = time.perf_counter()
        train_loss, train_acc = train_one_epoch(
            model, train_loader, criterion, optimizer, scheduler,
            device, cfg.grad_clip, cfg.channels_last,
        )
        val_loss, val_acc = evaluate_accuracy(model, val_loader, criterion, device, cfg.channels_last)
        elapsed = time.perf_counter() - epoch_start

        history.append(EpochRecord(
            epoch=epoch,
            train_loss=round(train_loss, 5),
            train_accuracy=round(train_acc, 5),
            val_loss=round(val_loss, 5),
            val_accuracy=round(val_acc, 5),
            lr_head=round(optimizer.param_groups[0]["lr"], 8),
            lr_backbone=round(optimizer.param_groups[-1]["lr"], 8) if backbone_params else None,
            seconds=round(elapsed, 1),
        ))

        if verbose:
            print(f"  epoch {epoch:>3}/{cfg.epochs}  "
                  f"train_loss={train_loss:.4f}  train_acc={train_acc:.4f}  "
                  f"val_loss={val_loss:.4f}  val_acc={val_acc:.4f}  ({elapsed:.1f}s)")

        if val_acc > best_val:
            best_val = val_acc
            best_epoch = epoch
            epochs_without_improvement = 0
            torch.save({
                "state_dict": model.state_dict(),
                "arch": cfg.arch,
                "unfreeze": cfg.unfreeze,
                "image_size": cfg.image_size,
                "class_names": list(cfg.resolved_classes()),
                "epoch": epoch,
                "val_accuracy": val_acc,
            }, checkpoint_path)
        else:
            epochs_without_improvement += 1
            if cfg.patience and epochs_without_improvement >= cfg.patience:
                if verbose:
                    print(f"  early stopping: no improvement for {cfg.patience} epochs")
                break

    elapsed_total = time.perf_counter() - started
    write_json(run_dir / "history.json", {"run_name": run_name, "history": [vars(r) for r in history]})
    write_json(run_dir / "config.json", cfg.to_dict())

    return TrainResult(
        run_name=run_name,
        arch=cfg.arch,
        unfreeze=cfg.unfreeze,
        image_size=cfg.image_size,
        epochs_run=len(history),
        best_epoch=best_epoch,
        best_val_accuracy=best_val,
        history=history,
        model_summary=summary,
        run_dir=str(run_dir),
        checkpoint=str(checkpoint_path),
        elapsed_seconds=elapsed_total,
    )


def train_from_directories(
    cfg: TrainConfig,
    train_dir: Path,
    val_dir: Path,
    test_dir: Path | None = None,
    verbose: bool = True,
) -> TrainResult:
    """Convenience wrapper: build loaders from directories, then train."""
    loaders = build_loaders(cfg, train_dir, val_dir, test_dir)
    if verbose:
        print(f"dataset sizes: train={len(loaders['datasets']['train'])} "
              f"val={len(loaders['datasets']['val'])}"
              + (f" test={len(loaders['datasets']['test'])}" if test_dir else ""))
        print(f"class counts (train): {loaders['counts']['train']}")
    result = train(cfg, loaders["train"], loaders["val"], run_name=cfg.run_name, verbose=verbose)
    result.extra = {"counts": loaders["counts"]}
    if test_dir is not None:
        from .evaluate import evaluate_checkpoint
        result.test_metrics = evaluate_checkpoint(
            result.checkpoint, loaders["test"], device="auto"
        )
    return result