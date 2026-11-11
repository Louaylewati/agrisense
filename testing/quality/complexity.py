"""Cyclomatic complexity of the Python code (ISO 25010 6.7 maintainability).

Uses Ruff's McCabe rule (C901) with threshold 0, so every function is reported with its
complexity; the result is summarised and checked against the usual limit of 10.

    python testing/quality/complexity.py OUT_DIR      # (testing/run.sh quality)
Writes OUT_DIR/complexity.json and OUT_DIR/complexity.txt; exits 1 if a function is above 10.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RUFF = ROOT / "apps" / "backend" / "venv" / "bin" / "ruff"
LIMIT = 10
TARGETS = {"backend": "apps/backend", "ml": "apps/ml/src"}
LINE = re.compile(r"^(?P<file>[^:]+):(?P<line>\d+):\d+: C901 `(?P<name>[^`]+)` is too complex \((?P<cc>\d+) > 0\)")


def measure(path: str) -> list[dict]:
    output = subprocess.run(
        [str(RUFF), "check", "--select", "C901", "--config", "lint.mccabe.max-complexity=0",
         "--exclude", "venv,migrations,tests.py,tests", "--output-format", "concise",
         "--no-cache", path],
        cwd=ROOT, capture_output=True, text=True,
    ).stdout
    rows = []
    for line in output.splitlines():
        match = LINE.match(line)
        if match:
            rows.append({**match.groupdict(), "line": int(match["line"]), "cc": int(match["cc"])})
    return rows


def grade(cc: int) -> str:
    # The usual A-F bands (radon / McCabe): A 1-5, B 6-10, C 11-20, D 21-30, E 31-40, F 41+.
    return "A" if cc <= 5 else "B" if cc <= 10 else "C" if cc <= 20 else "D" if cc <= 30 else "E" if cc <= 40 else "F"


def main(out: Path) -> int:
    report, lines, over = {}, [], []
    for part, path in TARGETS.items():
        rows = measure(path)
        values = [r["cc"] for r in rows]
        grades = Counter(grade(v) for v in values)
        top = sorted(rows, key=lambda r: -r["cc"])[:5]
        over += [r for r in rows if r["cc"] > LIMIT]
        report[part] = {
            "functions": len(values),
            "average": round(sum(values) / len(values), 2) if values else 0,
            "max": max(values, default=0),
            "grades": {g: grades.get(g, 0) for g in "ABCDEF"},
            "most_complex": top,
        }
        lines.append(
            f"{part}: {len(values)} functions, average {report[part]['average']}, "
            f"max {report[part]['max']}, grades "
            + " ".join(f"{g}={grades.get(g, 0)}" for g in "ABCDEF")
        )
        lines += [f"    {r['cc']:>3}  {r['name']}  ({r['file']}:{r['line']})" for r in top]
    report["limit"] = LIMIT
    report["above_limit"] = over
    lines.append(f"{len(over)} function(s) above {LIMIT}")
    (out / "complexity.json").write_text(json.dumps(report, indent=2))
    (out / "complexity.txt").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 1 if over else 0


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1])))
