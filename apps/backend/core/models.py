from auditlog.registry import auditlog
from django.conf import settings
from django.core.exceptions import ValidationError
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models


class Crop(models.Model):
    name = models.CharField(max_length=100, unique=True)
    category = models.CharField(max_length=100, blank=True)

    class Meta:
        ordering = ("name",)

    def __str__(self):
        return self.name


class Region(models.Model):
    name = models.CharField(max_length=100)
    country = models.CharField(max_length=100)

    class Meta:
        ordering = ("country", "name")
        constraints = [
            models.UniqueConstraint(fields=("name", "country"), name="unique_region_per_country"),
        ]

    def __str__(self):
        return f"{self.name}, {self.country}"


class Disease(models.Model):
    """A class the model can predict (or an agronomist can assign), with advice text."""

    name = models.CharField(max_length=100, unique=True)
    advice = models.TextField(blank=True, max_length=5000)
    crops = models.ManyToManyField(Crop, related_name="diseases", blank=True)

    class Meta:
        ordering = ("name",)

    def __str__(self):
        return self.name


class Submission(models.Model):
    class Status(models.TextChoices):
        SUBMITTED = "submitted", "Submitted"
        DIAGNOSED = "diagnosed", "Diagnosed"
        REVIEWED = "reviewed", "Reviewed"
        CLOSED = "closed", "Closed"

    # Business rule 4: status only advances one step at a time, in this order.
    STATUS_ORDER = (Status.SUBMITTED, Status.DIAGNOSED, Status.REVIEWED, Status.CLOSED)

    farmer = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="submissions",
    )
    crop = models.ForeignKey(Crop, on_delete=models.PROTECT, related_name="submissions")
    region = models.ForeignKey(
        Region,
        on_delete=models.PROTECT,
        related_name="submissions",
        null=True,
        blank=True,
    )
    image = models.ImageField(upload_to="submissions/%Y/%m/")
    description = models.TextField(blank=True, max_length=5000)
    latitude = models.DecimalField(
        max_digits=9,
        decimal_places=6,
        null=True,
        blank=True,
        validators=[MinValueValidator(-90), MaxValueValidator(90)],
    )
    longitude = models.DecimalField(
        max_digits=9,
        decimal_places=6,
        null=True,
        blank=True,
        validators=[MinValueValidator(-180), MaxValueValidator(180)],
    )
    status = models.CharField(
        max_length=16,
        choices=Status.choices,
        default=Status.SUBMITTED,
        db_index=True,
    )
    prediction_error = models.CharField(max_length=1000, blank=True)
    submitted_at = models.DateTimeField(auto_now_add=True, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)
    closed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ("-submitted_at",)

    def __str__(self):
        return f"{self.crop} submission #{self.pk} from {self.farmer.username}"

    def advance_to(self, new_status):
        current = self.STATUS_ORDER.index(self.status)
        target = self.STATUS_ORDER.index(new_status)
        if target != current + 1:
            raise ValidationError(
                f"A {self.get_status_display().lower()} submission cannot move to "
                f"{Submission.Status(new_status).label.lower()}."
            )
        self.status = new_status


class Diagnosis(models.Model):
    submission = models.OneToOneField(
        Submission,
        on_delete=models.CASCADE,
        related_name="diagnosis",
    )
    predicted_class = models.CharField(max_length=100)
    disease = models.ForeignKey(
        Disease,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="diagnoses",
    )
    confidence = models.FloatField(validators=[MinValueValidator(0), MaxValueValidator(1)])
    scores = models.JSONField(default=dict, blank=True)
    advice = models.TextField(blank=True, max_length=5000)
    model_version = models.CharField(max_length=100)
    inference_ms = models.FloatField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        verbose_name_plural = "diagnoses"

    def __str__(self):
        return f"{self.predicted_class} ({self.confidence:.0%}) for submission #{self.submission_id}"


class Correction(models.Model):
    diagnosis = models.OneToOneField(
        Diagnosis,
        on_delete=models.CASCADE,
        related_name="correction",
    )
    agronomist = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="corrections",
    )
    corrected_class = models.ForeignKey(
        Disease,
        on_delete=models.PROTECT,
        related_name="corrections",
    )
    notes = models.TextField(blank=True, max_length=5000)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self):
        return f"{self.corrected_class} for diagnosis #{self.diagnosis_id}"

    @property
    def confirms_prediction(self):
        return self.corrected_class.name == self.diagnosis.predicted_class


class Message(models.Model):
    """A chat message between the farmer and the agronomists about one submission."""

    submission = models.ForeignKey(Submission, on_delete=models.CASCADE, related_name="messages")
    sender = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="messages",
    )
    body = models.TextField(max_length=2000)
    created_at = models.DateTimeField(auto_now_add=True, db_index=True)

    class Meta:
        ordering = ("created_at", "id")

    def __str__(self):
        return f"Message #{self.pk} on submission #{self.submission_id}"


auditlog.register(Submission)
auditlog.register(Diagnosis)
auditlog.register(Correction)
