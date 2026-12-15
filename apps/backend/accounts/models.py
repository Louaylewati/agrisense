from django.contrib.auth.models import AbstractUser
from django.db import models


class User(AbstractUser):
    class Role(models.TextChoices):
        FARMER = "farmer", "Farmer"
        AGRONOMIST = "agronomist", "Agronomist"
        ADMIN = "admin", "Admin"

    role = models.CharField(max_length=20, choices=Role.choices, default=Role.FARMER)

    def save(self, *args, **kwargs):
        # Normalize role values (accept legacy/uppercase inputs like "FARMER").
        if self.role:
            normalized = str(self.role).lower()
            valid = {choice for choice, _ in self.Role.choices}
            if normalized in valid:
                self.role = normalized
        if self.is_superuser:
            self.role = self.Role.ADMIN
        super().save(*args, **kwargs)
