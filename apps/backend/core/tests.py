from datetime import timedelta
from io import BytesIO
from tempfile import TemporaryDirectory
from unittest.mock import patch

from auditlog.models import LogEntry
from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.db import IntegrityError
from django.test import TestCase, override_settings
from django.utils import timezone
from PIL import Image
from rest_framework.test import APIClient

from accounts.models import User

from .inference import InferenceUnavailable
from .models import Correction, Crop, Diagnosis, Disease, Region, Submission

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


class WorkflowTestCase(TestCase):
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

    @patch("core.views.predict_leaf_image", return_value=RUST_PREDICTION)
    def diagnosed_submission(self, _predict):
        return self.submit().data


class SubmissionWorkflowTests(WorkflowTestCase):
    @patch("core.views.predict_leaf_image", return_value=RUST_PREDICTION)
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

    @patch("core.views.predict_leaf_image", side_effect=InferenceUnavailable("No promoted model."))
    def test_submission_is_kept_with_clear_error_when_model_is_unavailable(self, _predict):
        response = self.submit()

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["status"], Submission.Status.SUBMITTED)
        self.assertEqual(response.data["prediction_error"], "No promoted model.")
        self.assertIsNone(response.data["diagnosis"])

    def test_agronomist_can_rerun_the_model_once_it_is_available(self):
        with patch("core.views.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
            pk = self.submit().data["id"]
            self.client.force_authenticate(self.agronomist)
            failed = self.client.post(f"/api/submissions/{pk}/prediction/")
        self.assertEqual(failed.status_code, 503)

        with patch("core.views.predict_leaf_image", return_value=RUST_PREDICTION):
            retried = self.client.post(f"/api/submissions/{pk}/prediction/")
        self.assertEqual(retried.status_code, 200)
        self.assertEqual(retried.data["status"], Submission.Status.DIAGNOSED)
        self.assertEqual(retried.data["prediction_error"], "")

    def test_farmer_cannot_rerun_the_model(self):
        with patch("core.views.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
            pk = self.submit().data["id"]
        self.assertEqual(self.client.post(f"/api/submissions/{pk}/prediction/").status_code, 403)

    def test_latitude_and_longitude_must_be_given_together(self):
        response = self.submit(longitude="")
        self.assertEqual(response.status_code, 400)
        self.assertIn("latitude", response.data)

    def test_only_farmers_can_submit(self):
        response = self.submit(user=self.agronomist)
        self.assertEqual(response.status_code, 400)
        self.assertFalse(Submission.objects.exists())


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


class FilterAndStatsTests(WorkflowTestCase):
    def test_submissions_can_be_filtered_by_status_and_predicted_class(self):
        self.diagnosed_submission()
        with patch("core.views.predict_leaf_image", side_effect=InferenceUnavailable("Down.")):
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
            LogEntry.objects.filter(
                content_type__model="submission", object_pk=str(pk)
            ).exists()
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
        with patch("core.views.predict_leaf_image", return_value=RUST_PREDICTION):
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
