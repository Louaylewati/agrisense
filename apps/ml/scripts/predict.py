"""Classify one photo with the full leaf / soil / tree hierarchy.

Examples (from apps/ml)::

    python scripts/predict.py path\\to\\photo.jpg
    python scripts/predict.py path\\to\\photo.jpg --subject soil
    python scripts/predict.py path\\to\\photo.jpg --json

Without ``--subject`` the scene model routes the photo automatically.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.hierarchy import predict_hierarchical  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, help="photo to classify")
    parser.add_argument(
        "--subject",
        choices=["leaf", "soil", "tree"],
        help="skip scene routing and use this branch directly",
    )
    parser.add_argument("--device", default="cpu", help="cpu, cuda or auto")
    parser.add_argument("--json", action="store_true", help="print raw JSON")
    args = parser.parse_args()

    if not args.image.is_file():
        parser.error(f"not a file: {args.image}")

    result = predict_hierarchical(args.image, subject=args.subject, device=args.device)
    if args.json:
        print(json.dumps(result, indent=2))
        return 0

    print(f"image     : {args.image}")
    if "subject_confidence" in result:
        print(
            f"subject   : {result['subject_display']} "
            f"({result['subject_confidence'] * 100:.1f}%)"
        )
    else:
        print(f"subject   : {result['subject_display']} (forced)")
    print(
        f"condition : {result['condition']} "
        f"({(result['condition_confidence'] or 0.0) * 100:.1f}%) "
        f"[{result['condition_task']}]"
    )
    for name, entry in result["attributes"].items():
        print(f"  {name:15s} -> {entry['label']:10s} {entry['confidence'] * 100:5.1f}%")
    if result["missing_tasks"]:
        print(f"missing   : {', '.join(result['missing_tasks'])}")
    print(f"time      : {result['inference_ms']:.0f} ms")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
