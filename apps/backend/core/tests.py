from datetime import timedelta
from io import BytesIO, StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from auditlog.models import LogEntry
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.core.management import call_command
from django.db import DatabaseError, IntegrityError
from django.test import TestCase, TransactionTestCase, override_settings
from django.utils import timezone
from django_tasks_db.models import DBTaskResult
from PIL import Image
from rest_framework.test import APIClient

from accounts.models import User

from .inference import InferenceUnavailable
from .models import Correction, Crop, Diagnosis, Disease, Message, Region, Submission
from .tasks import predict_submission

IMMEDIATE_TASKS = {"default": {"BACKEND": "django.tasks.backends.immediate.ImmediateBackend"}}
DATABASE_TASKS = {"default": {"BACKEND": "django_tasks_db.DatabaseBackend"}}

RUST_PREDICTION = {
    "predicted_class": "Rust",
    "confidence": 0.91,
    "class_id": 2,
    "scores": {"Healthy": 0.03, "Powdery": 0.06, "Rust": 0.91},
    "model_version": "efficientnet-b0-test",
    "arch": "efficientnet_b0",
    "inference_ms": 13.5,
}


def sample_image(name="leaf.png", content_type="image/png"):
    output = BytesIO()
    Image.new("RGB", (24, 24), color=(20, 140, 30)).save(output, format="PNG")
    return SimpleUploadedFile(name, output.getvalue(), content_type=content_type)


def photo_with_gps_exif():
    """A 40x20 JPEG tagged 'rotate 90°' with a GPS position, as a phone would save it."""
    exif = Image.Exif()
    exif[0x0112] = 6  # Orientation: rotate 90° clockwise to display.
    exif[0x8825] = {1: "N", 2: (36.0, 27.0, 22.0), 3: "E", 4: (10.0, 44.0, 15.0)}  # GPSInfo
    output = BytesIO()
    Image.new("RGB", (40, 20), color=(20, 140, 30)).save(output, format="JPEG", exif=exif)
    return SimpleUploadedFile("phone.jpg", output.getvalue(), content_type="image/jpeg")


@override_settings(TASKS=IMMEDIATE_TASKS)
class WorkflowTestCase(TestCase):
    """Runs predictions inline, so a submission comes back already diagnosed."""

    def setUp(self):
        self.media_directory = TemporaryDirectory()
        self.addCleanup(self.media_directory.cleanup)
        media_settings = override_settings(MEDIA_ROOT=self.media_directory.name)
        media_settings.enable()
        self.addCleanup(media_settings.disable)

        self.client = APIClient()
        password = "FarmPassword!2026"
        self.farmer = User.objects.create_user("farmer", password=password, role=User.Role.FARMER)
        self.other_farmer = User.objects.create_user(
            "otherfarmer", password=password, role=User.Role.FARMER
        )
        self.agronomist = User.objects.create_user(
            "agronomist", password=password, role=User.Role.AGRONOMIST
        )
        self.admin = User.objects.create_user("reviewer", password=password, role=User.Role.ADMIN)
        self.bean = Crop.objects.get(name="Bean")
        self.region = Region.objects.create(name="Nabeul", country="Tunisia")
        self.rust = Disease.objects.get(name="Rust")
        self.powdery = Disease.objects.get(name="Powdery")

    def submit(self, user=None, **overrides):
        self.client.force_authenticate(user or self.farmer)
        data = {
            "crop": self.bean.pk,
            "region": self.region.pk,
            "description": "Leaves have brown spots.",
            "latitude": "36.456100",
            "longitude": "10.737600",
            "image": sample_image(),
            **overrides,
        }
        return self.client.post("/api/submissions/", data, format="multipart")

    @patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION)
    def diagnosed_submission(self, _predict):
        return self.submit().data


