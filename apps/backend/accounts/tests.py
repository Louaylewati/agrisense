from io import StringIO
from unittest import mock

from django.core.cache import cache
from django.core.management import CommandError, call_command
from django.test import TestCase, override_settings
from rest_framework.test import APIClient
from rest_framework.throttling import SimpleRateThrottle

from .models import User


class AuthenticationApiTests(TestCase):
    def setUp(self):
        cache.clear()  # Throttle counters live in the cache; start each test from zero.
        self.client = APIClient()
        self.password = "FieldNotes!2026"
        self.user = User.objects.create_user(
            username="fieldgrower",
            email="grower@example.com",
            first_name="Field Grower",
            password=self.password,
            role=User.Role.FARMER,
        )

    def test_registration_creates_user_and_sets_http_only_tokens(self):
        response = self.client.post(
            "/api/auth/register/",
            {
                "username": "newgrower",
                "email": "new@example.com",
                "first_name": "New Grower",
                "password": self.password,
            },
            format="json",
        )

        self.assertEqual(response.status_code, 201)
        created_user = User.objects.get(username="newgrower")
        self.assertTrue(created_user.check_password(self.password))
        self.assertEqual(created_user.role, User.Role.FARMER)
        self.assertNotIn("password", response.data)
        self.assertTrue(response.cookies["access"]["httponly"])
        self.assertTrue(response.cookies["refresh"]["httponly"])

    def test_registration_only_creates_farmers(self):
        for role in (User.Role.AGRONOMIST, User.Role.ADMIN):
            with self.subTest(role=role):
                response = self.client.post(
                    "/api/auth/register/",
                    {
                        "username": f"new{role}",
                        "email": f"{role}@example.com",
                        "first_name": "Someone",
                        "password": self.password,
                        "role": role,
                    },
                    format="json",
                )

                self.assertEqual(response.status_code, 400)
                self.assertIn("farmer accounts only", str(response.data["role"]))
                self.assertFalse(User.objects.filter(username=f"new{role}").exists())

    def test_registration_still_accepts_an_explicit_farmer_role(self):
        response = self.client.post(
            "/api/auth/register/",
            {
                "username": "oldclient",
                "email": "old@example.com",
                "first_name": "Old Client",
                "password": self.password,
                "role": User.Role.FARMER,
            },
            format="json",
        )

        self.assertEqual(response.status_code, 201)
        self.assertEqual(User.objects.get(username="oldclient").role, User.Role.FARMER)

    # DRF copies the rates onto the throttle class at import, so patch them there.
    @mock.patch.dict(
        SimpleRateThrottle.THROTTLE_RATES,
        {"anon": "1000/min", "login": "3/min", "register": "2/hour"},
    )
    def test_sign_in_and_sign_up_have_their_own_rate_limits(self):
        for attempt in range(3):
            response = self.client.post(
                "/api/auth/login/",
                {"identifier": f"nobody{attempt}", "password": "whatever-password"},
                format="json",
            )
            self.assertEqual(response.status_code, 401)
        throttled = self.client.post(
            "/api/auth/login/",
            {"identifier": "nobody", "password": "whatever-password"},
            format="json",
        )
        self.assertEqual(throttled.status_code, 429)

        statuses = [
            self.client.post("/api/auth/register/", {}, format="json").status_code for _ in range(3)
        ]
        self.assertEqual(statuses, [400, 400, 429])

    def test_login_accepts_username_or_email_and_me_uses_access_cookie(self):
        for identifier in ("fieldgrower", "GROWER@example.com"):
            with self.subTest(identifier=identifier):
                response = self.client.post(
                    "/api/auth/login/",
                    {"identifier": identifier, "password": self.password},
                    format="json",
                )
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response.data["username"], self.user.username)
                self.assertIn("access", response.cookies)

        response = self.client.get("/api/auth/me/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["username"], self.user.username)

    def test_login_rejects_invalid_credentials(self):
        response = self.client.post(
            "/api/auth/login/",
            {"identifier": self.user.username, "password": "incorrect-password"},
            format="json",
        )

        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.data["detail"], "Invalid username/email or password.")

    def test_rule_6_five_failed_logins_lock_the_account(self):
        for _ in range(5):
            self.client.post(
                "/api/auth/login/",
                {"identifier": self.user.username, "password": "incorrect-password"},
                format="json",
            )

        response = self.client.post(
            "/api/auth/login/",
            {"identifier": self.user.username, "password": self.password},
            format="json",
        )

        self.assertEqual(response.status_code, 429)
        self.assertNotIn("access", response.cookies)


