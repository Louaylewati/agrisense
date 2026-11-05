from decouple import config
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError

from accounts.models import User

# (environment prefix, role, extra fields). The farmer and agronomist are demo accounts for
# local testing.
ACCOUNTS = (
    ("ADMIN", User.Role.ADMIN, {"is_staff": True, "is_superuser": True}),
    ("FARMER", User.Role.FARMER, {}),
    ("AGRONOMIST", User.Role.AGRONOMIST, {}),
)


class Command(BaseCommand):
    help = (
        "Create the superuser from ADMIN_USERNAME, ADMIN_EMAIL and ADMIN_PASSWORD, plus a demo "
        "farmer (FARMER_*) and a demo agronomist (AGRONOMIST_*), if they do not exist."
    )

    def handle(self, *args, **options):
        for prefix, role, extra in ACCOUNTS:
            self.bootstrap(prefix, role, extra)

    def bootstrap(self, prefix, role, extra):
        username = config(f"{prefix}_USERNAME", default="")
        email = config(f"{prefix}_EMAIL", default="")
        password = config(f"{prefix}_PASSWORD", default="")
        label = role.label.lower()

        if not username or not password:
            self.stdout.write(
                f"{prefix}_USERNAME or {prefix}_PASSWORD not set; skipping {label} bootstrap."
            )
            return

        # Never touch an existing account, so a changed password in the app is kept.
        if User.objects.filter(username=username).exists():
            self.stdout.write(f"{role.label} '{username}' already exists.")
            return

        user = User(username=username, email=email, role=role, **extra)
        try:
            validate_password(password, user)
        except ValidationError as error:
            raise CommandError(f"{prefix}_PASSWORD rejected: {' '.join(error.messages)}") from error

        user.set_password(password)
        user.save()
        self.stdout.write(self.style.SUCCESS(f"Created {label} '{username}'."))