class SubmissionWorkflowTests(WorkflowTestCase):
    @patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION)
    def test_full_workflow_from_photo_to_closed_case(self, predict):
        response = self.submit()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["status"], Submission.Status.DIAGNOSED)
        self.assertEqual(response.data["crop_name"], "Bean")
        self.assertEqual(response.data["region_name"], "Nabeul, Tunisia")
        self.assertEqual(response.data["latitude"], "36.456100")
        diagnosis = response.data["diagnosis"]
        self.assertEqual(diagnosis["predicted_class"], "Rust")
        self.assertEqual(diagnosis["confidence"], 0.91)
        self.assertEqual(diagnosis["disease"], self.rust.pk)
        self.assertIn("Rust", diagnosis["advice"])
        self.assertIsNone(diagnosis["correction"])
        self.assertTrue(predict.call_args.args[0].startswith(b"\x89PNG"))

        pk = response.data["id"]
        self.client.force_authenticate(self.agronomist)
        review = self.client.post(
            f"/api/submissions/{pk}/review/",
            {"corrected_class": self.powdery.pk, "notes": "  White coating, not rust.  "},
            format="json",
        )
        self.assertEqual(review.status_code, 200)
        self.assertEqual(review.data["status"], Submission.Status.REVIEWED)
        self.assertEqual(review.data["verified_label"], "Powdery")
        correction = review.data["diagnosis"]["correction"]
        self.assertFalse(correction["confirms_prediction"])
        self.assertEqual(correction["notes"], "White coating, not rust.")
        self.assertEqual(correction["agronomist_name"], "agronomist")

        closed = self.client.post(f"/api/submissions/{pk}/close/")
        self.assertEqual(closed.status_code, 200)
        self.assertEqual(closed.data["status"], Submission.Status.CLOSED)
        self.assertIsNotNone(closed.data["closed_at"])

        self.client.force_authenticate(self.farmer)
        farmer_view = self.client.get(f"/api/submissions/{pk}/").data
        self.assertEqual(farmer_view["verified_label"], "Powdery")

    @patch("core.tasks.predict_leaf_image", side_effect=InferenceUnavailable("No promoted model."))
    def test_submission_is_kept_with_clear_error_when_model_is_unavailable(self, _predict):
        response = self.submit()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        self.assertEqual(response.data["prediction_error"], "No promoted model.")
        self.assertIsNone(response.data["diagnosis"])

    def test_agronomist_can_rerun_the_model_once_it_is_available(self):
        with patch("core.tasks.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
            pk = self.submit().data["id"]
            self.client.force_authenticate(self.agronomist)
            failed = self.client.post(f"/api/submissions/{pk}/prediction/")
        self.assertEqual(failed.status_code, 503)

        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            retried = self.client.post(f"/api/submissions/{pk}/prediction/")
        self.assertEqual(retried.status_code, 200)
        self.assertEqual(retried.data["status"], Submission.Status.DIAGNOSED)
        self.assertEqual(retried.data["prediction_error"], "")

    def test_farmer_cannot_rerun_the_model(self):
        with patch("core.tasks.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
            pk = self.submit().data["id"]
        self.assertEqual(self.client.post(f"/api/submissions/{pk}/prediction/").status_code, 403)

    def test_latitude_and_longitude_must_be_given_together(self):
        response = self.submit(longitude="")
        self.assertEqual(response.status_code, 400)
        self.assertIn("latitude", response.data)

    def test_only_farmers_can_submit(self):
        response = self.submit(user=self.agronomist)
        self.assertEqual(response.status_code, 403)
        self.assertFalse(Submission.objects.exists())


class BackgroundPredictionTests(WorkflowTestCase):
    @override_settings(TASKS=DATABASE_TASKS)
    def test_upload_returns_before_the_model_runs(self):
        with patch("core.tasks.predict_leaf_image") as predict:
            response = self.submit()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        predict.assert_not_called()
        self.assertEqual(DBTaskResult.objects.count(), 1)

    @override_settings(TASKS=DATABASE_TASKS, PREDICTION_MAX_ATTEMPTS=2)
    def test_worker_retries_later_while_the_model_is_unavailable(self):
        pk = self.submit().data["id"]
        unavailable = InferenceUnavailable("No promoted model.")

        with patch("core.tasks.predict_leaf_image", side_effect=unavailable):
            predict_submission.call(pk)
        retry = DBTaskResult.objects.order_by("run_after").first()  # the first has no run_after
        self.assertEqual(DBTaskResult.objects.count(), 2)
        self.assertGreater(retry.run_after, timezone.now())
        self.assertEqual(retry.args_kwargs["args"], [pk, 2])
        self.assertEqual(Submission.objects.get(pk=pk).prediction_error, "No promoted model.")

        with patch("core.tasks.predict_leaf_image", side_effect=unavailable):
            predict_submission.call(pk, 2)
        self.assertEqual(DBTaskResult.objects.count(), 2, "gives up after the last attempt")

        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            predict_submission.call(pk, 2)
        submission = Submission.objects.get(pk=pk)
        self.assertEqual(submission.status, Submission.Status.DIAGNOSED)
        self.assertEqual(submission.prediction_error, "")

    def test_worker_skips_submissions_that_are_already_diagnosed(self):
        pk = self.diagnosed_submission()["id"]
        with patch("core.tasks.predict_leaf_image") as predict:
            predict_submission.call(pk)
        predict.assert_not_called()
        self.assertEqual(Diagnosis.objects.count(), 1)

    def test_invalid_model_output_is_recorded_not_raised(self):
        with patch("core.tasks.predict_leaf_image", return_value={"confidence": 2}):
            response = self.submit()
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        self.assertEqual(response.data["prediction_error"], "The model returned an invalid result.")


class BusinessRuleTests(WorkflowTestCase):
    def test_rule_1_farmers_only_see_their_own_submissions(self):
        pk = self.diagnosed_submission()["id"]

        self.client.force_authenticate(self.other_farmer)
        self.assertEqual(self.client.get("/api/submissions/").data["count"], 0)
        self.assertEqual(self.client.get(f"/api/submissions/{pk}/").status_code, 404)

        self.client.force_authenticate(self.agronomist)
        self.assertEqual(self.client.get("/api/submissions/").data["count"], 1)

    def test_rule_2_only_agronomists_and_admins_can_correct(self):
        pk = self.diagnosed_submission()["id"]
        body = {"corrected_class": self.rust.pk}

        self.client.force_authenticate(self.farmer)
        self.assertEqual(
            self.client.post(f"/api/submissions/{pk}/review/", body, format="json").status_code,
            403,
        )
        self.client.force_authenticate(self.admin)
        response = self.client.post(f"/api/submissions/{pk}/review/", body, format="json")
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.data["diagnosis"]["correction"]["confirms_prediction"])

    def test_rule_3_one_diagnosis_per_submission_and_one_correction_per_diagnosis(self):
        pk = self.diagnosed_submission()["id"]
        submission = Submission.objects.get(pk=pk)

        self.client.force_authenticate(self.agronomist)
        body = {"corrected_class": self.rust.pk}
        self.assertEqual(
            self.client.post(f"/api/submissions/{pk}/review/", body, format="json").status_code,
            200,
        )
        self.assertEqual(
            self.client.post(f"/api/submissions/{pk}/review/", body, format="json").status_code,
            400,
        )
        self.assertEqual(Correction.objects.count(), 1)

        with self.assertRaises(IntegrityError):
            Diagnosis.objects.create(
                submission=submission,
                predicted_class="Healthy",
                confidence=0.5,
                model_version="duplicate",
            )

    def test_rule_4_status_only_advances_in_order(self):
        submission = Submission(status=Submission.Status.SUBMITTED)
        with self.assertRaises(ValidationError):
            submission.advance_to(Submission.Status.REVIEWED)
        submission.advance_to(Submission.Status.DIAGNOSED)
        with self.assertRaises(ValidationError):
            submission.advance_to(Submission.Status.SUBMITTED)

        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.agronomist)
        skipped = self.client.post(f"/api/submissions/{pk}/close/")
        self.assertEqual(skipped.status_code, 400)
        self.assertEqual(
            Submission.objects.get(pk=pk).status,
            Submission.Status.DIAGNOSED,
        )

    def test_rule_5_uploads_must_be_images_of_at_most_5_mb(self):
        missing = self.submit(image="")
        self.assertEqual(missing.status_code, 400)

        not_image = self.submit(
            image=SimpleUploadedFile("notes.txt", b"hello", content_type="text/plain")
        )
        self.assertEqual(not_image.status_code, 400)

        with patch("core.serializers.MAX_IMAGE_BYTES", 10):
            too_large = self.submit()
        self.assertEqual(too_large.status_code, 400)
        self.assertIn("5 MB", str(too_large.data["image"]))
        self.assertFalse(Submission.objects.exists())

    def test_rule_5_checks_the_file_contents_not_the_claimed_type(self):
        disguised = self.submit(
            image=SimpleUploadedFile("leaf.png", b"<?php echo 'hi'; ?>", content_type="image/png")
        )
        self.assertEqual(disguised.status_code, 400)

        gif = BytesIO()
        Image.new("RGB", (8, 8)).save(gif, format="GIF")
        unsupported = self.submit(
            image=SimpleUploadedFile("leaf.png", gif.getvalue(), content_type="image/png")
        )
        self.assertEqual(unsupported.status_code, 400)
        self.assertFalse(Submission.objects.exists())

    def test_uploads_are_stored_without_exif_metadata(self):
        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            pk = self.submit(image=photo_with_gps_exif()).data["id"]

        with Image.open(Submission.objects.get(pk=pk).image.path) as stored:
            self.assertEqual(stored.format, "JPEG")
            self.assertEqual(len(stored.getexif()), 0)
            # The EXIF rotation was applied to the pixels before it was dropped.
            self.assertEqual(stored.size, (20, 40))


