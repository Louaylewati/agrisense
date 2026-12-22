# AgriSense Backend: The Django Technologies We Used

This document explains, one Django concept at a time, what each concept is and how AgriSense
uses it. It covers the Django side only.

**The project in one paragraph:** AgriSense lets farmers upload a photo of a sick crop leaf. An
AI model predicts the disease, and an agronomist then confirms or corrects the prediction. The
Django backend stores all of this data and exposes it as a **REST API** (JSON). The Angular
dashboard and the mobile app call that API.

---

## 1. Project and apps

**What it is:** A Django **project** holds the global configuration (settings and root URLs).
An **app** is a self-contained module for one area of the system, with its own models, views,
URLs and tests.

**In AgriSense:**

| Folder | Type | Responsibility |
| --- | --- | --- |
| `config/` | project | `settings.py`, the root `urls.py`, `wsgi.py`/`asgi.py` (entry points for the web server) |
| `accounts/` | app | Users, roles, login/logout, user management |
| `core/` | app | The business domain: crops, submissions, diagnoses, corrections, statistics |

Both apps are activated by listing them in `INSTALLED_APPS` in `config/settings.py`.
`manage.py` is the command-line tool for everything else (`runserver`, `migrate`, `test`, and so on).

---

## 2. Settings (`config/settings.py`)

**What it is:** A single Python file that configures the whole project: database, installed
apps, middleware, security and authentication.

**In AgriSense:**
- Values come from environment variables (a `.env` file), read with **python-decouple**, so no
  secrets are stored in the code:
  ```python
  SECRET_KEY = config("SECRET_KEY")
  DEBUG = config("DEBUG", default=False, cast=bool)
  ```
- **The database changes with the environment.** If `POSTGRES_DB` is set (Docker), Django uses
  PostgreSQL. Otherwise it uses **SQLite** (local development). The application code is the same
  either way, because the ORM hides the difference.
- The settings also hold the configuration for DRF, JWT, CORS, security headers and uploads
  (sections below).

---

## 3. Models and the ORM

**What it is:** A **model** is a Python class that represents a database table. Each attribute is
a column. The **ORM** (Object-Relational Mapper) lets you query the database in Python instead of
writing SQL.

**In AgriSense:** `core/models.py` and `accounts/models.py`.

```python
class Submission(models.Model):
    farmer = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)
    crop   = models.ForeignKey(Crop, on_delete=models.PROTECT)
    image  = models.ImageField(upload_to="submissions/%Y/%m/")
    status = models.CharField(max_length=16, choices=Status.choices, default=Status.SUBMITTED)
    submitted_at = models.DateTimeField(auto_now_add=True)
```

| Model | Represents |
| --- | --- |
| `User` | An account with a `role` (farmer / agronomist / admin) |
| `Crop`, `Region`, `Disease` | Reference data (lists of crops, regions and diseases with advice) |
| `Submission` | A leaf photo uploaded by a farmer |
| `Diagnosis` | The AI model's prediction for a submission |
| `Correction` | The agronomist's verdict on that prediction |
| `Message` | A chat message between the farmer and agronomists about a submission |

**Model features we use:**

- **Field types:** `CharField`, `TextField`, `DecimalField` (GPS coordinates), `FloatField`
  (confidence), `JSONField` (per-class scores), `ImageField` (the photo), `DateTimeField`.
- **Relationships:**
  - `ForeignKey` (many-to-one): one farmer has many submissions.
  - `OneToOneField`: one submission has at most one diagnosis, and one diagnosis has at most one
    correction.
  - `ManyToManyField`: a disease can affect several crops.
- **`on_delete` behaviour:** `CASCADE` (deleting a user deletes their submissions), `PROTECT`
  (a crop that is in use cannot be deleted), `SET_NULL`.
- **`TextChoices`:** enumerated values for `role` and `status`.
- **Validators:** `MinValueValidator`/`MaxValueValidator` on latitude, longitude and confidence.
- **`Meta` options:** default `ordering`, a `UniqueConstraint` (region name + country),
  `verbose_name_plural`.
- **Methods on the model:** business logic lives on the model itself. `Submission.advance_to()`
  enforces the order *submitted → diagnosed → reviewed → closed*. `User.save()` is overridden so
  that a superuser is always given the `admin` role.

**ORM queries used in the views:**

