from django.core.management.base import BaseCommand

from core.images import InvalidImage, sanitize_image
from core.models import Submission


class Command(BaseCommand):
    help = (
        "Re-encode every stored submission photo without EXIF metadata (such as GPS), the same "
        "way new uploads are. Safe to run more than once."
    )

    def add_arguments(self, parser):
        parser.add_argument(
            "--dry-run", action="store_true", help="List what would change without writing."
        )

    def handle(self, *args, dry_run=False, **options):
        cleaned = skipped = 0
        for submission in Submission.objects.exclude(image="").only("id", "image").iterator():
            storage, old_name = submission.image.storage, submission.image.name
            try:
                with storage.open(old_name, "rb") as original:
                    clean = sanitize_image(original, old_name)
            except (FileNotFoundError, InvalidImage) as error:
                skipped += 1
                self.stderr.write(f"Submission {submission.pk}: skipped ({error}).")
                continue

            if dry_run:
                self.stdout.write(f"Submission {submission.pk}: would re-encode {old_name}.")
            else:
                submission.image.save(clean.name, clean, save=False)
                Submission.objects.filter(pk=submission.pk).update(image=submission.image.name)
                if submission.image.name != old_name:
                    storage.delete(old_name)
            cleaned += 1

        verb = "Would re-encode" if dry_run else "Re-encoded"
        self.stdout.write(self.style.SUCCESS(f"{verb} {cleaned} photo(s); skipped {skipped}."))
