"""Load test of AgriSense (ISO 25010 6.2 performance efficiency, EF-05.4).

Requirement: with 20 simultaneous users, the 95th percentile response time of every read
endpoint stays under 500 ms, with no failed request. Uploads are measured and reported, not held
to the 500 ms target (they include the photo transfer and image re-encoding).

    locust -f testing/perf/locustfile.py --host http://localhost:8090 \
        --headless -u 20 -r 5 -t 3m --html report.html --csv stats

testing/run.sh perf starts the Docker stack (gunicorn + PostgreSQL + nginx + worker), seeds it
with 5,000 submissions, runs this file and checks the result. Users sign in with the mobile flow
(Bearer tokens); each simulated user has its own account, so the production per-user rate limit
(120 requests/min) applies unchanged.
"""

import itertools
import json
import os
import random
from pathlib import Path

from locust import HttpUser, between, events, task

TARGET_P95_MS = 500
LEAF = (Path(__file__).resolve().parent.parent / "stack" / "fixtures" / "leaf.png").read_bytes()
SUMMARY = os.environ.get("PERF_SUMMARY", "")

_farmers = itertools.cycle(f"perf_farmer_{n:02d}" for n in range(1, 21))
_agronomists = itertools.cycle(f"perf_agronomist_{n}" for n in range(1, 6))


class SignedInUser(HttpUser):
    abstract = True
    wait_time = between(1, 3)
    password = ""

    def sign_in(self, username):
        response = self.client.post(
            "/api/auth/token/",
            json={"identifier": username, "password": self.password},
            name="POST /api/auth/token/ (sign-in)",
        )
        response.raise_for_status()
        self.client.headers["Authorization"] = f"Bearer {response.json()['access']}"
        self.username = username

    def open_one(self, results):
        if results:
            submission = random.choice(results)
            self.client.get(f"/api/submissions/{submission['id']}/", name="GET /api/submissions/[id]/")
            return submission
        return None


class Farmer(SignedInUser):
    """A farmer checking their history, reading answers, and sometimes sending a photo."""

    fixed_count = 15
    password = "Perf-Farmer-Pass-2026"

    def on_start(self):
        self.sign_in(next(_farmers))
        self.mine = []
        crops = self.client.get("/api/crops/", name="GET /api/crops/").json()
        self.crop_id = str(next(c["id"] for c in crops if c["name"] == "Bean"))

    @task(5)
    def history(self):
        page = random.choice([1, 1, 1, 2])
        response = self.client.get(
            f"/api/submissions/?page={page}", name="GET /api/submissions/ (farmer history)"
        )
        if response.ok:
            self.mine = response.json()["results"]

    @task(3)
    def open_a_case(self):
        self.open_one(self.mine)

    @task(2)
    def read_the_chat(self):
        if self.mine:
            submission = random.choice(self.mine)
            self.client.get(
                f"/api/submissions/{submission['id']}/messages/",
                name="GET /api/submissions/[id]/messages/",
            )

    @task(1)
    def upload_a_photo(self):
        self.client.post(
            "/api/submissions/",
            data={"crop": self.crop_id, "description": "Load-test upload"},
            files={"image": ("leaf.png", LEAF, "image/png")},
            name="POST /api/submissions/ (upload)",
        )


class Agronomist(SignedInUser):
    """An agronomist working the review queue and watching the dashboard."""

    fixed_count = 5
    password = "Perf-Agronomist-Pass-2026"

    def on_start(self):
        self.sign_in(next(_agronomists))
        self.queue = []

    @task(4)
    def review_queue(self):
        response = self.client.get(
            "/api/submissions/?status=diagnosed&ordering=diagnosis__confidence",
            name="GET /api/submissions/ (queue, filtered + ordered)",
        )
        if response.ok:
            self.queue = response.json()["results"]

    @task(2)
    def search(self):
        term = random.choice(["spots", "yellow", "coating", "rust", "perf_farmer_07", "Bean"])
        self.client.get(f"/api/submissions/?search={term}", name="GET /api/submissions/?search=")

    @task(2)
    def open_a_case(self):
        self.open_one(self.queue)

    @task(2)
    def dashboard(self):
        self.client.get("/api/stats/", name="GET /api/stats/")

    @task(1)
    def dashboard_last_week(self):
        self.client.get(
            "/api/stats/?submitted_after=2026-11-04&status=closed", name="GET /api/stats/ (filtered)"
        )

    @task(1)
    def map(self):
        self.client.get("/api/map/", name="GET /api/map/")

    @task(1)
    def model_performance(self):
        self.client.get("/api/model-performance/", name="GET /api/model-performance/")


@events.quitting.add_listener
def check_requirement(environment, **_kwargs):
    """Fails the run (exit code 1) if a read endpoint's p95 is 500 ms or more, or any request fails."""
    stats = environment.stats
    rows = []
    breaches = []
    for entry in sorted(stats.entries.values(), key=lambda e: e.name):
        p95 = entry.get_response_time_percentile(0.95)
        is_read = entry.method == "GET"
        rows.append(
            {
                "name": entry.name,
                "requests": entry.num_requests,
                "failures": entry.num_failures,
                "median_ms": entry.median_response_time,
                "p95_ms": p95,
                "max_ms": round(entry.max_response_time or 0),
                "target": f"p95 < {TARGET_P95_MS} ms" if is_read else "measured",
                "met": (p95 < TARGET_P95_MS) if is_read else None,
            }
        )
        if is_read and p95 >= TARGET_P95_MS:
            breaches.append(f"{entry.name}: p95 {p95} ms")
    total = stats.total
    summary = {
        "users": environment.parsed_options.num_users if environment.parsed_options else None,
        "requests": total.num_requests,
        "failures": total.num_failures,
        "requests_per_second": round(total.total_rps, 1),
        "p95_all_ms": total.get_response_time_percentile(0.95),
        "breaches": breaches,
        "endpoints": rows,
    }
    if SUMMARY:
        Path(SUMMARY).write_text(json.dumps(summary, indent=2))
    if total.num_failures or breaches or not total.num_requests:
        environment.process_exit_code = 1
        print(f"REQUIREMENT NOT MET: {total.num_failures} failed requests; {breaches or 'no p95 breach'}")
    else:
        environment.process_exit_code = 0
        print(f"REQUIREMENT MET: every read endpoint p95 < {TARGET_P95_MS} ms, 0 failures.")