class SubmissionImageTests(WorkflowTestCase):
    def test_photos_are_only_served_to_people_who_can_see_the_submission(self):
        pk = self.diagnosed_submission()["id"]
        url = f"/api/submissions/{pk}/image/"

        for user in (self.farmer, self.agronomist, self.admin):
            with self.subTest(user=user.username):
                self.client.force_authenticate(user)
                response = self.client.get(url)
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response["Content-Type"], "image/png")
                self.assertIn("private", response["Cache-Control"])
                self.assertTrue(b"".join(response.streaming_content).startswith(b"\x89PNG"))

        self.client.force_authenticate(self.other_farmer)
        self.assertEqual(self.client.get(url).status_code, 404)

        self.client.force_authenticate(None)
        self.assertIn(self.client.get(url).status_code, (401, 403))

    def test_api_returns_the_protected_url_and_media_is_not_public(self):
        submission = self.diagnosed_submission()

        self.assertTrue(submission["image"].endswith(f"/api/submissions/{submission['id']}/image/"))
        stored_name = Submission.objects.get(pk=submission["id"]).image.name
        self.client.force_authenticate(self.farmer)
        self.assertEqual(self.client.get(f"/media/{stored_name}").status_code, 404)

    def test_strip_image_metadata_cleans_photos_stored_before_uploads_were_sanitized(self):
        pk = self.diagnosed_submission()["id"]
        submission = Submission.objects.get(pk=pk)
        raw = photo_with_gps_exif()
        submission.image.save("old.jpg", raw, save=True)
        with Image.open(submission.image.path) as before:
            self.assertGreater(len(before.getexif()), 0)

        call_command("strip_image_metadata", stdout=StringIO(), stderr=StringIO())

        submission.refresh_from_db()
        with Image.open(submission.image.path) as after:
            self.assertEqual(len(after.getexif()), 0)


