from django.db import migrations

CROPS = (
    ("Bean", "Legume"),
    ("Cucumber", "Vegetable"),
    ("Grape", "Fruit"),
    ("Tomato", "Vegetable"),
    ("Wheat", "Cereal"),
)

# The three classes the current model predicts (apps/ml/src/__init__.py CLASSES).
DISEASES = (
    (
        "Healthy",
        (
            "No disease detected. Keep monitoring the crop and maintain regular irrigation "
            "and nutrition."
        ),
        ("Bean", "Cucumber", "Grape", "Tomato", "Wheat"),
    ),
    (
        "Powdery",
        (
            "Powdery mildew: remove badly infected leaves, improve air flow between plants, "
            "avoid overhead watering, and apply a sulfur- or potassium bicarbonate-based "
            "fungicide if it spreads."
        ),
        ("Bean", "Cucumber", "Grape", "Tomato", "Wheat"),
    ),
    (
        "Rust",
        (
            "Rust: remove and destroy infected leaves, keep foliage dry, rotate crops next "
            "season, and treat with a registered fungicide early if pustules spread."
        ),
        ("Bean", "Wheat"),
    ),
)


def seed(apps, schema_editor):
    Crop = apps.get_model("core", "Crop")
    Disease = apps.get_model("core", "Disease")
    crops = {
        name: Crop.objects.get_or_create(name=name, defaults={"category": category})[0]
        for name, category in CROPS
    }
    for name, advice, crop_names in DISEASES:
        disease, _ = Disease.objects.get_or_create(name=name, defaults={"advice": advice})
        disease.crops.add(*(crops[crop] for crop in crop_names))


class Migration(migrations.Migration):

    dependencies = [
        ("core", "0002_domain_model"),
    ]

    operations = [
        migrations.RunPython(seed, migrations.RunPython.noop),
    ]
