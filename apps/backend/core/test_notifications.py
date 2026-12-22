from unittest.mock import patch

from django.test import override_settings

from accounts.models import DeviceToken

from .models import Message
from .tests import RUST_PREDICTION, WorkflowTestCase


@override_settings(FIREBASE_CREDENTIALS="/run/secrets/firebase.json")
@patch("core.notifications.send_to_tokens", return_value=[])
class PushNotificationTests(WorkflowTestCase):
    def setUp(self):
        super().setUp()
        DeviceToken.objects.create(user=self.farmer, token="phone-fr", language="fr")
        DeviceToken.objects.create(user=self.farmer, token="phone-en", language="en")
        # Notifications are queued when the request's transaction commits. TestCase never
        # commits, so queue them straight away instead (the immediate backend then sends).
        on_commit = patch(
            "core.notifications.on_commit", side_effect=lambda callback, robust=False: callback()
        )
        on_commit.start()
        self.addCleanup(on_commit.stop)

    def events(self, send):
        return [
            {
                token: (title, body, data["type"])
                for token, (title, body, data) in call.args[0].items()
            }
            for call in send.call_args_list
        ]

    @patch("core.tasks.predict_leaf_image", return_value=RUST_PREDICTION)
    def test_submitting_confirms_the_request_then_announces_the_diagnosis(self, _predict, send):
        submission_id = self.submit().data["id"]

        sent = self.events(send)
        self.assertEqual(
            [event["phone-en"][2] for event in sent], ["submission_received", "diagnosis_ready"]
        )
        self.assertEqual(sent[0]["phone-fr"][0], "Demande reçue")
        self.assertEqual(sent[0]["phone-en"][0], "Request received")
        self.assertIn("Rust", sent[1]["phone-en"][1])
        data = send.call_args_list[0].args[0]["phone-en"][2]
        self.assertEqual(data["submission_id"], submission_id)

    def test_review_notifies_the_farmer(self, send):
        pk = self.diagnosed_submission()["id"]
        send.reset_mock()
        self.client.force_authenticate(self.agronomist)
        response = self.client.post(
            f"/api/submissions/{pk}/review/", {"corrected_class": self.powdery.pk}, format="json"
        )
        self.assertEqual(response.status_code, 200)
        sent = self.events(send)
        self.assertEqual(sent[0]["phone-en"][2], "review_done")
        self.assertIn("Powdery", sent[0]["phone-en"][1])

    def test_agronomist_replies_notify_the_farmer_but_own_messages_do_not(self, send):
        pk = self.diagnosed_submission()["id"]
        send.reset_mock()

        self.client.force_authenticate(self.farmer)
        self.client.post(f"/api/submissions/{pk}/messages/", {"body": "Hello?"}, format="json")
        self.assertEqual(send.call_count, 0)

        self.client.force_authenticate(self.agronomist)
        self.client.post(
            f"/api/submissions/{pk}/messages/", {"body": "Spray copper today."}, format="json"
        )
        sent = self.events(send)
        self.assertEqual(
            sent[0]["phone-en"],
            ("New message from agronomist", "Spray copper today.", "new_message"),
        )
        data = send.call_args_list[0].args[0]["phone-en"][2]
        self.assertEqual(data["message_id"], Message.objects.latest("id").pk)

    def test_stale_tokens_are_forgotten(self, send):
        send.return_value = ["phone-fr"]
        self.diagnosed_submission()
        self.assertEqual(list(DeviceToken.objects.values_list("token", flat=True)), ["phone-en"])

    def test_a_failing_push_never_breaks_the_request(self, send):
        send.side_effect = RuntimeError("FCM is down")
        self.assertEqual(self.submit().status_code, 201)

    @override_settings(FIREBASE_CREDENTIALS="")
    def test_nothing_is_sent_without_push_configuration(self, send):
        self.diagnosed_submission()
        self.assertEqual(send.call_count, 0)

    def test_farmers_without_a_phone_are_skipped(self, send):
        DeviceToken.objects.all().delete()
        self.diagnosed_submission()
        self.assertEqual(send.call_count, 0)


class ChatSummaryTests(WorkflowTestCase):
    def test_submissions_carry_their_message_count_and_latest_message(self):
        pk = self.diagnosed_submission()["id"]
        self.client.force_authenticate(self.farmer)
        empty = self.client.get(f"/api/submissions/{pk}/").data
        self.assertEqual(empty["message_count"], 0)
        self.assertIsNone(empty["last_message"])

        self.client.post(f"/api/submissions/{pk}/messages/", {"body": "First"}, format="json")
        self.client.force_authenticate(self.agronomist)
        self.client.post(f"/api/submissions/{pk}/messages/", {"body": "Answer"}, format="json")

        self.client.force_authenticate(self.farmer)
        listed = self.client.get("/api/submissions/").data["results"][0]
        detail = self.client.get(f"/api/submissions/{pk}/").data
        for data in (listed, detail):
            self.assertEqual(data["message_count"], 2)
            self.assertEqual(data["last_message"]["body"], "Answer")
            self.assertEqual(data["last_message"]["sender_role"], "agronomist")
            self.assertEqual(data["last_message"]["sender_name"], "agronomist")

    def test_listing_loads_latest_messages_in_one_query(self):
        for _ in range(3):
            pk = self.diagnosed_submission()["id"]
            Message.objects.create(submission_id=pk, sender=self.farmer, body="Hi")
        self.client.force_authenticate(self.farmer)
        # count, page, last messages, plus the per-request auth/throttle lookups: not one per row.
        with self.assertNumQueries(3):
            response = self.client.get("/api/submissions/")
        self.assertEqual(len(response.data["results"]), 3)