class FilterAndStatsTests(WorkflowTestCase):
    def test_submissions_can_be_filtered_by_status_and_predicted_class(self):
        self.diagnosed_submission()
        with patch("core.tasks.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
            self.submit()

        self.client.force_authenticate(self.agronomist)
        diagnosed = self.client.get("/api/submissions/", {"status": "diagnosed"}).data
        self.assertEqual(diagnosed["count"], 1)
        rust = self.client.get("/api/submissions/", {"predicted_class": "rust"}).data
        self.assertEqual(rust["count"], 1)
        self.assertEqual(self.client.get("/api/submissions/").data["count"], 2)

    def test_stats_summarise_status_labels_trend_and_model_agreement(self):
        first = self.diagnosed_submission()["id"]
        second = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.agronomist)
        self.client.post(
            f"/api/submissions/{first}/review/", {"corrected_class": self.rust.pk}, format="json"
        )
        self.client.post(
            f"/api/submissions/{second}/review/",
            {"corrected_class": self.powdery.pk},
            format="json",
        )

        stats = self.client.get("/api/stats/").data

        self.assertEqual(stats["total"], 2)
        self.assertEqual(stats["by_status"]["reviewed"], 2)
        self.assertEqual(stats["by_status"]["closed"], 0)
        self.assertEqual(stats["by_crop"], [{"name": "Bean", "count": 2}])
        self.assertEqual(
            stats["by_label"],
            [{"label": "Powdery", "count": 1}, {"label": "Rust", "count": 1}],
        )
        self.assertEqual(stats["reviewed"], 2)
        self.assertEqual(stats["model_agreement"], 0.5)
        self.assertAlmostEqual(stats["average_confidence"], 0.91)
        self.assertEqual(len(stats["trend"]), 30)
        self.assertEqual(stats["trend"][-1], {"date": timezone.localdate().isoformat(), "count": 2})

    def test_stats_honour_date_filters(self):
        self.diagnosed_submission()
        self.client.force_authenticate(self.agronomist)
        tomorrow = (timezone.localdate() + timedelta(days=1)).isoformat()

        stats = self.client.get("/api/stats/", {"submitted_after": tomorrow}).data

        self.assertEqual(stats["total"], 0)
        self.assertIsNone(stats["model_agreement"])

    def test_farmers_cannot_read_stats(self):
        self.client.force_authenticate(self.farmer)
        self.assertEqual(self.client.get("/api/stats/").status_code, 403)


class MapAndPerformanceTests(WorkflowTestCase):
    def review(self, pk, disease):
        self.client.force_authenticate(self.agronomist)
        self.client.post(
            f"/api/submissions/{pk}/review/", {"corrected_class": disease.pk}, format="json"
        )

    def test_map_returns_located_points_with_their_verified_label(self):
        corrected = self.diagnosed_submission()["id"]
        self.review(corrected, self.powdery)
        self.diagnosed_submission()
        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            self.submit(latitude="", longitude="")

        self.client.force_authenticate(self.agronomist)
        data = self.client.get("/api/map/").data
        self.assertEqual(data["total"], 2, "the submission without a location is left out")
        self.assertFalse(data["truncated"])
        by_id = {point["id"]: point for point in data["points"]}
        self.assertEqual(by_id[corrected]["label"], "Powdery")
        self.assertTrue(by_id[corrected]["verified"])
        self.assertEqual(by_id[corrected]["latitude"], 36.4561)
        self.assertEqual(by_id[corrected]["region_name"], "Nabeul")
        self.assertEqual(self.client.get("/api/map/", {"status": "reviewed"}).data["total"], 1)

    def test_model_performance_builds_confusion_matrix_from_reviews(self):
        confirmed = self.diagnosed_submission()["id"]
        corrected = self.diagnosed_submission()["id"]
        self.diagnosed_submission()  # not reviewed: left out
        self.review(confirmed, self.rust)
        self.review(corrected, self.powdery)

        data = self.client.get("/api/model-performance/").data
        self.assertEqual(data["reviewed"], 2)
        self.assertEqual(data["accuracy"], 0.5)
        self.assertEqual(data["classes"], ["Healthy", "Powdery", "Rust"])
        # Rows: verified label. Columns: prediction (always Rust here).
        self.assertEqual(data["matrix"], [[0, 0, 0], [0, 0, 1], [0, 0, 1]])
        per_class = {item["label"]: item for item in data["per_class"]}
        self.assertEqual(per_class["Rust"]["precision"], 0.5)
        self.assertEqual(per_class["Rust"]["recall"], 1.0)
        self.assertEqual(per_class["Rust"]["f1"], 0.6667)
        self.assertEqual(per_class["Powdery"]["f1"], 0.0)
        self.assertIsNone(per_class["Healthy"]["f1"])
        self.assertEqual(data["macro_f1"], 0.3333)
        self.assertEqual(
            data["by_model_version"],
            [{"model_version": "efficientnet-b0-test", "reviewed": 2, "agreement": 0.5}],
        )
        bands = {item["band"]: item for item in data["by_confidence"]}
        self.assertEqual(bands["80% and above"]["reviewed"], 2)
        self.assertIsNone(bands["Below 60%"]["agreement"])
        self.assertEqual(len(data["weekly"]), 1)

    def test_farmers_cannot_read_the_map_or_performance(self):
        self.client.force_authenticate(self.farmer)
        self.assertEqual(self.client.get("/api/map/").status_code, 403)
        self.assertEqual(self.client.get("/api/model-performance/").status_code, 403)