| Feature | Example in the code | Purpose |
| --- | --- | --- |
| `filter()` / `get()` | `Submission.objects.filter(farmer=user)` | A farmer sees only their own submissions |
| `select_related()` | `.select_related("farmer", "crop", "diagnosis__correction")` | Fetches related rows in a single SQL query (avoids the "N+1" problem) |
| `prefetch_related()` | `Disease.objects.prefetch_related("crops")` | The same idea for many-to-many relations |
| `annotate()` + `Count`/`Avg` | statistics by status and by crop | `GROUP BY` and aggregates computed in the database |
| `F()` | compare the corrected class with the predicted class | Compare two columns of the same row |
| `Coalesce()` | use the corrected label, otherwise the predicted label | SQL `COALESCE` |
| `TruncDate()` | number of submissions per day | Group rows by date |
| `transaction.atomic()` + `select_for_update()` | review and close a submission | Lock the row so that two users cannot change it at the same time |

---

## 4. Migrations

**What it is:** Migrations are files generated by `makemigrations` that describe changes to the
database schema. `migrate` applies them. This keeps the database schema under version control.

**In AgriSense:**
- `accounts/migrations/0001_initial.py`: the custom `User` table.
- `core/migrations/0001` and `0002`: the domain tables.
- `core/migrations/0003_seed_reference_data.py`: a **data migration** (`RunPython`). Instead of
  changing the schema, it **inserts initial data**: 5 crops (Bean, Cucumber, Grape, Tomato,
  Wheat) and 3 diseases (Healthy, Powdery, Rust) with their advice text.

---

## 5. URLs (routing)

**What it is:** `urls.py` files map a URL path to a view. The root `urls.py` can delegate to each
app with `include()`.

**In AgriSense:**

```python
# config/urls.py (root)
urlpatterns = [
    path("admin/", admin.site.urls),                  # Django admin site
    path("api/auth/", include("accounts.urls")),      # → accounts app
    path("api/users/", UserListView.as_view()),
    path("api/", include("core.urls")),               # → core app
    path("api/schema/", SpectacularAPIView.as_view()),# OpenAPI documentation
]

# core/urls.py
path("submissions/<int:pk>/review/", SubmissionReviewView.as_view(), name="submission-review")
```

- `<int:pk>` is a **path converter**: it captures the ID from the URL and passes it to the view.
- `name=` gives each route a name so it can be referred to elsewhere (tests, `reverse()`).
- `static(...)` serves the uploaded photos (`/media/`) in development when `DEBUG=True`.

---

## 6. Views

**What it is:** A view receives an HTTP request and returns a response. Django offers function
views and class-based views. Since we build an API, we use the views from **Django REST
Framework** (DRF).

**In AgriSense:** all views are **class-based**.

