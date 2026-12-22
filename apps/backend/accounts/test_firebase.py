from unittest.mock import patch

from django.core.cache import cache
from django.test import TestCase, override_settings
from rest_framework.test import APIClient

from . import firebase
from .firebase import FirebaseNotConfigured, InvalidFirebaseToken
from .models import DeviceToken, User

URL = "/api/auth/token/firebase/"


def claims(uid="uid-1", email="grower@example.com", verified=False, name=""):
    return {"uid": uid, "email": email, "email_verified": verified, "name": name}


@override_settings(FIREBASE_PROJECT_ID="agrisense-test")
class FirebaseSignInTests(TestCase):
    def setUp(self):
        cache.clear()
        self.client = APIClient()

    def sign_in(self, token_claims, full_name=None):
        body = {"id_token": "firebase-id-token"}
        if full_name is not None:
            body["full_name"] = full_name
        with patch("accounts.views.verify_id_token", return_value=token_claims) as verify:
            response = self.client.post(URL, body, format="json")
        verify.assert_called_once_with("firebase-id-token")
        return response

    def test_first_sign_in_creates_a_farmer_and_returns_tokens(self):
        response = self.sign_in(claims(), full_name="Amira Ben Salah")

        self.assertEqual(response.status_code, 201)
        self.assertTrue(response.data["created"])
        self.assertIn("access", response.data)
        self.assertIn("refresh", response.data)
        user = User.objects.get(firebase_uid="uid-1")
        self.assertEqual(user.role, User.Role.FARMER)
        self.assertEqual(user.email, "grower@example.com")
        self.assertEqual(user.first_name, "Amira Ben Salah")
        self.assertEqual(user.username, "grower")
        # Firebase holds the credentials: no password sign-in on this account.
        self.assertFalse(user.has_usable_password())

        me = self.client.get(
            "/api/auth/me/", HTTP_AUTHORIZATION=f"Bearer {response.data['access']}"
        )
        self.assertEqual(me.status_code, 200)
        self.assertEqual(me.data["id"], user.pk)

    def test_next_sign_in_returns_the_same_account(self):
        first = self.sign_in(claims(), full_name="Amira")
        again = self.sign_in(claims())

        self.assertEqual(again.status_code, 200)
        self.assertFalse(again.data["created"])
        self.assertEqual(again.data["user"]["id"], first.data["user"]["id"])
        self.assertEqual(User.objects.filter(firebase_uid="uid-1").count(), 1)

    def test_google_name_is_used_when_the_app_sends_none(self):
        self.sign_in(claims(verified=True, name="Karim Haddad"))
        self.assertEqual(User.objects.get(firebase_uid="uid-1").first_name, "Karim Haddad")

    def test_usernames_stay_unique(self):
        User.objects.create_user("grower", email="someone@else.com", password="x" * 14)
        self.sign_in(claims())
        self.assertEqual(User.objects.get(firebase_uid="uid-1").username, "grower2")

    def test_verified_email_links_the_existing_account(self):
        existing = User.objects.create_user(
            "fieldgrower", email="Grower@example.com", password="FieldNotes!2026"
        )
        response = self.sign_in(claims(verified=True))

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["user"]["id"], existing.pk)
        existing.refresh_from_db()
        self.assertEqual(existing.firebase_uid, "uid-1")

    def test_unverified_email_cannot_take_over_an_existing_account(self):
        existing = User.objects.create_user(
            "fieldgrower", email="grower@example.com", password="FieldNotes!2026"
        )
        response = self.sign_in(claims(verified=False))

        self.assertEqual(response.status_code, 409)
        existing.refresh_from_db()
        self.assertIsNone(existing.firebase_uid)
        self.assertEqual(User.objects.count(), 1)

    def test_an_account_linked_to_another_firebase_user_is_refused(self):
        User.objects.create_user(
            "fieldgrower", email="grower@example.com", password="x" * 14, firebase_uid="uid-other"
        )
        self.assertEqual(self.sign_in(claims(verified=True)).status_code, 409)

    def test_disabled_accounts_are_refused(self):
        User.objects.create_user(
            "fieldgrower", email="g@example.com", firebase_uid="uid-1", is_active=False
        )
        self.assertEqual(self.sign_in(claims(email="g@example.com")).status_code, 403)

    def test_invalid_token_is_unauthorized(self):
        with patch("accounts.views.verify_id_token", side_effect=InvalidFirebaseToken("bad")):
            response = self.client.post(URL, {"id_token": "forged"}, format="json")
        self.assertEqual(response.status_code, 401)
        self.assertEqual(User.objects.count(), 0)

    def test_unconfigured_server_answers_503(self):
        with patch("accounts.views.verify_id_token", side_effect=FirebaseNotConfigured()):
            response = self.client.post(URL, {"id_token": "anything"}, format="json")
        self.assertEqual(response.status_code, 503)

    def test_token_is_required(self):
        self.assertEqual(self.client.post(URL, {}, format="json").status_code, 400)


@override_settings(FIREBASE_PROJECT_ID="", FIREBASE_CREDENTIALS="")
class FirebaseNotConfiguredTests(TestCase):
    def test_real_verifier_reports_missing_configuration(self):
        cache.clear()
        response = APIClient().post(URL, {"id_token": "anything"}, format="json")
        self.assertEqual(response.status_code, 503)


class DeviceRegistrationTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.farmer = User.objects.create_user("farmer", password="x" * 14)
        self.other = User.objects.create_user("other", password="x" * 14)

    def test_registers_and_updates_a_device(self):
        self.client.force_authenticate(self.farmer)
        first = self.client.post("/api/auth/devices/", {"token": "fcm-1"}, format="json")
        self.assertEqual(first.status_code, 204)
        self.client.post("/api/auth/devices/", {"token": "fcm-1", "language": "ar"}, format="json")

        device = DeviceToken.objects.get(token="fcm-1")
        self.assertEqual(device.user, self.farmer)
        self.assertEqual(device.language, "ar")

    def test_a_token_moves_to_the_account_signed_in_now(self):
        DeviceToken.objects.create(user=self.other, token="fcm-1")
        self.client.force_authenticate(self.farmer)
        self.client.post("/api/auth/devices/", {"token": "fcm-1"}, format="json")
        self.assertEqual(DeviceToken.objects.get(token="fcm-1").user, self.farmer)

    def test_unknown_language_is_rejected(self):
        self.client.force_authenticate(self.farmer)
        response = self.client.post(
            "/api/auth/devices/", {"token": "fcm-1", "language": "de"}, format="json"
        )
        self.assertEqual(response.status_code, 400)

    def test_unregister_only_removes_own_tokens(self):
        DeviceToken.objects.create(user=self.farmer, token="mine")
        DeviceToken.objects.create(user=self.other, token="theirs")
        self.client.force_authenticate(self.farmer)

        for token in ("mine", "theirs"):
            response = self.client.post(
                "/api/auth/devices/unregister/", {"token": token}, format="json"
            )
            self.assertEqual(response.status_code, 204)
        self.assertEqual(list(DeviceToken.objects.values_list("token", flat=True)), ["theirs"])

    def test_requires_authentication(self):
        response = self.client.post("/api/auth/devices/", {"token": "x"}, format="json")
        self.assertEqual(response.status_code, 401)


def _rsa_key_pair():
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import rsa

    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    private_pem = key.private_bytes(
        serialization.Encoding.PEM,
        serialization.PrivateFormat.PKCS8,
        serialization.NoEncryption(),
    )
    public_pem = key.public_key().public_bytes(
        serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo
    )
    return private_pem, public_pem


@override_settings(FIREBASE_PROJECT_ID="agrisense-test", FIREBASE_CREDENTIALS="")
class VerifyIdTokenTests(TestCase):
    """The real verification path, with tokens signed by a local key standing in for Google's."""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.private_pem, cls.public_pem = _rsa_key_pair()

    def setUp(self):
        keys = patch("google.oauth2.id_token._fetch_certs", return_value={"key-1": self.public_pem})
        keys.start()
        self.addCleanup(keys.stop)

    def token(self, **overrides):
        import time

        from google.auth import crypt, jwt

        now = int(time.time())
        claims = {
            "iss": "https://securetoken.google.com/agrisense-test",
            "aud": "agrisense-test",
            "sub": "firebase-uid-1",
            "iat": now,
            "exp": now + 3600,
            "auth_time": now,
            "email": "grower@example.com",
            "email_verified": True,
        }
        claims.update(overrides)
        claims = {k: v for k, v in claims.items() if v is not None}
        signer = crypt.RSASigner.from_string(self.private_pem, key_id="key-1")
        return jwt.encode(signer, claims).decode()

    def test_a_valid_token_is_accepted_without_service_account_credentials(self):
        claims = firebase.verify_id_token(self.token())
        self.assertEqual(claims["uid"], "firebase-uid-1")
        self.assertEqual(claims["email"], "grower@example.com")

    def test_tokens_for_another_project_or_issuer_are_refused(self):
        for overrides in (
            {"aud": "someone-elses-project"},
            {"iss": "https://securetoken.google.com/someone-elses-project"},
            {"iss": "https://accounts.google.com"},
        ):
            with self.subTest(**overrides), self.assertRaises(firebase.InvalidFirebaseToken):
                firebase.verify_id_token(self.token(**overrides))

    def test_expired_unsigned_or_subjectless_tokens_are_refused(self):
        import time

        past = int(time.time()) - 7200
        for token in (
            self.token(iat=past - 3600, exp=past),
            self.token(sub=None),
            self.token(sub=""),
            self.token()[:-8] + "AAAAAAAA",
            "not-a-real-token",
        ):
            with self.subTest(token=token[:20]), self.assertRaises(firebase.InvalidFirebaseToken):
                firebase.verify_id_token(token)

    def test_the_endpoint_answers_401_for_a_bad_token_and_signs_in_with_a_good_one(self):
        url = "/api/auth/token/firebase/"
        bad = self.client.post(
            url, {"id_token": "not-a-real-token"}, content_type="application/json"
        )
        self.assertEqual(bad.status_code, 401)

        good = self.client.post(url, {"id_token": self.token()}, content_type="application/json")
        self.assertEqual(good.status_code, 201)
        self.assertEqual(good.json()["user"]["email"], "grower@example.com")

    def test_unreachable_google_keys_are_a_server_problem(self):
        from google.auth import exceptions

        with (
            patch(
                "google.oauth2.id_token._fetch_certs", side_effect=exceptions.TransportError("down")
            ),
            self.assertRaises(firebase.FirebaseNotConfigured),
        ):
            firebase.verify_id_token(self.token())
