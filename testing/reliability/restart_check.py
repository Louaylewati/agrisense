"""REL-7: data survives a restart of every container (ISO 25010 6.5 reliability).

Run by `testing/run.sh reliability` in two phases around a full `docker compose down` + `up`
(containers destroyed and recreated, named volumes kept):

    python restart_check.py before STATE.json   # writes the case data, records what to expect
    python restart_check.py after  STATE.json   # signs in again and checks it is all still there

`before` creates, through the API only:
  * case A: a photo, diagnosed by the worker, reviewed (corrected) by an agronomist, with a
    chat message, i.e. rows in every table plus a file in the media volume;
  * case B: a photo sent while the worker is stopped, so its diagnosis task is still queued at
    the moment of the restart.

`after` checks that both accounts can sign in, case A comes back identical (status, verified
label, correction notes, message, and the photo's bytes by SHA-256) and that case B, whose task
was queued before the restart, gets diagnosed afterwards: nothing in flight is lost.
"""

from __future__ import annotations

import hashlib
import json
import sys
import time
from pathlib import Path

import requests

BASE = "http://localhost:8090/api"
LEAF = (
    Path(__file__).resolve().parent.parent / "stack" / "fixtures" / "leaf.png"
).read_bytes()
FARMER = ("rel_farmer", "Rel-Farmer-Pass-2026")
AGRONOMIST = ("rel_agronomist", "Rel-Agronomist-Pass-2026")
NOTES = "REL-7: white coating, corrected before the restart."
MESSAGE = "REL-7: message written before the restart."


def session(account):
    username, password = account
    response = requests.post(
        f"{BASE}/auth/token/",
        json={"identifier": username, "password": password},
        timeout=10,
    )
    response.raise_for_status()
    s = requests.Session()
    s.headers["Authorization"] = f"Bearer {response.json()['access']}"
    return s


def get(s, path):
    response = s.get(f"{BASE}{path}", timeout=10)
    response.raise_for_status()
    return response


def wait_for_status(s, pk, wanted, seconds=90):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        status = get(s, f"/submissions/{pk}/").json()["status"]
        if status == wanted:
            return True
        time.sleep(2)
    return False


def upload(s, crop_id, description):
    response = s.post(
        f"{BASE}/submissions/",
        data={"crop": crop_id, "description": description},
        files={"image": ("leaf.png", LEAF, "image/png")},
        timeout=30,
    )
    response.raise_for_status()
    return response.json()["id"]


def results(data):
    return data["results"] if isinstance(data, dict) and "results" in data else data


def photo_hash(s, pk):
    return hashlib.sha256(get(s, f"/submissions/{pk}/image/").content).hexdigest()


def before(state_path: Path, phase: str):
    farmer, agronomist = session(FARMER), session(AGRONOMIST)
    crop_id = results(get(farmer, "/crops/").json())[0]["id"]

    if phase == "case-a":
        case_a = upload(farmer, crop_id, "REL-7 case A")
        if not wait_for_status(farmer, case_a, "diagnosed"):
            sys.exit("case A was not diagnosed by the worker")
        diseases = results(get(agronomist, "/diseases/").json())
        predicted = get(farmer, f"/submissions/{case_a}/").json()["diagnosis"][
            "predicted_class"
        ]
        corrected = next(d for d in diseases if d["name"] != predicted)
        agronomist.post(
            f"{BASE}/submissions/{case_a}/review/",
            json={"corrected_class": corrected["id"], "notes": NOTES},
            timeout=10,
        ).raise_for_status()
        farmer.post(
            f"{BASE}/submissions/{case_a}/messages/", json={"body": MESSAGE}, timeout=10
        ).raise_for_status()
        state = {
            "crop_id": crop_id,
            "case_a": {
                "id": case_a,
                "status": "reviewed",
                "verified_label": corrected["name"],
                "photo_sha256": photo_hash(farmer, case_a),
            },
        }
    else:  # case-b: the worker is stopped by run.sh before this phase
        state = json.loads(state_path.read_text())
        case_b = upload(farmer, state["crop_id"], "REL-7 case B")
        status = get(farmer, f"/submissions/{case_b}/").json()["status"]
        if status != "submitted":
            sys.exit(f"case B should wait for the stopped worker, got {status!r}")
        state["case_b"] = {"id": case_b, "photo_sha256": photo_hash(farmer, case_b)}

    state_path.write_text(json.dumps(state, indent=2))
    print(f"before ({phase}): {json.dumps(state)}")


def after(state_path: Path):
    expected = json.loads(state_path.read_text())
    checks = []

    def check(name, ok, detail=""):
        checks.append({"check": name, "ok": bool(ok), "detail": detail})
        print(
            f"  [{'PASS' if ok else 'FAIL'}] {name}" + (f": {detail}" if detail else "")
        )

    try:
        farmer, agronomist = session(FARMER), session(AGRONOMIST)
        check("both accounts sign in after the restart", True)
    except requests.RequestException as error:
        check("both accounts sign in after the restart", False, str(error))
        return finish(state_path, checks)

    a = expected["case_a"]
    case_a = get(farmer, f"/submissions/{a['id']}/").json()
    correction = (case_a.get("diagnosis") or {}).get("correction") or {}
    check("case A: status kept", case_a["status"] == a["status"], case_a["status"])
    check("case A: diagnosis kept", bool(case_a.get("diagnosis")))
    check(
        "case A: verified label kept",
        case_a.get("verified_label") == a["verified_label"],
        str(case_a.get("verified_label")),
    )
    check("case A: correction notes kept", correction.get("notes") == NOTES)
    bodies = [
        m["body"]
        for m in results(get(agronomist, f"/submissions/{a['id']}/messages/").json())
    ]
    check("case A: chat message kept", MESSAGE in bodies)
    check(
        "case A: photo identical (SHA-256)",
        photo_hash(farmer, a["id"]) == a["photo_sha256"],
    )

    b = expected["case_b"]
    check(
        "case B: photo identical (SHA-256)",
        photo_hash(farmer, b["id"]) == b["photo_sha256"],
    )
    check(
        "case B: diagnosis queued before the restart is done after it",
        wait_for_status(farmer, b["id"], "diagnosed"),
        get(farmer, f"/submissions/{b['id']}/").json()["status"],
    )
    return finish(state_path, checks)


def finish(state_path: Path, checks):
    passed = sum(c["ok"] for c in checks)
    summary = {"passed": passed, "total": len(checks), "checks": checks}
    state_path.with_name("rel7-result.json").write_text(json.dumps(summary, indent=2))
    print(f"REL-7: {passed}/{len(checks)} checks passed")
    return 0 if passed == len(checks) else 1


if __name__ == "__main__":
    mode, state_file = sys.argv[1], Path(sys.argv[2])
    if mode == "before":
        before(state_file, sys.argv[3])
    else:
        sys.exit(after(state_file))