class TrainingSetAndAuditTests(WorkflowTestCase):
    def test_training_set_exports_closed_cases_with_verified_labels(self):
        pk = self.diagnosed_submission()["id"]
        self.diagnosed_submission()
        self.client.force_authenticate(self.agronomist)
        self.client.post(
            f"/api/submissions/{pk}/review/", {"corrected_class": self.powdery.pk}, format="json"
        )
        self.client.post(f"/api/submissions/{pk}/close/")

        response = self.client.get("/api/training-set/")

        self.assertEqual(response.status_code, 200)
        rows = response.content.decode().strip().splitlines()
        self.assertEqual(len(rows), 2)
        self.assertTrue(rows[0].startswith("submission_id,image_url,crop,verified_label"))
        self.assertIn(",Bean,Powdery,Rust,0.91,", rows[1])

    def test_changes_are_audited_and_only_admins_can_read_the_log(self):
        pk = self.diagnosed_submission()["id"]
        self.assertTrue(
            LogEntry.objects.filter(content_type__model="submission", object_pk=str(pk)).exists()
        )

        self.client.force_authenticate(self.agronomist)
        self.assertEqual(self.client.get("/api/audit-log/").status_code, 403)

        self.client.force_authenticate(self.admin)
        log = self.client.get("/api/audit-log/", {"content_type__model": "diagnosis"}).data
        self.assertGreaterEqual(log["count"], 1)
        self.assertEqual(log["results"][0]["action"], "create")

    def test_audit_entries_record_the_cookie_authenticated_actor(self):
        password = "FarmPassword!2026"
        self.client.post(
            "/api/auth/login/", {"identifier": "farmer", "password": password}, format="json"
        )
        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            response = self.client.post(
                "/api/submissions/",
                {"crop": self.bean.pk, "image": sample_image()},
                format="multipart",
            )
        self.assertEqual(response.status_code, 201)
        entry = LogEntry.objects.filter(content_type__model="submission").first()
        self.assertEqual(entry.actor, self.farmer)


class ReferenceDataTests(WorkflowTestCase):
    def test_seeded_diseases_match_the_model_classes(self):
        self.client.force_authenticate(self.farmer)
        names = [disease["name"] for disease in self.client.get("/api/diseases/").data]
        self.assertEqual(names, ["Healthy", "Powdery", "Rust"])

    def test_only_admins_can_add_reference_data(self):
        self.client.force_authenticate(self.agronomist)
        self.assertEqual(
            self.client.post("/api/crops/", {"name": "Olive"}, format="json").status_code, 403
        )
        self.client.force_authenticate(self.admin)
        self.assertEqual(
            self.client.post("/api/crops/", {"name": "Olive"}, format="json").status_code, 201
        )


class MessageTests(WorkflowTestCase):
    def messages_url(self, pk):
        return f"/api/submissions/{pk}/messages/"

    def post_message(self, user, pk, body):
        self.client.force_authenticate(user)
        return self.client.post(self.messages_url(pk), {"body": body}, format="json")

    def test_farmer_and_agronomist_can_chat_about_a_submission(self):
        pk = self.diagnosed_submission()["id"]

        question = self.post_message(self.farmer, pk, "  Should I spray today?  ")
        self.assertEqual(question.status_code, 201)
        self.assertEqual(question.data["body"], "Should I spray today?")
        self.assertEqual(question.data["sender_role"], "farmer")
        self.assertEqual(question.data["submission"], pk)

        answer = self.post_message(self.agronomist, pk, "Wait until the leaves are dry.")
        self.assertEqual(answer.status_code, 201)
        self.assertEqual(answer.data["sender_name"], "agronomist")

        self.client.force_authenticate(self.farmer)
        thread = self.client.get(self.messages_url(pk))
        self.assertEqual(thread.status_code, 200)
        self.assertEqual(
            [m["body"] for m in thread.data],
            ["Should I spray today?", "Wait until the leaves are dry."],
        )

        newer = self.client.get(self.messages_url(pk), {"after": question.data["id"]})
        self.assertEqual([m["id"] for m in newer.data], [answer.data["id"]])

    def test_other_farmers_cannot_read_or_post_in_a_thread(self):
        pk = self.diagnosed_submission()["id"]
        self.post_message(self.farmer, pk, "Private question")

        self.client.force_authenticate(self.other_farmer)
        self.assertEqual(self.client.get(self.messages_url(pk)).status_code, 404)
        self.assertEqual(self.post_message(self.other_farmer, pk, "Hi").status_code, 404)
        self.assertEqual(Message.objects.count(), 1)

    def test_anonymous_users_cannot_read_threads(self):
        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(self.messages_url(pk)).status_code, 401)

    def test_messages_must_have_text_and_stay_under_the_limit(self):
        pk = self.diagnosed_submission()["id"]
        self.assertEqual(self.post_message(self.farmer, pk, "   ").status_code, 400)
        self.assertEqual(self.post_message(self.farmer, pk, "x" * 2001).status_code, 400)

    def test_after_must_be_a_message_id(self):
        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.farmer)
        self.assertEqual(self.client.get(self.messages_url(pk), {"after": "abc"}).status_code, 400)

    def test_closed_cases_are_read_only(self):
        pk = self.diagnosed_submission()["id"]
        self.post_message(self.farmer, pk, "Before closing")
        Submission.objects.filter(pk=pk).update(status=Submission.Status.CLOSED)

        self.assertEqual(self.post_message(self.agronomist, pk, "After closing").status_code, 400)
        self.client.force_authenticate(self.farmer)
        self.assertEqual(len(self.client.get(self.messages_url(pk)).data), 1)


