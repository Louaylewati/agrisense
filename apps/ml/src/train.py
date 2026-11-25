"""Train and save the model, and evaluate a saved checkpoint."""
from __future__ import annotations

import argparse
import math
import time
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
from sklearn.metrics import accuracy_score, cohen_kappa_score, confusion_matrix, f1_score, precision_recall_fscore_support
from torch.optim.lr_scheduler import OneCycleLR

from . import (
    ARTIFACTS_DIR,
    CLASSES,
    DATA_ROOT,
    OUTPUTS_DIR,
    TrainConfig,
    configure_runtime,
    count_parameters,
    default_paths,
    resolve_device,
    seed_everything,
    write_json,
)
from .data import build_loaders
from .models import create_model, describe, split_param_groups
from .taxonomy import TASKS, task_spec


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
                "task": cfg.task,
                "subject": cfg.subject,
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
    """Build loaders from directories, train, and optionally evaluate the test split."""
    loaders = build_loaders(cfg, train_dir, val_dir, test_dir)
    if verbose:
        print(f"dataset sizes: train={len(loaders['datasets']['train'])} "
              f"val={len(loaders['datasets']['val'])}"
              + (f" test={len(loaders['datasets']['test'])}" if test_dir else ""))
        print(f"class counts (train): {loaders['counts']['train']}")
    result = train(cfg, loaders["train"], loaders["val"], run_name=cfg.run_name, verbose=verbose)
    result.extra = {"counts": loaders["counts"]}
    if test_dir is not None:
        result.test_metrics = evaluate_checkpoint(result.checkpoint, loaders["test"])
    return result


@torch.no_grad()
def collect_predictions(model, loader, device=None) -> dict:
    """Run the model over a loader and gather everything needed for metrics."""
    device = _as_device(device)
    model.eval().to(device)

    all_true: list[int] = []
    all_pred: list[int] = []
    all_conf: list[float] = []
    all_paths: list[str] = []

    for batch in loader:
        images = batch["images"].to(device, non_blocking=True)
        labels = batch["labels"]
        logits = model(images)
        probabilities = torch.softmax(logits, dim=1)
        confidence, predictions = probabilities.max(dim=1)
        all_true.extend(labels.tolist())
        all_pred.extend(predictions.tolist())
        all_conf.extend(confidence.tolist())
        all_paths.extend(batch["paths"])

    return {
        "y_true": np.asarray(all_true),
        "y_pred": np.asarray(all_pred),
        "confidence": np.asarray(all_conf),
        "paths": all_paths,
    }


def compute_metrics(collected: dict, class_names: list[str]) -> dict:
    y_true = collected["y_true"]
    y_pred = collected["y_pred"]
    cm = confusion_matrix(y_true, y_pred, labels=list(range(len(class_names))))
    precision, recall, f1, support = precision_recall_fscore_support(
        y_true, y_pred, labels=list(range(len(class_names))), zero_division=0
    )
    per_class = {
        class_names[i]: {
            "precision": round(float(precision[i]), 4),
            "recall": round(float(recall[i]), 4),
            "f1": round(float(f1[i]), 4),
            "support": int(support[i]),
        }
        for i in range(len(class_names))
    }
    return {
        "accuracy": round(float(accuracy_score(y_true, y_pred)), 4),
        "macro_f1": round(float(f1_score(y_true, y_pred, average="macro", zero_division=0)), 4),
        "weighted_f1": round(float(f1_score(y_true, y_pred, average="weighted", zero_division=0)), 4),
        "cohen_kappa": round(float(cohen_kappa_score(y_true, y_pred)), 4),
        "n_samples": int(len(y_true)),
        "confusion_matrix": cm.tolist(),
        "per_class": per_class,
        "mean_confidence": round(float(np.mean(collected["confidence"])), 4),
    }


def evaluate_model(model, loader, class_names: list[str], device=None) -> tuple[dict, dict]:
    collected = collect_predictions(model, loader, device)
    metrics = compute_metrics(collected, class_names)
    return metrics, collected


def _as_device(device) -> torch.device:
    if device is None or isinstance(device, str):
        return resolve_device(device)
    return device


def load_checkpoint(path: Path | str, device=None) -> tuple[torch.nn.Module, dict]:
    """Rebuild the model from a checkpoint and load its weights."""
    resolved = _as_device(device)
    payload = torch.load(path, map_location="cpu", weights_only=False)
    model = create_model(
        arch=payload["arch"],
        num_classes=len(payload["class_names"]),
        dropout=0.0,
        unfreeze=payload.get("unfreeze", "last_stage"),
        pretrained=False,
    )
    model.load_state_dict(payload["state_dict"])
    model.eval().to(resolved)
    return model, payload


def evaluate_checkpoint(path: Path | str, loader, device=None) -> dict:
    configure_runtime()
    model, payload = load_checkpoint(path, device)
    metrics, _ = evaluate_model(model, loader, payload["class_names"], _as_device(device))
    metrics["checkpoint_epoch"] = payload.get("epoch")
    return metrics


