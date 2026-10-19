from django.test import TestCase
from rest_framework.test import APIClient

from .models import User


class AuthenticationApiTests(TestCase):
    def setUp(self):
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
                "role": User.Role.AGRONOMIST,
            },
            format="json",
        )

        self.assertEqual(response.status_code, 201)
        created_user = User.objects.get(username="newgrower")
        self.assertTrue(created_user.check_password(self.password))
        self.assertEqual(created_user.role, User.Role.AGRONOMIST)
        self.assertNotIn("password", response.data)
        self.assertTrue(response.cookies["access"]["httponly"])
        self.assertTrue(response.cookies["refresh"]["httponly"])

    def test_registration_rejects_admin_role(self):
        response = self.client.post(
            "/api/auth/register/",
            {
                "username": "newadmin",
                "email": "admin@example.com",
                "first_name": "New Admin",
                "password": self.password,
                "role": User.Role.ADMIN,
            },
            format="json",
        )

        self.assertEqual(response.status_code, 400)
        self.assertFalse(User.objects.filter(username="newadmin").exists())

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