class ReferenceDataCrudTests(WorkflowTestCase):
    """Full CRUD on the reference entities (Crop, Region, Disease) through the API."""

    def test_admin_can_create_read_update_and_delete_a_crop(self):
        self.client.force_authenticate(self.admin)
        created = self.client.post("/api/crops/", {"name": "Olive", "category": "Tree"})
        self.assertEqual(created.status_code, 201)
        url = f"/api/crops/{created.data['id']}/"

        self.assertEqual(self.client.get(url).data["name"], "Olive")
        updated = self.client.patch(url, {"category": "Fruit tree"}, format="json")
        self.assertEqual(updated.status_code, 200)
        self.assertEqual(updated.data["category"], "Fruit tree")
        replaced = self.client.put(url, {"name": "Olive tree", "category": "Tree"}, format="json")
        self.assertEqual(replaced.data["name"], "Olive tree")

        self.assertEqual(self.client.delete(url).status_code, 204)
        self.assertEqual(self.client.get(url).status_code, 404)

    def test_admin_can_update_and_delete_regions(self):
        self.client.force_authenticate(self.admin)
        region = Region.objects.create(name="Sfax", country="Tunisia")
        url = f"/api/regions/{region.pk}/"
        response = self.client.patch(url, {"name": "Sfax Sud"}, format="json")
        self.assertEqual(response.data["name"], "Sfax Sud")
        self.assertEqual(self.client.delete(url).status_code, 204)
        self.assertFalse(Region.objects.filter(pk=region.pk).exists())

    def test_admin_can_relink_a_disease_to_its_crops(self):
        """The many-to-many link Disease ↔ Crop is editable through the API."""
        self.client.force_authenticate(self.admin)
        olive = Crop.objects.create(name="Olive")
        url = f"/api/diseases/{self.rust.pk}/"
        response = self.client.patch(url, {"crops": [self.bean.pk, olive.pk]}, format="json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(sorted(response.data["crops"]), sorted([self.bean.pk, olive.pk]))
        self.assertEqual(set(olive.diseases.all()), {self.rust})

    def test_only_admins_can_change_or_delete_reference_data(self):
        url = f"/api/crops/{self.bean.pk}/"
        for user in (self.farmer, self.agronomist):
            self.client.force_authenticate(user)
            self.assertEqual(self.client.get(url).status_code, 200)
            self.assertEqual(self.client.patch(url, {"name": "X"}, format="json").status_code, 403)
            self.assertEqual(self.client.delete(url).status_code, 403)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get(url).status_code, 401)
        self.assertTrue(Crop.objects.filter(pk=self.bean.pk, name="Bean").exists())

    def test_rule_7_reference_data_in_use_cannot_be_deleted(self):
        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.agronomist)
        self.client.post(
            f"/api/submissions/{pk}/review/", {"corrected_class": self.powdery.pk}, format="json"
        )

        self.client.force_authenticate(self.admin)
        for url in (
            f"/api/crops/{self.bean.pk}/",
            f"/api/regions/{self.region.pk}/",
            f"/api/diseases/{self.powdery.pk}/",
        ):
            response = self.client.delete(url)
            self.assertEqual(response.status_code, 409, url)
            self.assertEqual(response.data["detail"].code, "in_use")
        self.assertTrue(Crop.objects.filter(pk=self.bean.pk).exists())
        self.assertTrue(Disease.objects.filter(pk=self.powdery.pk).exists())


