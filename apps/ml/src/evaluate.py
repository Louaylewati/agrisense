"""Metrics and report figures.

The onboarding guide requires accuracy, F1 and a confusion matrix on a held-out
test set, plus error analysis for the human-in-the-loop story.
"""

from __future__ import annotations

from pathlib import Path

import matplotlib

matplotlib.use("Agg")

import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import seaborn as sns  # noqa: E402
import torch  # noqa: E402
from sklearn.metrics import (  # noqa: E402
    accuracy_score,
    classification_report,
    cohen_kappa_score,
    confusion_matrix,
    f1_score,
    precision_recall_fscore_support,
)

from .models import create_model  # noqa: E402
from .utils import configure_runtime, resolve_device  # noqa: E402

CONFUSION_FIGSIZE = (7, 6)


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
    """Return (metrics, collected predictions) for a model on a loader."""
    collected = collect_predictions(model, loader, device)
    metrics = compute_metrics(collected, class_names)
    return metrics, collected


def _as_device(device) -> torch.device:
    if device is None or isinstance(device, str):
        return resolve_device(device)
    return device


def load_checkpoint(path: Path | str, device=None) -> tuple[torch.nn.Module, dict]:
    """Always deserialise on CPU first; channels_last tensors do not restore
    reliably against a device-specific map_location."""
    resolved = _as_device(device)
    payload = torch.load(path, map_location="cpu", weights_only=False)
    model = create_model(
        arch=payload["arch"],
        num_classes=len(payload["class_names"]),
        dropout=0.0,
        unfreeze=payload.get("unfreeze", "last_stage"),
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


def plot_confusion_matrix(
    cm,
    class_names: list[str],
    out_path: Path | str,
    normalize: bool | None = None,
    title: str | None = None,
) -> Path:
    """Save a confusion matrix heatmap. normalize='true' gives row percentages."""
    matrix = np.asarray(cm, dtype=float)
    if normalize == "true":
        matrix = matrix / np.clip(matrix.sum(axis=1, keepdims=True), 1e-9, None)
        fmt, label = ".2f", "row-normalised"
    else:
        fmt = ".0f"
        label = "counts"

    fig, ax = plt.subplots(figsize=CONFUSION_FIGSIZE)
    sns.heatmap(
        matrix,
        annot=True,
        fmt=fmt,
        cmap="Blues",
        xticklabels=class_names,
        yticklabels=class_names,
        ax=ax,
        cbar_kws={"label": label},
    )
    ax.set_xlabel("Predicted", fontsize=12)
    ax.set_ylabel("True", fontsize=12)
    ax.set_title(title or f"Confusion matrix ({label})", fontsize=14, weight="bold")
    plt.tight_layout()
    return _save(fig, out_path)


def plot_training_history(history: list[dict], out_path: Path | str) -> Path:
    epochs = [record["epoch"] for record in history]
    fig, axes = plt.subplots(1, 2, figsize=(13, 5))

    axes[0].plot(epochs, [record["train_loss"] for record in history], label="train", marker="o")
    axes[0].plot(epochs, [record["val_loss"] for record in history], label="val", marker="o")
    axes[0].set_xlabel("Epoch")
    axes[0].set_ylabel("Loss")
    axes[0].set_title("Loss")
    axes[0].legend()
    axes[0].grid(alpha=0.3)

    axes[1].plot(epochs, [record["train_accuracy"] for record in history], label="train", marker="o")
    axes[1].plot(epochs, [record["val_accuracy"] for record in history], label="val", marker="o")
    axes[1].set_xlabel("Epoch")
    axes[1].set_ylabel("Accuracy")
    axes[1].set_title("Accuracy")
    axes[1].legend()
    axes[1].grid(alpha=0.3)

    plt.tight_layout()
    return _save(fig, out_path)


def plot_confidence_histogram(collected: dict, metrics: dict, out_path: Path | str) -> Path:
    y_true, y_pred, confidence = collected["y_true"], collected["y_pred"], collected["confidence"]
    correct = y_true == y_pred
    fig, ax = plt.subplots(figsize=(8, 5))
    bins = np.linspace(0, 1, 21)
    ax.hist(confidence[correct], bins=bins, alpha=0.65, label="correct", color="#2e7d32")
    ax.hist(confidence[~correct], bins=bins, alpha=0.65, label="incorrect", color="#c62828")
    ax.set_xlabel("Predicted confidence")
    ax.set_ylabel("Count")
    ax.set_title(
        f"Confidence vs correctness  (accuracy {metrics['accuracy']:.3f}, "
        f"mean conf {metrics['mean_confidence']:.3f})",
        fontsize=12,
        weight="bold",
    )
    ax.legend()
    ax.grid(alpha=0.3)
    plt.tight_layout()
    return _save(fig, out_path)


def plot_misclassified(
    collected: dict,
    class_names: list[str],
    out_path: Path | str,
    limit: int = 12,
) -> Path | None:
    """Grid of misclassified test images, for error analysis in the report."""
    from PIL import Image

    y_true, y_pred = collected["y_true"], collected["y_pred"]
    wrong = [i for i in range(len(y_true)) if y_true[i] != y_pred[i]][:limit]
    if not wrong:
        return None

    cols = min(6, len(wrong))
    rows = -(-len(wrong) // cols)
    fig, axes = plt.subplots(rows, cols, figsize=(2.4 * cols, 2.8 * rows), squeeze=False)

    for ax, index in zip(axes.flat, wrong):
        try:
            ax.imshow(np.asarray(Image.open(collected["paths"][index]).convert("RGB")))
        except Exception:
            ax.text(0.5, 0.5, "n/a", ha="center", va="center")
        ax.set_title(
            f"true: {class_names[y_true[index]]}\npred: {class_names[y_pred[index]]}",
            fontsize=8,
            color="#c62828",
        )
        ax.axis("off")

    for ax in axes.flat[len(wrong):]:
        ax.axis("off")

    plt.suptitle(f"Misclassified samples ({len(wrong)} shown)", fontsize=13, weight="bold")
    plt.tight_layout()
    return _save(fig, out_path)


def print_report(metrics: dict, class_names: list[str], y_true, y_pred) -> None:
    print(classification_report(y_true, y_pred, target_names=class_names, zero_division=0))


def _save(fig, out_path: Path | str) -> Path:
    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out, dpi=150, bbox_inches="tight")
    plt.close(fig)
    return out