"""Evaluate a saved checkpoint: metrics, confusion matrix and error analysis.

    python scripts/evaluate.py --checkpoint artifacts/best_model.pt --split test
    python scripts/evaluate.py --run my_run --runs-dir outputs/runs
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import matplotlib  # noqa: E402

matplotlib.use("Agg")

import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import seaborn as sns  # noqa: E402
from PIL import Image  # noqa: E402
from sklearn.metrics import classification_report  # noqa: E402

from src import ARTIFACTS_DIR, DATA_ROOT, OUTPUTS_DIR, configure_runtime, default_paths, write_json  # noqa: E402
from src.data import LeafDataset, make_loader  # noqa: E402
from src.train import evaluate_model, load_checkpoint  # noqa: E402


def _save(fig, out_path: Path | str) -> Path:
    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out, dpi=150, bbox_inches="tight")
    plt.close(fig)
    return out


def plot_confusion_matrix(cm, class_names, out_path, normalize=None, title=None):
    matrix = np.asarray(cm, dtype=float)
    if normalize == "true":
        matrix = matrix / np.clip(matrix.sum(axis=1, keepdims=True), 1e-9, None)
        fmt, label = ".2f", "row-normalised"
    else:
        fmt, label = ".0f", "counts"

    fig, ax = plt.subplots(figsize=(7, 6))
    sns.heatmap(matrix, annot=True, fmt=fmt, cmap="Blues",
                xticklabels=class_names, yticklabels=class_names, ax=ax,
                cbar_kws={"label": label})
    ax.set_xlabel("Predicted", fontsize=12)
    ax.set_ylabel("True", fontsize=12)
    ax.set_title(title or f"Confusion matrix ({label})", fontsize=14, weight="bold")
    plt.tight_layout()
    return _save(fig, out_path)


def plot_confidence_histogram(collected, metrics, out_path):
    y_true, y_pred, confidence = collected["y_true"], collected["y_pred"], collected["confidence"]
    correct = y_true == y_pred
    fig, ax = plt.subplots(figsize=(8, 5))
    bins = np.linspace(0, 1, 21)
    ax.hist(confidence[correct], bins=bins, alpha=0.65, label="correct", color="#2e7d32")
    ax.hist(confidence[~correct], bins=bins, alpha=0.65, label="incorrect", color="#c62828")
    ax.set_xlabel("Predicted confidence")
    ax.set_ylabel("Count")
    ax.set_title(f"Confidence vs correctness (accuracy {metrics['accuracy']:.3f})", weight="bold")
    ax.legend()
    ax.grid(alpha=0.3)
    plt.tight_layout()
    return _save(fig, out_path)


def plot_misclassified(collected, class_names, out_path, limit=12):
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
        ax.set_title(f"true: {class_names[y_true[index]]}\npred: {class_names[y_pred[index]]}",
                     fontsize=8, color="#c62828")
        ax.axis("off")
    for ax in axes.flat[len(wrong):]:
        ax.axis("off")

    plt.suptitle(f"Misclassified samples ({len(wrong)} shown)", fontsize=13, weight="bold")
    plt.tight_layout()
    return _save(fig, out_path)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--checkpoint", default=None)
    parser.add_argument("--run", default=None, help="run name under outputs/runs/")
    parser.add_argument("--runs-dir", default=str(ARTIFACTS_DIR.parent / "outputs" / "runs"))
    parser.add_argument("--data-root", default=str(DATA_ROOT))
    parser.add_argument("--split", default="test", choices=["train", "val", "test"])
    parser.add_argument("--image-size", type=int, default=None)
    parser.add_argument("--batch-size", type=int, default=64)
    parser.add_argument("--out-dir", default=None)
    args = parser.parse_args(argv)

    configure_runtime()

    if args.checkpoint:
        checkpoint = Path(args.checkpoint)
    elif args.run:
        checkpoint = Path(args.runs_dir) / args.run / "best.pt"
    else:
        checkpoint = ARTIFACTS_DIR / "best_model.pt"

    if not checkpoint.exists():
        print(f"no checkpoint at {checkpoint}")
        return 1

    model, payload = load_checkpoint(checkpoint)
    image_size = args.image_size or int(payload.get("image_size", 128))
    class_names = list(payload["class_names"])
    out_dir = Path(args.out_dir) if args.out_dir else OUTPUTS_DIR / f"eval_{args.split}"
    out_dir.mkdir(parents=True, exist_ok=True)

    paths = default_paths(args.data_root)
    dataset = LeafDataset(paths.resolve(args.split), image_size, class_names, training=False, cache=False)
    loader = make_loader(dataset, args.batch_size, shuffle=False, num_workers=0, seed=0)

    metrics, collected = evaluate_model(model, loader, class_names)
    metrics["checkpoint"] = str(checkpoint)
    metrics["split"] = args.split
    metrics["n_samples"] = len(dataset)

    print(f"\n=== {args.split.upper()} | checkpoint {checkpoint.name} ===")
    print(classification_report(collected["y_true"], collected["y_pred"],
                                target_names=class_names, zero_division=0))
    print(f"accuracy={metrics['accuracy']:.4f}  macro_f1={metrics['macro_f1']:.4f}  "
          f"weighted_f1={metrics['weighted_f1']:.4f}  kappa={metrics['cohen_kappa']:.4f}")

    plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                          out_dir / f"confusion_matrix_{args.split}.png",
                          title=f"{args.split} - counts")
    plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                          out_dir / f"confusion_matrix_{args.split}_normalised.png",
                          normalize="true", title=f"{args.split} - row-normalised")
    plot_confidence_histogram(collected, metrics, out_dir / f"confidence_{args.split}.png")
    if plot_misclassified(collected, class_names, out_dir / f"misclassified_{args.split}.png") is None:
        print("no misclassified samples in this split")

    write_json(out_dir / f"metrics_{args.split}.json", metrics)
    print(f"\nfigures and metrics written to {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
