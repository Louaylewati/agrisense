"""Stratified k-fold cross-validation over train+val.

The published split has only ~60 validation images, which is too noisy to select a
model on. Cross-validating over train+val gives a far more reliable estimate.

    python scripts/cross_validate.py --run effnet_b0_laststage --folds 5
"""

from __future__ import annotations

import argparse
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import DATA_ROOT, RESULTS_DIR, TrainConfig, default_paths  # noqa: E402
from src.data import build_fold_loaders  # noqa: E402
from src.evaluate import evaluate_model  # noqa: E402
from src.train import train  # noqa: E402
from src.utils import write_json  # noqa: E402


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--data-root", default=str(DATA_ROOT))
    parser.add_argument("--run-name", required=True)
    parser.add_argument("--folds", type=int, default=5)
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
    parser.add_argument("--dropout", type=float, default=0.3)
    parser.add_argument("--label-smoothing", type=float, default=0.05)
    parser.add_argument("--num-workers", type=int, default=0)
    parser.add_argument("--quiet", action="store_true")
    args = parser.parse_args(argv)

    paths = default_paths(args.data_root)
    train_dir = paths.resolve("train")
    val_dir = paths.resolve("val")
    classes = list(TrainConfig().resolved_classes())

    accuracies: list[float] = []
    macro_f1s: list[float] = []

    for fold in range(args.folds):
        cfg = TrainConfig(
            arch=args.arch, unfreeze=args.unfreeze, image_size=args.image_size,
            batch_size=args.batch_size, epochs=args.epochs, patience=args.patience,
            seed=args.seed, lr=args.lr, backbone_lr=args.backbone_lr,
            dropout=args.dropout, label_smoothing=args.label_smoothing,
            num_workers=args.num_workers, run_name=f"{args.run_name}_fold{fold}",
        )
        loaders = build_fold_loaders(cfg, train_dir, val_dir, n_splits=args.folds, fold=fold)
        if not args.quiet:
            print(f"\n===== fold {fold + 1}/{args.folds} =====")
            print(f"train={len(loaders['train'].dataset)} val={len(loaders['val'].dataset)}")

        result = train(cfg, loaders["train"], loaders["val"],
                       run_name=cfg.run_name, verbose=not args.quiet)

        from src.evaluate import load_checkpoint

        model, payload = load_checkpoint(result.checkpoint)
        metrics, _ = evaluate_model(model, loaders["val"], classes)
        accuracies.append(metrics["accuracy"])
        macro_f1s.append(metrics["macro_f1"])
        if not args.quiet:
            print(f"fold {fold + 1}: accuracy={metrics['accuracy']:.4f} "
                  f"macro_f1={metrics['macro_f1']:.4f}")

    summary = {
        "run_name": args.run_name,
        "arch": args.arch,
        "unfreeze": args.unfreeze,
        "image_size": args.image_size,
        "folds": args.folds,
        "accuracy_mean": round(statistics.mean(accuracies), 4),
        "accuracy_std": round(statistics.pstdev(accuracies), 4),
        "macro_f1_mean": round(statistics.mean(macro_f1s), 4),
        "macro_f1_std": round(statistics.pstdev(macro_f1s), 4),
        "accuracy_per_fold": accuracies,
        "macro_f1_per_fold": macro_f1s,
    }

    print("\n=== CROSS-VALIDATION SUMMARY ===")
    print(f"accuracy : {summary['accuracy_mean']:.4f} +/- {summary['accuracy_std']:.4f}")
    print(f"macro F1 : {summary['macro_f1_mean']:.4f} +/- {summary['macro_f1_std']:.4f}")
    print(f"per fold : {[round(a, 4) for a in accuracies]}")

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    out = write_json(RESULTS_DIR / f"{args.run_name}_cv.json", summary)
    print(f"\nwritten: {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())