@override_settings(TASKS=DATABASE_TASKS)
class SubmissionCrudTests(WorkflowTestCase):
    """Submissions stay "submitted" here: the worker never runs, as before it picks them up."""

    def pending_submission(self):
        response = self.submit()
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        return response.data

    def test_rule_8_farmer_can_edit_their_submission_while_it_waits(self):
        olive = Crop.objects.create(name="Olive")
        pk = self.pending_submission()["id"]
        self.client.force_authenticate(self.farmer)

        response = self.client.patch(
            f"/api/submissions/{pk}/",
            {"crop": olive.pk, "description": "Spots on the lower leaves."},
            format="json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["crop_name"], "Olive")
        self.assertEqual(response.data["description"], "Spots on the lower leaves.")
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        self.assertTrue(response.data["image"].endswith(f"/api/submissions/{pk}/image/"))

    def test_edits_cannot_touch_status_owner_or_half_a_location(self):
        pk = self.pending_submission()["id"]
        self.client.force_authenticate(self.farmer)
        url = f"/api/submissions/{pk}/"

        ignored = self.client.patch(
            url, {"status": "closed", "farmer": self.other_farmer.pk}, format="json"
        )
        self.assertEqual(ignored.data["status"], Submission.Status.SUBMITTED)
        self.assertEqual(ignored.data["farmer"], self.farmer.pk)

        half = self.client.patch(url, {"latitude": None}, format="json")
        self.assertEqual(half.status_code, 400)
        cleared = self.client.patch(url, {"latitude": None, "longitude": None}, format="json")
        self.assertEqual(cleared.status_code, 200)
        self.assertIsNone(cleared.data["latitude"])

    def test_rule_8_farmer_can_delete_their_submission_and_its_photo(self):
        pk = self.pending_submission()["id"]
        image_path = Submission.objects.get(pk=pk).image.path
        self.client.force_authenticate(self.farmer)

        with self.captureOnCommitCallbacks(execute=True):
            response = self.client.delete(f"/api/submissions/{pk}/")
        self.assertEqual(response.status_code, 204)
        self.assertFalse(Submission.objects.filter(pk=pk).exists())
        self.assertFalse(Path(image_path).exists())
        # The queued diagnosis finds nothing to do and does not fail.
        predict_submission.call(pk)

    def test_rule_8_diagnosed_submissions_can_no_longer_be_changed(self):
        pk = self.pending_submission()["id"]
        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            predict_submission.call(pk)

        self.client.force_authenticate(self.farmer)
        url = f"/api/submissions/{pk}/"
        self.assertEqual(
            self.client.patch(url, {"description": "x"}, format="json").status_code, 400
        )
        self.assertEqual(self.client.delete(url).status_code, 400)
        self.assertTrue(Submission.objects.filter(pk=pk).exists())

    def test_only_the_owner_can_change_a_submission(self):
        pk = self.pending_submission()["id"]
        url = f"/api/submissions/{pk}/"

        self.client.force_authenticate(self.other_farmer)  # rule 1: it does not exist for them
        self.assertEqual(
            self.client.patch(url, {"description": "x"}, format="json").status_code, 404
        )
        self.assertEqual(self.client.delete(url).status_code, 404)
        self.client.force_authenticate(self.agronomist)
        self.assertEqual(
            self.client.patch(url, {"description": "x"}, format="json").status_code, 403
        )
        self.assertEqual(self.client.delete(url).status_code, 403)
        self.client.force_authenticate(self.admin)
        self.assertEqual(
            self.client.patch(url, {"description": "x"}, format="json").status_code, 403
        )
        self.assertEqual(Submission.objects.get(pk=pk).description, "Leaves have brown spots.")

    def test_admin_can_delete_any_submission(self):
        pk = self.pending_submission()["id"]
        with patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION):
            predict_submission.call(pk)
        self.client.force_authenticate(self.admin)
        self.assertEqual(self.client.delete(f"/api/submissions/{pk}/").status_code, 204)
        self.assertFalse(Diagnosis.objects.filter(submission_id=pk).exists())

    def test_edits_and_deletes_are_audited_with_the_mobile_actor(self):
        """EF-06.3: a farmer signed in with a Bearer token (the mobile app) is the audit actor."""
        pk = self.pending_submission()["id"]
        self.client.force_authenticate(None)
        tokens = self.client.post(
            "/api/auth/token/",
            {"identifier": "farmer", "password": "FarmPassword!2026"},
            format="json",
        )
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {tokens.data['access']}")
        self.client.patch(f"/api/submissions/{pk}/", {"description": "Edited"}, format="json")
        self.client.delete(f"/api/submissions/{pk}/")

        entries = LogEntry.objects.filter(object_pk=str(pk)).order_by("timestamp")
        self.assertEqual(
            [entry.action for entry in entries],
            [LogEntry.Action.CREATE, LogEntry.Action.UPDATE, LogEntry.Action.DELETE],
        )
        self.assertTrue(all(entry.actor == self.farmer for entry in entries[1:]))


def fail_on_call(exception_class=DatabaseError):
    def fail(*args, **kwargs):
        raise exception_class("simulated database failure")

    return fail


