"""Contract smoke test: proves a shared checkpoint satisfies docs/CONTRACT.md.

Run this after receiving model weights from a training run:

    python scripts/smoke_contract.py --checkpoint artifacts/best_model.pt
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from src.config import DATA_ROOT  # noqa: E402
from src.infer import predict, warmup  # noqa: E402

REQUIRED_FIELDS = {
    "predicted_class", "confidence", "class_id",
    "scores", "model_version", "arch", "inference_ms",
}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--checkpoint", default=None)
    parser.add_argument("--image", default=None, help="a real leaf photo; a synthetic one is used if omitted")
    parser.add_argument("--json", action="store_true", help="print only the JSON response")
    args = parser.parse_args(argv)

    failures: list[str] = []

    if args.json:
        pass
    else:
        print("=== 1. warm-up ===")
        info = warmup(args.checkpoint)
        print(json.dumps(info, indent=2))

    if args.image:
        sample = Path(args.image)
    else:
        candidates = sorted((DATA_ROOT / "dummy" / "test").rglob("*.jpg"))
        if not candidates:
            print("no test image available; pass --image <path>")
            return 1
        sample = candidates[0]

    if not args.json:
        print(f"\n=== 2. predicting {sample.name} ===")

    from_path = predict(str(sample), checkpoint=args.checkpoint)
    from_bytes = predict(sample.read_bytes(), checkpoint=args.checkpoint)
    from_pil = predict(Image.open(sample), checkpoint=args.checkpoint)

    if args.json:
        print(json.dumps(from_path, indent=2))
        return 0

    print(json.dumps(from_path, indent=2))

    print("\n=== 3. contract checks ===")

    missing = REQUIRED_FIELDS - set(from_path)
    if missing:
        failures.append(f"missing fields: {sorted(missing)}")
    else:
        print(f"  [ok] all required fields present: {sorted(REQUIRED_FIELDS)}")

    if not 0.0 <= from_path["confidence"] <= 1.0:
        failures.append("confidence outside [0, 1]")
    else:
        print(f"  [ok] confidence in [0,1]: {from_path['confidence']}")

    total = sum(from_path["scores"].values())
    if abs(total - 1.0) > 0.02:
        failures.append(f"scores sum to {total}, expected ~1.0")
    else:
        print(f"  [ok] scores sum to {total:.4f}")

    if len(from_path["scores"]) != 3:
        failures.append(f"expected 3 classes, got {len(from_path['scores'])}")
    else:
        print(f"  [ok] 3 classes: {list(from_path['scores'])}")

    if abs(from_path["scores"][from_path["predicted_class"]] - from_path["confidence"]) > 1e-6:
        failures.append("confidence does not match the winning score")
    else:
        print("  [ok] confidence matches the winning score")

    for label, other in (("bytes", from_bytes), ("PIL", from_pil)):
        if other["predicted_class"] != from_path["predicted_class"]:
            failures.append(f"{label} input disagreed on predicted_class")
        elif abs(other["confidence"] - from_path["confidence"]) > 1e-4:
            failures.append(f"{label} input disagreed on confidence")
        else:
            print(f"  [ok] {label} input gives the same result")

    grey = Image.fromarray(np.full((80, 60), 128, dtype=np.uint8))
    grey_result = predict(grey, checkpoint=args.checkpoint)
    print(f"  [ok] greyscale edge case handled -> {grey_result['predicted_class']} "
          f"({grey_result['confidence']})")

    print("\n=== 4. result ===")
    if failures:
        for failure in failures:
            print(f"  FAIL: {failure}")
        return 1
    print("  all contract checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())