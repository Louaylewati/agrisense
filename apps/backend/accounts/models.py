from django.conf import settings
from django.contrib.auth.models import AbstractUser
from django.db import models


class User(AbstractUser):
    class Role(models.TextChoices):
        FARMER = "farmer", "Farmer"
        AGRONOMIST = "agronomist", "Agronomist"
        ADMIN = "admin", "Admin"

    role = models.CharField(max_length=20, choices=Role.choices, default=Role.FARMER)
    # The Firebase Authentication account the mobile app signs in with (email/password or
    # Google). Firebase proves who the person is; this database stays the source of truth.
    firebase_uid = models.CharField(max_length=128, unique=True, null=True, blank=True)

    def save(self, *args, **kwargs):
        if self.is_superuser:
            self.role = self.Role.ADMIN
        super().save(*args, **kwargs)


class DeviceToken(models.Model):
    """A phone that receives push notifications (Firebase Cloud Messaging) for its user."""

    class Language(models.TextChoices):
        ENGLISH = "en", "English"
        FRENCH = "fr", "French"
        ARABIC = "ar", "Arabic"

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="device_tokens",
    )
    # Where FCM delivers to: the app instance's Firebase Installation ID, sent by the app after
    # it registers with FCM. Opaque; well under this length.
    token = models.CharField(max_length=512, unique=True)
    # The app's language, so notifications arrive in the language the farmer reads.
    language = models.CharField(max_length=2, choices=Language.choices, default=Language.ENGLISH)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return f"Device of {self.user} ({self.language})"
