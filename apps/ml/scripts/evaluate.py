"""Standalone evaluation of a saved checkpoint: metrics, confusion matrix, error analysis.

    python scripts/evaluate.py --run dummy_effnet
    python scripts/evaluate.py --checkpoint artifacts/best_model.pt --split test
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import DATA_ROOT, TrainConfig, default_paths  # noqa: E402
from src.data import build_loaders  # noqa: E402
from src.evaluate import (  # noqa: E402
    evaluate_model,
    load_checkpoint,
    plot_confidence_histogram,
    plot_confusion_matrix,
    plot_misclassified,
    print_report,
)
from src.utils import configure_runtime, write_json  # noqa: E402


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--checkpoint", default=None)
    parser.add_argument("--run", default=None, help="run name under outputs/runs/")
    parser.add_argument("--runs-dir", default=str(Path(__file__).resolve().parent.parent / "outputs" / "runs"))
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
        checkpoint = Path(__file__).resolve().parent.parent / "artifacts" / "best_model.pt"

    if not checkpoint.exists():
        print(f"no checkpoint at {checkpoint}")
        return 1

    model, payload = load_checkpoint(checkpoint)
    image_size = args.image_size or int(payload.get("image_size", 128))
    class_names = list(payload["class_names"])
    out_dir = Path(args.out_dir) if args.out_dir else checkpoint.parent / f"eval_{args.split}"
    out_dir.mkdir(parents=True, exist_ok=True)

    paths = default_paths(args.data_root)
    cfg = TrainConfig(image_size=image_size, batch_size=args.batch_size, class_names=class_names)
    loaders = build_loaders(cfg, paths.resolve("train"), paths.resolve("val"), paths.resolve("test"))

    loader = loaders[args.split]
    metrics, collected = evaluate_model(model, loader, class_names)
    metrics["checkpoint"] = str(checkpoint)
    metrics["split"] = args.split
    metrics["n_samples"] = len(loader.dataset)

    print(f"\n=== {args.split.upper()} | checkpoint {checkpoint.name} ===")
    print_report(metrics, class_names, collected["y_true"], collected["y_pred"])
    print(f"accuracy={metrics['accuracy']:.4f}  macro_f1={metrics['macro_f1']:.4f}  "
          f"weighted_f1={metrics['weighted_f1']:.4f}  kappa={metrics['cohen_kappa']:.4f}")

    plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                          out_dir / f"confusion_matrix_{args.split}.png",
                          title=f"{args.split} - counts")
    plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                          out_dir / f"confusion_matrix_{args.split}_normalised.png",
                          normalize="true", title=f"{args.split} - row-normalised")
    plot_confidence_histogram(collected, metrics, out_dir / f"confidence_{args.split}.png")
    grid = plot_misclassified(collected, class_names, out_dir / f"misclassified_{args.split}.png")
    if grid is None:
        print("no misclassified samples in this split")

    write_json(out_dir / f"metrics_{args.split}.json", metrics)
    print(f"\nfigures and metrics written to {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())