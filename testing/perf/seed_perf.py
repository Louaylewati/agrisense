# Load-test data (piped into `manage.py shell` inside the perf backend container by run.sh).
#
# 20 farmers and 5 agronomists (one account per simulated user, so the production per-user rate
# limit of 120 requests/min applies to each), and 5,000 submissions over the last 90 days in every
# status, with diagnoses and corrections: the volume behind the list, search, filter and dashboard
# endpoints (EF-05.4). Rows are bulk-inserted; none is queued for the model.
import random
from datetime import timedelta
from io import BytesIO

from accounts.models import User
from core.models import Correction, Crop, Diagnosis, Disease, Region, Submission
from django.core.files.base import ContentFile
from django.core.files.storage import default_storage
from django.utils import timezone
from PIL import Image

TOTAL = 5000
PASSWORD_FARMER = "Perf-Farmer-Pass-2026"
PASSWORD_AGRONOMIST = "Perf-Agronomist-Pass-2026"
random.seed(2026)

farmers = []
for number in range(1, 21):
    user, created = User.objects.get_or_create(
        username=f"perf_farmer_{number:02d}",
        defaults={"email": f"perf_farmer_{number:02d}@example.com", "role": User.Role.FARMER},
    )
    if created:
        user.set_password(PASSWORD_FARMER)
        user.save()
    farmers.append(user)

agronomists = []
for number in range(1, 6):
    user, created = User.objects.get_or_create(
        username=f"perf_agronomist_{number}",
        defaults={"email": f"perf_agro_{number}@example.com", "role": User.Role.AGRONOMIST},
    )
    if created:
        user.set_password(PASSWORD_AGRONOMIST)
        user.save()
    agronomists.append(user)

if Submission.objects.count() >= TOTAL:
    print("Perf data already seeded.")
else:
    crops = list(Crop.objects.all())
    regions = [
        Region.objects.get_or_create(name=name, country="Tunisia")[0]
        for name in ("Nabeul", "Sfax", "Kairouan", "Bizerte", "Jendouba", "Sousse")
    ]
    diseases = list(Disease.objects.all())

    # One stored photo shared by every seeded row (the list endpoints never read the file).
    buffer = BytesIO()
    Image.new("RGB", (64, 64), color=(58, 128, 52)).save(buffer, format="PNG")
    photo = default_storage.save("submissions/perf/leaf.png", ContentFile(buffer.getvalue()))

    words = ["spots", "yellow edges", "white coating", "rust pustules", "dry leaves", "curling"]
    statuses = ["submitted"] * 5 + ["diagnosed"] * 30 + ["reviewed"] * 25 + ["closed"] * 40
    now = timezone.now()
    rows = []
    for index in range(TOTAL):
        rows.append(
            Submission(
                farmer=random.choice(farmers),
                crop=random.choice(crops),
                region=random.choice(regions),
                image=photo,
                description=f"Perf case {index}: {random.choice(words)} on {random.choice(words)}",
                latitude=round(random.uniform(33.0, 37.2), 6),
                longitude=round(random.uniform(8.5, 11.0), 6),
                status=random.choice(statuses),
            )
        )
    Submission.objects.bulk_create(rows, batch_size=1000)

    submissions = list(Submission.objects.filter(description__startswith="Perf case "))
    for submission in submissions:
        submission.submitted_at = now - timedelta(minutes=random.randint(0, 90 * 24 * 60))
        if submission.status == "closed":
            submission.closed_at = submission.submitted_at + timedelta(days=2)
    Submission.objects.bulk_update(submissions, ["submitted_at", "closed_at"], batch_size=1000)

    diagnoses = []
    for submission in submissions:
        if submission.status == "submitted":
            continue
        predicted = random.choice(diseases)
        confidence = round(random.uniform(0.4, 0.99), 4)
        rest = (1 - confidence) / 2
        diagnoses.append(
            Diagnosis(
                submission=submission,
                predicted_class=predicted.name,
                disease=predicted,
                confidence=confidence,
                scores={d.name: (confidence if d == predicted else rest) for d in diseases},
                advice=predicted.advice,
                model_version="perf-seed",
                inference_ms=random.uniform(40, 150),
            )
        )
    Diagnosis.objects.bulk_create(diagnoses, batch_size=1000)

    corrections = []
    for diagnosis in Diagnosis.objects.filter(
        submission__status__in=("reviewed", "closed"), model_version="perf-seed"
    ):
        verified = diagnosis.disease if random.random() < 0.8 else random.choice(diseases)
        corrections.append(
            Correction(
                diagnosis=diagnosis,
                agronomist=random.choice(agronomists),
                corrected_class=verified,
                notes="Seeded review.",
            )
        )
    Correction.objects.bulk_create(corrections, batch_size=1000)
    print(
        f"Seeded {len(submissions)} submissions, {len(diagnoses)} diagnoses, "
        f"{len(corrections)} corrections."
    )