class MobileTokenApiTests(TestCase):
    """The Flutter app signs in with tokens in the body and sends them as a Bearer header."""

    def setUp(self):
        cache.clear()
        self.client = APIClient(enforce_csrf_checks=True)
        self.password = "FieldNotes!2026"
        self.user = User.objects.create_user(
            username="fieldgrower",
            email="grower@example.com",
            first_name="Field Grower",
            password=self.password,
            role=User.Role.FARMER,
        )

    def token_login(self, identifier="grower@example.com", password=None):
        return self.client.post(
            "/api/auth/token/",
            {"identifier": identifier, "password": password or self.password},
            format="json",
        )

    def test_token_login_returns_tokens_in_the_body_and_no_cookies(self):
        response = self.token_login()

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["user"]["username"], "fieldgrower")
        self.assertTrue(response.data["access"])
        self.assertTrue(response.data["refresh"])
        self.assertNotIn("access", response.cookies)

    def test_bearer_token_authenticates_writes_without_csrf(self):
        access = self.token_login().data["access"]
        self.client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")

        self.assertEqual(self.client.get("/api/auth/me/").data["username"], "fieldgrower")
        # A POST with a Bearer token needs no CSRF token (enforce_csrf_checks is on).
        response = self.client.post("/api/regions/", {"name": "Sfax", "country": "Tunisia"})
        self.assertEqual(response.status_code, 403)  # Farmers cannot add regions: auth worked.

    def test_invalid_bearer_token_is_rejected(self):
        self.client.credentials(HTTP_AUTHORIZATION="Bearer not-a-token")
        self.assertEqual(self.client.get("/api/auth/me/").status_code, 401)

    def test_token_login_rejects_invalid_credentials(self):
        response = self.token_login(password="incorrect-password")
        self.assertEqual(response.status_code, 401)
        self.assertNotIn("access", response.data)

    def test_token_registration_creates_a_farmer_and_signs_in(self):
        response = self.client.post(
            "/api/auth/token/register/",
            {
                "username": "newgrower",
                "email": "new@example.com",
                "first_name": "New Grower",
                "password": self.password,
            },
            format="json",
        )

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["user"]["role"], "farmer")
        self.assertTrue(response.data["access"])
        self.assertNotIn("access", response.cookies)

    def test_refresh_rotates_and_the_old_refresh_token_stops_working(self):
        refresh = self.token_login().data["refresh"]

        rotated = self.client.post("/api/auth/token/refresh/", {"refresh": refresh}, format="json")
        self.assertEqual(rotated.status_code, 200)
        self.assertNotEqual(rotated.data["refresh"], refresh)
        self.assertEqual(rotated.data["user"]["id"], self.user.pk)

        reused = self.client.post("/api/auth/token/refresh/", {"refresh": refresh}, format="json")
        self.assertEqual(reused.status_code, 401)

    def test_logout_revokes_the_refresh_token(self):
        refresh = self.token_login().data["refresh"]

        logout = self.client.post("/api/auth/token/logout/", {"refresh": refresh}, format="json")
        self.assertEqual(logout.status_code, 204)

        response = self.client.post("/api/auth/token/refresh/", {"refresh": refresh}, format="json")
        self.assertEqual(response.status_code, 401)

    def test_refresh_rejects_tokens_of_deactivated_users(self):
        refresh = self.token_login().data["refresh"]
        User.objects.filter(pk=self.user.pk).update(is_active=False)

        response = self.client.post("/api/auth/token/refresh/", {"refresh": refresh}, format="json")
        self.assertEqual(response.status_code, 401)


class UserManagementApiTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.admin = User.objects.create_user("boss", password="AdminPassword!2026", role=User.Role.ADMIN)
        self.farmer = User.objects.create_user("grower", password="FarmPassword!2026")

    def test_admin_can_list_users_and_change_role_and_active_state(self):
        self.client.force_authenticate(self.admin)

        listing = self.client.get("/api/users/", {"role": "farmer"})
        self.assertEqual([user["username"] for user in listing.data["results"]], ["grower"])

        response = self.client.patch(
            f"/api/users/{self.farmer.pk}/",
            {"role": User.Role.AGRONOMIST, "is_active": False},
            format="json",
        )
        self.assertEqual(response.status_code, 200)
        self.farmer.refresh_from_db()
        self.assertEqual(self.farmer.role, User.Role.AGRONOMIST)
        self.assertFalse(self.farmer.is_active)

    def test_admin_cannot_demote_or_deactivate_themselves(self):
        self.client.force_authenticate(self.admin)
        for change in ({"role": User.Role.FARMER}, {"is_active": False}):
            with self.subTest(change=change):
                response = self.client.patch(f"/api/users/{self.admin.pk}/", change, format="json")
                self.assertEqual(response.status_code, 400)

    def test_non_admins_cannot_manage_users(self):
        self.client.force_authenticate(self.farmer)
        self.assertEqual(self.client.get("/api/users/").status_code, 403)