@override_settings(TASKS=DATABASE_TASKS)
class RefusedUploadTests(TransactionTestCase):
    """REL-5: a refused or failed upload leaves no row, no photo file and no queued task.

    TransactionTestCase: the requests run in autocommit, as in production, so what a failed
    request leaves in the database is really there (TestCase would roll it all back).
    """

    serialized_rollback = True  # keep the crops and diseases loaded by the migrations
    setUp_shared = WorkflowTestCase.setUp
    submit = WorkflowTestCase.submit

    def setUp(self):
        self.setUp_shared()
        self.client.raise_request_exception = False

    def stored_files(self):
        return [path for path in Path(self.media_directory.name).rglob("*") if path.is_file()]

    def assert_nothing_left(self):
        self.assertEqual(Submission.objects.count(), 0)
        self.assertEqual(self.stored_files(), [])
        self.assertEqual(DBTaskResult.objects.count(), 0)

    def test_rel5_refused_uploads_leave_nothing_behind(self):
        too_large = SimpleUploadedFile("big.png", b"\x89PNG" + b"0" * (5 * 1024 * 1024 + 1))
        refused = {
            "not an image": {"image": SimpleUploadedFile("leaf.png", b"plain text, not a photo")},
            "over 5 MB": {"image": too_large},
            "half a location": {"longitude": ""},
            "unknown crop": {"crop": 999999},
        }
        for label, overrides in refused.items():
            with self.subTest(label):
                self.assertEqual(self.submit(**overrides).status_code, 400)
                self.assert_nothing_left()

    def test_rel5_database_failure_while_saving_leaves_no_orphan_photo(self):
        # Django writes the photo to storage before inserting the row.
        with patch.object(Submission, "_do_insert", fail_on_call()):
            self.assertEqual(self.submit().status_code, 500)
        self.assert_nothing_left()

    def test_rel5_failure_to_queue_the_diagnosis_keeps_nothing(self):
        # A row without a queued task would wait for the model forever.
        failing_task = patch("core.views.predict_submission")
        with failing_task as task:
            task.enqueue.side_effect = fail_on_call()
            self.assertEqual(self.submit().status_code, 500)
        self.assert_nothing_left()


class RollbackOnErrorTests(WorkflowTestCase):
    """REL-6: a database error in the middle of a change rolls back the whole change."""

    def setUp(self):
        super().setUp()
        self.client.raise_request_exception = False

    def test_rel6_review_is_all_or_nothing(self):
        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.agronomist)
        # The correction is inserted, then saving the new status fails.
        with patch.object(Submission, "save", fail_on_call()):
            response = self.client.post(
                f"/api/submissions/{pk}/review/", {"corrected_class": self.powdery.pk}, format="json"
            )
        self.assertEqual(response.status_code, 500)
        self.assertEqual(Submission.objects.get(pk=pk).status, Submission.Status.DIAGNOSED)
        self.assertFalse(Correction.objects.filter(diagnosis__submission_id=pk).exists())
        # And the case can still be reviewed normally afterwards.
        retry = self.client.post(
            f"/api/submissions/{pk}/review/", {"corrected_class": self.powdery.pk}, format="json"
        )
        self.assertEqual(retry.status_code, 200)

    @patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION)
    def test_rel6_diagnosis_is_all_or_nothing(self, _predict):
        with self.settings(TASKS=DATABASE_TASKS):
            pk = self.submit().data["id"]
        # The diagnosis is inserted, then saving the new status fails.
        with patch.object(Submission, "save", fail_on_call()), self.assertRaises(DatabaseError):
            predict_submission.call(pk)
        self.assertEqual(Submission.objects.get(pk=pk).status, Submission.Status.SUBMITTED)
        self.assertFalse(Diagnosis.objects.filter(submission_id=pk).exists())
        predict_submission.call(pk)
        self.assertEqual(Submission.objects.get(pk=pk).status, Submission.Status.DIAGNOSED)

    def test_rel6_failed_delete_keeps_the_row_and_the_photo(self):
        with self.settings(TASKS=DATABASE_TASKS):
            pk = self.submit().data["id"]
        photo = Path(Submission.objects.get(pk=pk).image.path)
        with patch.object(Submission, "delete", fail_on_call()), self.captureOnCommitCallbacks(
            execute=True
        ):
            self.assertEqual(self.client.delete(f"/api/submissions/{pk}/").status_code, 500)
        self.assertTrue(Submission.objects.filter(pk=pk).exists())
        self.assertTrue(photo.exists())


class HealthEndpointTests(TestCase):
    """Kubernetes probes: no sign-in, liveness never needs the database, readiness does."""

    def test_liveness_answers_without_sign_in_or_database(self):
        with self.assertNumQueries(0):
            response = self.client.get("/api/health/live/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json(), {"status": "ok"})

    def test_readiness_checks_the_database(self):
        response = self.client.get("/api/health/ready/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["database"], "ok")

    def test_readiness_fails_when_the_database_is_down(self):
        with patch("config.health.connection.cursor", fail_on_call()):
            response = self.client.get("/api/health/ready/")
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.json()["database"], "unreachable")
        # Liveness stays up, so Kubernetes does not restart the pod for a database outage.
        with patch("config.health.connection.cursor", fail_on_call()):
            self.assertEqual(self.client.get("/api/health/live/").status_code, 200)

    def test_health_endpoints_are_read_only(self):
        self.assertEqual(self.client.post("/api/health/live/").status_code, 405)