| Type | Used for | Example |
| --- | --- | --- |
| `APIView` | Custom logic with explicit `get()`/`post()` methods | `LoginView`, `SubmissionReviewView`, `StatsView` |
| `generics.ListCreateAPIView` | List (GET) + create (POST) with almost no code | `SubmissionListCreateView`, `CropListView` |
| `generics.RetrieveAPIView` | Detail of one object | `SubmissionDetailView` |
| `generics.RetrieveUpdateAPIView` | Detail + update | `UserDetailView` (admin changes a user's role) |
| `generics.ListAPIView` | List only | `UserListView`, `AuditLogView` |

Techniques we use:
- **Inheritance:** `ReferenceListView` is a base class shared by the crops, regions and diseases
  views.
- **`get_queryset()`:** returns different data depending on the user (a farmer sees only their own
  submissions).
- **`get_permissions()`:** different permissions per HTTP method (everyone can read, only an admin
  can create).
- **Non-JSON responses:** `TrainingSetExportView` returns a **CSV file** through Django's
  `HttpResponse` and the `csv` module.

---

## 7. Templates: not used (apart from the admin site)

**What it is:** Templates (`.html` files with the `{{ variable }}` and `{% tag %}` syntax) let
Django generate HTML pages on the server.

**In AgriSense:** we **do not use templates** for the user interface. This is an architecture
choice:
- Django is a **pure JSON API** (a *headless* backend). It returns data, not pages.
- The interface is built in **Angular** (the dashboard), which calls the API.
- This lets the same API serve other clients, such as a mobile app.

The project contains no `templates/` folder. The `TEMPLATES` setting stays enabled only because
the **Django admin site** uses its built-in templates. We also turned off DRF's HTML "browsable
API" (`DEFAULT_RENDERER_CLASSES = JSONRenderer`), so the API returns only JSON.

The equivalent of Django **forms** is not used either: DRF **serializers** take their place (next
section).

---

## 8. Serializers (Django REST Framework)

**What it is:** A serializer converts Python objects and models to JSON and back, and
**validates** incoming data. It plays the same role as Django forms, but for an API.

**In AgriSense:** `core/serializers.py`, plus serializers inside `accounts/views.py`.

- **`ModelSerializer`:** generates its fields from the model (`SubmissionSerializer`,
  `CropSerializer`, and so on).
- **Plain `Serializer`:** for data that is not a model (`LoginSerializer`,
  `RegistrationSerializer`, `ReviewSerializer`, `PredictionResultSerializer`).
- **Nested serializers:** a submission contains its diagnosis, which contains its correction.
- **`SerializerMethodField`:** computed fields (`farmer_name`, `verified_label`).
- **`source=`:** exposes a related field (`crop_name` ← `crop.name`).
- **`read_only_fields` / `write_only=True`:** the password is never sent back, and the status
  cannot be changed directly.
- **Validation:**
  - `validate_<field>()`: for example `validate_image`, which accepts only JPEG/PNG/WebP files of
    5 MB or less, or `validate_email` (unique).
  - `validate()`: checks across several fields, such as "latitude and longitude together or not at
    all" and "only a farmer can submit".
- **Validating the AI output:** `PredictionResultSerializer` checks what the ML model returns
  before anything is saved.

---

## 9. Authentication and the custom user model

**What it is:** Django ships with a complete authentication system (`django.contrib.auth`). You
can replace the default `User` model with your own.

**In AgriSense:**
- **Custom user:** `accounts.User` extends `AbstractUser` and adds a `role` field. It is declared
  with `AUTH_USER_MODEL = "accounts.User"`.
- **Password hashing:** Argon2 (`PASSWORD_HASHERS`), with validators requiring a minimum of 12
  characters, not a common password, not only digits, and not similar to the username.
- **`authenticate()`:** the standard Django function, called in `LoginView`. Logging in with an
  email address works by looking up the matching username first.
- **JWT in HttpOnly cookies:** with `djangorestframework-simplejwt`, the tokens are placed in
  cookies that JavaScript cannot read, which protects them against XSS. A custom authentication
  class (`accounts/authentication.py → CookieJWTAuthentication`) reads the `access` cookie and
  **checks the CSRF token**.
- **Refresh tokens** are rotated and blacklisted after use (the `token_blacklist` app).
- **Mobile app: Bearer tokens.** The Flutter app gets the same JWTs in the JSON body and sends
  `Authorization: Bearer <access>` (`/api/auth/token/…`); no cookies or CSRF are involved.
- **Firebase sign-in for the mobile app** (`accounts/firebase.py`, `FirebaseTokenView`). The app
  signs in with Firebase Authentication and posts the Firebase ID token to
  `/api/auth/token/firebase/`. Django verifies it with `google-auth` against Google's public
  keys (signature, expiry, audience and issuer = `FIREBASE_PROJECT_ID`, a user ID), so no
  service-account key is needed for this. The user is found by `User.firebase_uid`, else linked
  by verified email, else created as a farmer with no usable password; the view then returns
  normal AgriSense tokens.
- **Push devices:** `DeviceToken` stores each phone's Firebase installation ID and language
  (`/api/auth/devices/`). `core/notifications.py` queues a background task after the database
  commit, which sends the message with `firebase-admin` (needs `FIREBASE_CREDENTIALS`) and
  deletes devices Firebase reports as gone.

---

## 10. Permissions

**What it is:** DRF checks before each view whether the user has the right to call it.

**In AgriSense:** `accounts/permissions.py` defines role-based permissions:

```python
class HasRole(BasePermission):
    allowed = ()
    def has_permission(self, request, view):
        return request.user.is_authenticated and request.user.role in self.allowed

class IsAgronomist(HasRole): allowed = ("agronomist", "admin")
class IsAdmin(HasRole):      allowed = ("admin",)
```

In a view: `permission_classes = (IsAgronomist,)`. By default every endpoint requires a signed-in
user (`IsAuthenticated` in the settings), and public views use `AllowAny`.

---

## 11. Middleware

**What it is:** Middleware is a chain of components that every request and response passes
through. Each one adds a cross-cutting behaviour.

**In AgriSense** (`MIDDLEWARE` in the settings):

| Middleware | Role |
| --- | --- |
| `CorsMiddleware` | Allows the Angular frontend (another origin) to call the API |
| `SecurityMiddleware` | HTTPS redirect, HSTS, `nosniff` header |
| `CSPMiddleware` | Content-Security-Policy header |
| `SessionMiddleware`, `AuthenticationMiddleware` | Sessions and users (used by the admin site) |
| `CsrfViewMiddleware` | Protection against CSRF attacks |
| `XFrameOptionsMiddleware` | Prevents the site from being shown in an iframe (clickjacking) |
| `AuditlogMiddleware` | Records who changed what |
| `AxesMiddleware` | Locks an account after 5 failed logins |

---

## 12. The admin site (`django.contrib.admin`)

**What it is:** An administration interface generated automatically from the models, available at
`/admin/`.

**In AgriSense:** every model is registered in `admin.py` with `@admin.register(...)` and
customised with `list_display`, `list_filter`, `search_fields`, `readonly_fields` and
`filter_horizontal`. `CustomUserAdmin` extends `UserAdmin` to show the `role` field. This gives
technical administrators a back office at no extra cost.

---

## 13. Custom management commands

**What it is:** You can add your own commands to `manage.py` by creating a file in
`<app>/management/commands/`.

**In AgriSense:** `python manage.py bootstrap_admin`
(`accounts/management/commands/bootstrap_admin.py`) creates the admin account (and a demo farmer and agronomist)
from environment variables, if they do not already exist. It runs automatically when the server
starts.

---

## 14. Background tasks (Django 6 Tasks framework)

**What it is:** Since version 6, Django includes a framework for running code **in the
background** (`django.tasks`), outside the HTTP request.

**In AgriSense:** running the AI model takes time, so the farmer should not have to wait:

```python
@task
def predict_submission(submission_id, attempt=1):
    ...

# in the view, after saving the photo:
predict_submission.enqueue(submission.pk)
```

- The backend is `django-tasks-db`, which stores the tasks **in the database**. A separate process
  (`python manage.py db_worker`) runs them.
- If the model is unavailable, the task **reschedules itself** later (up to 5 attempts).
- `core/inference.py` loads the PyTorch model from the `apps/ml` folder.

---

## 15. Static files and media files

**What it is:** Django distinguishes **static** files (the application's CSS/JS, such as the
admin site's) from **media** files (files uploaded by users).

**In AgriSense:**
- `MEDIA_ROOT = media/`: photos uploaded through `ImageField` (`upload_to="submissions/%Y/%m/"`
  files them by year and month). **Pillow** is required to handle images.
- `STATIC_ROOT = staticfiles/`: filled by `collectstatic` (the admin site's CSS/JS). In
  production, nginx serves both folders.
- Uploads are capped at 5 MB (`DATA_UPLOAD_MAX_MEMORY_SIZE`).

---

## 16. Third-party packages used

| Package | Purpose |
| --- | --- |
| `djangorestframework` | Building the REST API (views, serializers, permissions, pagination, throttling) |
| `djangorestframework-simplejwt` | JWT authentication |
| `django-filter` | URL filters (`?status=diagnosed&crop=2`) through `core/filters.py` |
| `django-cors-headers` | CORS for the Angular frontend |
| `django-axes` | Protection against brute-force login attempts |
| `django-csp` | Content-Security-Policy header |
| `django-auditlog` | History of changes to submissions, diagnoses and corrections |
| `drf-spectacular` | Automatic OpenAPI documentation (`/api/schema/`) |
| `django-tasks-db` | Database queue for background tasks |
| `python-decouple` | Reading the `.env` file |
| `psycopg2-binary` | PostgreSQL driver |
| `Pillow` | Image handling (`ImageField`) |
| `gunicorn` | Production server (WSGI) |
| `firebase-admin` | Sending push notifications through Firebase Cloud Messaging |
| `google-auth` | Verifying Firebase ID tokens from the mobile app (installed with `firebase-admin`) |

Features DRF provides through the settings: **pagination** (20 per page), **search**
(`?search=`), **ordering** (`?ordering=`), and **throttling** (30 requests/min for anonymous
users, 120 for signed-in users).

---

## 17. Tests

**What it is:** Django provides `TestCase`, which creates a temporary test database for each run.

**In AgriSense:** `accounts/tests.py` (16 tests) and `core/tests.py` (27 tests), run with
`python manage.py test`. They use DRF's `APIClient` to call the API, `force_authenticate` to
simulate a signed-in user, `override_settings` to change a setting, and `mock` to fake the AI
model. Coverage is measured with `coverage`, with a minimum of 80%.

---

## Summary

| Django concept | Used? | Where |
| --- | --- | --- |
| Project / apps | ✅ | `config/`, `accounts/`, `core/` |
| Settings | ✅ | `config/settings.py` + `.env` |
| Models / ORM | ✅ | `models.py` in each app |
| Migrations (schema + data) | ✅ | `migrations/` |
| URLs | ✅ | `config/urls.py`, `accounts/urls.py`, `core/urls.py` |
| Views (class-based, DRF) | ✅ | `views.py` |
| **Templates** | ❌ (admin site only) | Frontend in Angular, JSON API |
| **Forms** | ❌ | Replaced by DRF serializers |
| Serializers | ✅ | `core/serializers.py` |
| Authentication + custom User | ✅ | `accounts/` |
| Permissions | ✅ | `accounts/permissions.py` |
| Middleware | ✅ | `MIDDLEWARE` in settings |
| Admin site | ✅ | `admin.py` |
| Management commands | ✅ | `bootstrap_admin` |
| Background tasks | ✅ | `core/tasks.py` |
| Static / media files | ✅ | `media/`, `staticfiles/` |
| Signals | ❌ | Logic is in the views and models |
| Tests | ✅ | `tests.py` |