def _parse_classes(value: str) -> tuple[str, ...]:
    names = tuple(part.strip() for part in value.split(",") if part.strip())
    if len(names) < 2:
        raise argparse.ArgumentTypeError("--classes needs at least two comma-separated names")
    if len(set(names)) != len(names):
        raise argparse.ArgumentTypeError("--classes contains duplicate names")
    return names


def _default_data_root(spec) -> Path:
    if spec is None or not spec.data_parts:
        return DATA_ROOT
    return DATA_ROOT.joinpath(*spec.data_parts)


def _resolve_test_dir(paths) -> Path | None:
    try:
        return paths.resolve("test")
    except FileNotFoundError:
        return None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Train one classifier in the AgriSense hierarchy "
                    "(leaf condition by default, or --task for scene/soil/tree).",
    )
    parser.add_argument("--task", choices=sorted(TASKS), default=None,
                        help="task to train; omit it for the legacy leaf model")
    parser.add_argument("--classes", type=_parse_classes, default=None,
                        help="comma-separated class names (default: the task's taxonomy)")
    parser.add_argument("--data-root", default=None,
                        help="root containing train/val/test (default: the task folder under data/)")
    parser.add_argument("--run-name", default=None,
                        help="output run name (default: the task name)")
    parser.add_argument("--arch", default="efficientnet_b0",
                        choices=["resnet34", "efficientnet_b0", "mobilenet_v2"])
    parser.add_argument("--unfreeze", default="last_stage", choices=["none", "last_stage", "all"])
    parser.add_argument("--image-size", type=int, default=128)
    parser.add_argument("--batch-size", type=int, default=32)
    parser.add_argument("--epochs", type=int, default=30)
    parser.add_argument("--patience", type=int, default=8)
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--lr", type=float, default=1e-3)
    parser.add_argument("--backbone-lr", type=float, default=1e-4)
    parser.add_argument("--weight-decay", type=float, default=1e-4)
    parser.add_argument("--dropout", type=float, default=0.3)
    parser.add_argument("--num-workers", type=int, default=0)
    parser.add_argument("--device", default="auto")
    parser.add_argument("--no-cache", action="store_true", help="read images from disk each time")
    parser.add_argument("--no-test", action="store_true", help="skip test evaluation")
    parser.add_argument("--promote", action="store_true",
                        help="copy the best checkpoint to the task's artifact filename")
    parser.add_argument("--promote-to", default=None,
                        help="copy the best checkpoint to this path instead")
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args(argv)

    spec = task_spec(args.task) if args.task else None
    classes = args.classes or (spec.classes if spec else CLASSES)
    if spec and args.classes and tuple(args.classes) != spec.classes:
        print(f"warning: --classes differs from the taxonomy for '{spec.name}'")
        print(f"         taxonomy: {list(spec.classes)}")

    run_name = args.run_name or (spec.name if spec else "run")
    cfg = TrainConfig(
        arch=args.arch,
        unfreeze=args.unfreeze,
        image_size=args.image_size,
        batch_size=args.batch_size,
        epochs=args.epochs,
        patience=args.patience,
        seed=args.seed,
        lr=args.lr,
        backbone_lr=args.backbone_lr,
        weight_decay=args.weight_decay,
        dropout=args.dropout,
        num_workers=args.num_workers,
        use_cache=not args.no_cache,
        class_names=list(classes),
        run_name=run_name,
        task=spec.name if spec else "leaf_condition",
        subject=spec.subject if spec else "leaf",
    )

    data_root = Path(args.data_root) if args.data_root else _default_data_root(spec)
    paths = default_paths(data_root)
    train_dir = paths.resolve("train")
    val_dir = paths.resolve("val")
    test_dir = None if args.no_test else _resolve_test_dir(paths)

    if spec:
        print(f"task      : {spec.name} ({spec.subject}) - {spec.title}")
        print(f"classes   : {list(classes)}")
    else:
        print("task      : legacy leaf condition (Healthy / Powdery / Rust)")
    print(f"data root : {paths.root}")
    print(f"  train   : {train_dir}")
    print(f"  val     : {val_dir}")
    print(f"  test    : {test_dir if test_dir else '(skipped)'}")

    result = train_from_directories(cfg, train_dir, val_dir, test_dir, verbose=not args.quiet)
    write_json(Path(result.run_dir) / "result.json", result.to_dict())

    if result.test_metrics:
        metrics = result.test_metrics
        print("\n=== TEST METRICS ===")
        print(f"accuracy    : {metrics['accuracy']:.4f}")
        print(f"macro F1    : {metrics['macro_f1']:.4f}")
        print(f"weighted F1 : {metrics['weighted_f1']:.4f}")
        print(f"kappa       : {metrics['cohen_kappa']:.4f}")

    if args.promote_to:
        promote = Path(args.promote_to).resolve()
    elif args.promote:
        promote = ARTIFACTS_DIR / (spec.artifact if spec else "best_model.pt")
    else:
        promote = None

    if promote is not None:
        promote.parent.mkdir(parents=True, exist_ok=True)
        torch.save(torch.load(result.checkpoint, map_location="cpu", weights_only=False), promote)
        print(f"promoted   : {promote}")

    print(f"\ncheckpoint : {result.checkpoint}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
