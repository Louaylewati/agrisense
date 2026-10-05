"""Train one configuration from the command line.

Examples
--------
Synthetic data, fast sanity run:
    python scripts/train.py --run-name dummy_effnet --epochs 5

Real data, recommended starting point:
    python scripts/train.py --run-name effnet_b0_laststage --arch efficientnet_b0 --epochs 30

Frozen-head baseline for the ablation table:
    python scripts/train.py --run-name effnet_b0_frozen --unfreeze none --epochs 30
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import DATA_ROOT, RESULTS_DIR, TrainConfig, default_paths  # noqa: E402
from src.evaluate import (  # noqa: E402
    plot_confidence_histogram,
    plot_confusion_matrix,
    plot_misclassified,
    plot_training_history,
    print_report,
)
from src.train import train_from_directories  # noqa: E402
from src.utils import write_json  # noqa: E402


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--data-root", default=str(DATA_ROOT))
    parser.add_argument("--run-name", default="run")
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
    parser.add_argument("--label-smoothing", type=float, default=0.05)
    parser.add_argument("--num-workers", type=int, default=0)
    parser.add_argument("--device", default="auto")
    parser.add_argument("--no-cache", action="store_true", help="read images from disk each time")
    parser.add_argument("--no-test", action="store_true", help="skip test evaluation")
    parser.add_argument("--no-channels-last", action="store_true")
    parser.add_argument("--quiet", action="store_true")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)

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
        label_smoothing=args.label_smoothing,
        num_workers=args.num_workers,
        use_cache=not args.no_cache,
        channels_last=not args.no_channels_last,
        run_name=args.run_name,
    )

    paths = default_paths(args.data_root)
    train_dir = paths.resolve("train")
    val_dir = paths.resolve("val")
    test_dir = None if args.no_test else paths.resolve("test")

    print(f"data root : {paths.root}")
    print(f"  train   : {train_dir}")
    print(f"  val     : {val_dir}")
    print(f"  test    : {test_dir if test_dir else '(skipped)'}")

    result = train_from_directories(cfg, train_dir, val_dir, test_dir, verbose=not args.quiet)
    run_dir = Path(result.run_dir)

    write_json(run_dir / "result.json", result.to_dict())
    plot_training_history([vars(r) for r in result.history], run_dir / "history.png")

    if result.test_metrics:
        metrics = result.test_metrics
        print("\n=== TEST METRICS ===")
        print(f"accuracy    : {metrics['accuracy']:.4f}")
        print(f"macro F1    : {metrics['macro_f1']:.4f}")
        print(f"weighted F1 : {metrics['weighted_f1']:.4f}")
        print(f"kappa       : {metrics['cohen_kappa']:.4f}")
        print("\nper class:")
        for name, stats in metrics["per_class"].items():
            print(f"  {name:10s} P={stats['precision']:.3f} R={stats['recall']:.3f} "
                  f"F1={stats['f1']:.3f} n={stats['support']}")

        class_names = list(cfg.resolved_classes())
        plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                              run_dir / "confusion_matrix.png",
                              title=f"{result.run_name} - test confusion matrix (counts)")
        plot_confusion_matrix(metrics["confusion_matrix"], class_names,
                              run_dir / "confusion_matrix_normalised.png",
                              normalize="true",
                              title=f"{result.run_name} - test confusion matrix (row-normalised)")
        RESULTS_DIR.mkdir(parents=True, exist_ok=True)
        write_json(RESULTS_DIR / f"{result.run_name}.json", result.to_dict())
        print(f"\nfigures + metrics: {run_dir}")

    print(f"\ncheckpoint: {result.checkpoint}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())