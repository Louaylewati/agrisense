"""Promote a run checkpoint to artifacts/best_model.pt so src/infer.py can load it.

    python scripts/promote_model.py --run dummy_effnet
    python -c "from src.infer import predict; print(predict('some_leaf.jpg'))"
"""

from __future__ import annotations

import argparse
import sys
from datetime import datetime, timezone
from pathlib import Path

import torch

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import ARTIFACTS_DIR, OUTPUTS_DIR  # noqa: E402


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--run", required=True, help="run name under outputs/runs/")
    parser.add_argument("--runs-dir", default=str(OUTPUTS_DIR / "runs"))
    parser.add_argument("--artifacts-dir", default=str(ARTIFACTS_DIR))
    args = parser.parse_args(argv)

    source = Path(args.runs_dir) / args.run / "best.pt"
    if not source.exists():
        print(f"no checkpoint at {source}")
        print("available runs:")
        runs = Path(args.runs_dir)
        if runs.is_dir():
            for candidate in sorted(p.name for p in runs.iterdir() if p.is_dir()):
                print(f"  {candidate}")
        return 1

    payload = torch.load(source, map_location="cpu", weights_only=False)
    payload["version"] = f"{args.run}-{datetime.now(tz=timezone.utc).strftime('%Y%m%d')}"
    payload["trained_at"] = datetime.now(tz=timezone.utc).isoformat()

    target_dir = Path(args.artifacts_dir)
    target_dir.mkdir(parents=True, exist_ok=True)
    target = target_dir / "best_model.pt"
    torch.save(payload, target)

    size_mb = target.stat().st_size / 1024 / 1024
    print(f"promoted {source} -> {target} ({size_mb:.1f} MB)")
    print(f"  version       : {payload['version']}")
    print(f"  arch          : {payload['arch']}")
    print(f"  classes       : {payload['class_names']}")
    print(f"  image_size    : {payload.get('image_size')}")
    print(f"  epoch         : {payload.get('epoch')}")
    print(f"  val_accuracy  : {payload.get('val_accuracy')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())