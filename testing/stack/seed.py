# Seed data for the E2E and API test runs (piped into `manage.py shell` by start-backend.sh).
#
# The pending submissions are created directly, without queuing a diagnosis, so they stay
# "submitted" for the whole run: that is the only state in which a farmer may edit or delete one
# (business rule 8), and the real worker would otherwise diagnose a fresh upload in a second.
from pathlib import Path

from django.core.files import File

from accounts.models import User
from core.models import Crop, Region, Submission

farmer = User.objects.get(username="e2e_farmer")
bean = Crop.objects.get(name="Bean")
nabeul, _ = Region.objects.get_or_create(name="Nabeul", country="Tunisia")
photo = Path("../../testing/stack/fixtures/leaf.png").resolve()

# One pair per browser project (E2E) and one for the Newman collection ("api").
for browser in ("chromium", "firefox", "webkit", "api"):
    for purpose in ("edit", "delete"):
        with photo.open("rb") as image:
            submission = Submission(farmer=farmer, crop=bean, description=f"E2E pending {purpose} {browser}")
            submission.image.save(f"e2e-{purpose}-{browser}.png", File(image), save=True)

print(f"Seeded {Submission.objects.count()} pending submissions.")

# A second farmer with a case of their own: the first farmer must never reach it (rule 1).
other = User.objects.create_user(
    "e2e_other_farmer", email="e2e_other@example.com", password="E2e-Other-Pass-2026", role="farmer"
)
with photo.open("rb") as image:
    case = Submission(farmer=other, crop=bean, description="E2E other farmer's private case")
    case.image.save("e2e-other.png", File(image), save=True)

# A reviewed case with a low-confidence diagnosis and a correction, so the accessibility audit
# always sees those states (low-confidence warning, agronomist feedback, "Reviewed" badge).
from core.models import Correction, Diagnosis, Disease  # noqa: E402

agronomist = User.objects.get(username="e2e_agronomist")
with photo.open("rb") as image:
    reviewed = Submission(
        farmer=farmer, crop=bean, region=nabeul, description="E2E reviewed low-confidence case"
    )
    reviewed.image.save("e2e-reviewed.png", File(image), save=True)
rust, powdery = Disease.objects.get(name="Rust"), Disease.objects.get(name="Powdery")
diagnosis = Diagnosis.objects.create(
    submission=reviewed, predicted_class="Rust", disease=rust, confidence=0.48,
    scores={"Rust": 0.48, "Powdery": 0.4, "Healthy": 0.12}, advice=rust.advice,
    model_version="e2e-seed", inference_ms=50,
)
Correction.objects.create(
    diagnosis=diagnosis, agronomist=agronomist, corrected_class=powdery, notes="White coating, not rust."
)
reviewed.status = Submission.Status.REVIEWED
reviewed.save(update_fields=("status",))

# Volume for the list endpoints: pagination (20 per page), search and ordering.
for number in range(1, 26):
    with photo.open("rb") as image:
        bulk = Submission(farmer=other, crop=bean, description=f"API bulk case {number:02d}")
        bulk.image.save(f"e2e-bulk-{number}.png", File(image), save=True)

print(f"Seed complete: {Submission.objects.count()} submissions.")