class BootstrapAdminCommandTests(TestCase):
    env = {
        "ADMIN_USERNAME": "siteadmin",
        "ADMIN_EMAIL": "admin@example.com",
        "ADMIN_PASSWORD": "HarvestGate!2026",
    }

    def run_command(self, env):
        with mock.patch.dict("os.environ", env):
            call_command("bootstrap_admin", stdout=StringIO())

    def test_creates_superuser_with_admin_role(self):
        self.run_command(self.env)

        admin = User.objects.get(username="siteadmin")
        self.assertTrue(admin.is_superuser)
        self.assertTrue(admin.is_staff)
        self.assertEqual(admin.role, User.Role.ADMIN)
        self.assertTrue(admin.check_password("HarvestGate!2026"))

    def test_leaves_existing_admin_untouched(self):
        self.run_command(self.env)
        self.run_command({**self.env, "ADMIN_PASSWORD": "AnotherSecret!2026"})

        admin = User.objects.get(username="siteadmin")
        self.assertTrue(admin.check_password("HarvestGate!2026"))

    def test_skips_when_not_configured(self):
        self.run_command({"ADMIN_USERNAME": "", "ADMIN_PASSWORD": ""})

        self.assertFalse(User.objects.filter(is_superuser=True).exists())

    def test_rejects_weak_password(self):
        with self.assertRaises(CommandError):
            self.run_command({**self.env, "ADMIN_PASSWORD": "short"})

        self.assertFalse(User.objects.filter(username="siteadmin").exists())

    def test_creates_demo_farmer_when_configured(self):
        self.run_command(
            {**self.env, "FARMER_USERNAME": "demofarmer", "FARMER_PASSWORD": "GreenField!2026"}
        )

        farmer = User.objects.get(username="demofarmer")
        self.assertEqual(farmer.role, User.Role.FARMER)
        self.assertFalse(farmer.is_staff)
        self.assertFalse(farmer.is_superuser)
        self.assertTrue(farmer.check_password("GreenField!2026"))

    def test_creates_demo_agronomist_when_configured(self):
        self.run_command(
            {**self.env, "AGRONOMIST_USERNAME": "demoagro", "AGRONOMIST_PASSWORD": "LeafCheck!2026"}
        )

        agronomist = User.objects.get(username="demoagro")
        self.assertEqual(agronomist.role, User.Role.AGRONOMIST)
        self.assertFalse(agronomist.is_staff)
        self.assertFalse(agronomist.is_superuser)
        self.assertTrue(agronomist.check_password("LeafCheck!2026"))


class DevCredentialsApiTests(TestCase):
    env = {
        "ADMIN_USERNAME": "siteadmin",
        "ADMIN_PASSWORD": "HarvestGate!2026",
        "FARMER_USERNAME": "demofarmer",
        "FARMER_PASSWORD": "GreenField!2026",
        "AGRONOMIST_USERNAME": "demoagro",
        "AGRONOMIST_PASSWORD": "LeafCheck!2026",
    }

    def get(self, env=None):
        with mock.patch.dict("os.environ", env if env is not None else self.env):
            return APIClient().get("/api/auth/dev-credentials/")

    @override_settings(DEBUG=True)
    def test_returns_bootstrap_credentials_in_debug(self):
        response = self.get()

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            response.data,
            [
                {"role": "admin", "identifier": "siteadmin", "password": "HarvestGate!2026"},
                {"role": "farmer", "identifier": "demofarmer", "password": "GreenField!2026"},
                {"role": "agronomist", "identifier": "demoagro", "password": "LeafCheck!2026"},
            ],
        )

    @override_settings(DEBUG=True)
    def test_lists_only_configured_accounts(self):
        only_admin = {
            **self.env,
            "FARMER_USERNAME": "",
            "FARMER_PASSWORD": "",
            "AGRONOMIST_USERNAME": "",
            "AGRONOMIST_PASSWORD": "",
        }
        self.assertEqual([account["role"] for account in self.get(only_admin).data], ["admin"])

        nothing = {key: "" for key in self.env}
        self.assertEqual(self.get(nothing).status_code, 404)

    @override_settings(DEBUG=False)
    def test_hidden_outside_debug(self):
        self.assertEqual(self.get().status_code, 404)
