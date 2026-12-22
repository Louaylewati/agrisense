# AgriSense API contract

Base URL in development: `http://localhost:8000/api` (the Angular dev server proxies `/api` and
`/media` on port 4200 to the same place). The machine-readable OpenAPI schema is at
`GET /api/schema/`.

All bodies are JSON unless noted. Lists are paginated 20 per page as
`{count, next, previous, results}` and accept `?page=N`. Errors come back as
`{"detail": "..."}` or `{"<field>": ["..."]}`.

## Authentication

The web dashboard and the mobile app sign in differently; both get the same 10-minute access
token and 1-day rotating refresh token, and every other endpoint accepts either.

### Web dashboard: httpOnly cookies

1. `GET /auth/csrf/` sets the `csrftoken` cookie.
2. `POST /auth/login/` with `{identifier, password}` (`identifier` is username or email) sets the
   `access` and `refresh` cookies and returns the user.
3. On every `POST`/`PATCH`, send header `X-CSRFToken: <value of the csrftoken cookie>`.
4. When a call returns `401`, `POST /auth/refresh/` once and replay the call. If refresh also
   returns `401`, send the user to sign in. Refresh tokens are single use, so don't run two
   refreshes in parallel.

| Method | Path | Body | Notes |
| --- | --- | --- | --- |
| GET | `/auth/csrf/` | | Sets `csrftoken` |
| POST | `/auth/register/` | `{username, email, first_name, password}` | Creates a farmer (admins promote agronomists); password at least 12 characters; signs the user in |
| POST | `/auth/login/` | `{identifier, password}` | `401` bad credentials, `429` after 5 failures (1 hour lock) |
| GET | `/auth/me/` | | Current user |
| POST | `/auth/refresh/` | `{}` | Rotates cookies, returns user |
| POST | `/auth/logout/` | `{}` | `204`, clears cookies |

### Mobile app: Bearer tokens

The tokens come back in the JSON body; the app keeps them in the platform's secure storage and
sends `Authorization: Bearer <access>`. No cookies and no CSRF token are involved: a browser never
attaches the header on its own, so cross-site requests cannot carry it.

| Method | Path | Body | Returns |
| --- | --- | --- | --- |
| POST | `/auth/token/` | `{identifier, password}` | `{access, refresh, user}`; same `401`/`429` rules as `/auth/login/` |
| POST | `/auth/token/register/` | `{username, email, first_name, password}` | `201` `{access, refresh, user}`; creates a farmer |
| POST | `/auth/token/refresh/` | `{refresh}` | `{access, refresh, user}`; the old refresh token stops working |
| POST | `/auth/token/logout/` | `{refresh}` | `204`; revokes the refresh token |

On a `401`, call `/auth/token/refresh/` once (one refresh at a time) and replay the request; if
the refresh is rejected, sign the user out. `/auth/me/` works with the Bearer header too.

User object: `{id, username, email, first_name, role: "farmer"|"agronomist"|"admin"}`.

### Mobile app: Firebase sign-in and devices

The Flutter app signs farmers in with Firebase Authentication (email/password or Google), then
trades the Firebase ID token for the AgriSense tokens above. The server checks the token's
signature, audience (`FIREBASE_PROJECT_ID`) and expiry with the Firebase Admin SDK; it never
reads Firestore.

| Method | Path | Body | Returns |
| --- | --- | --- | --- |
| POST | `/auth/token/firebase/` | `{id_token, full_name?}` | `200` `{access, refresh, user, created: false}`, or `201` with `created: true` for a new farmer |
| POST | `/auth/devices/` | `{token, language: "en"\|"fr"\|"ar"}` | `204`; registers this phone for push notifications (Bearer auth); a token already registered moves to the caller |
| POST | `/auth/devices/unregister/` | `{token}` | `204`; only removes the caller's own device |

`/auth/token/firebase/` links the Firebase account to an AgriSense user: first by Firebase UID,
then by email if Firebase has verified it and that user is not linked to another Firebase
account. Otherwise it creates a farmer (username from the email, no usable password).
Errors: `401` invalid or expired ID token, `403` inactive account, `409` the email belongs to an
account already linked to another Firebase user (or not verified), `503` Firebase is not set up
on the server (`FIREBASE_PROJECT_ID` empty). Throttled like `/auth/token/`.

Push notifications (Firebase Cloud Messaging) need `FIREBASE_CREDENTIALS` too (a
service-account key file). Each one carries `data: {type, submission_id, message_id?}`, with
`type` one of `submission_received`, `diagnosis_ready`, `review_done`, `new_message`, and its
text in the device's `language`. They are sent after the database commit by the background
worker; devices Firebase reports as gone are deleted.

## Reference data (any signed-in user; admins can POST)

Unpaginated arrays.

| Path | Item |
| --- | --- |
| `GET /crops/` | `{id, name, category}` |
| `GET /regions/` | `{id, name, country}` |
| `GET /diseases/` | `{id, name, advice, crops: [crop ids]}`. The names match the model's classes: `Healthy`, `Powdery`, `Rust` |

## Submissions

Status only moves forward, one step at a time:
`submitted → diagnosed → reviewed → closed`.

### Farmer: submit a photo

`POST /submissions/` as **multipart/form-data**:

| Field | Required | Notes |
| --- | --- | --- |
| `image` | yes | JPEG, PNG or WebP, at most 5 MB |
| `crop` | yes | Crop id |
| `region` | no | Region id |
| `latitude`, `longitude` | no | Send both or neither; up to 6 decimal places |
| `description` | no | At most 5000 characters |

The response is `201` as soon as the photo is saved, with status `submitted` and no
`diagnosis`: the model runs in a background worker. Poll `GET /submissions/{id}/` (every 2 s
works well) until one of these happens:

- status `diagnosed` with a `diagnosis` object: the model ran.
- status still `submitted` but `prediction_error` set: the model was unavailable. The worker
  retries on its own (5 attempts, backing off from 2 to 8 minutes) and clears the error when it
  succeeds; an agronomist can also re-run it from the dashboard.

### Reading submissions

- `GET /submissions/` lists them. Farmers only ever see their own.
- `GET /submissions/{id}/` returns one. A farmer gets `404` for anyone else's.
- Filters: `status`, `crop`, `region`, `farmer`, `predicted_class`,
  `submitted_after=YYYY-MM-DD`, `submitted_before=YYYY-MM-DD`, `min_confidence`,
  `max_confidence`, `search`, `ordering` (`submitted_at`, `-submitted_at`,
  `diagnosis__confidence`, …).

Submission object:

```json
{
  "id": 1, "farmer": 4, "farmer_name": "Amina", "crop": 1, "crop_name": "Bean",
  "region": 1, "region_name": "Nabeul, Tunisia",
  "image": "http://localhost:8000/media/submissions/2026/10/leaf.png",
  "description": "brown spots", "latitude": "36.456100", "longitude": "10.737600",
  "status": "reviewed", "prediction_error": "",
  "diagnosis": {
    "id": 1, "predicted_class": "Rust", "disease": 3, "confidence": 0.91,
    "scores": {"Healthy": 0.03, "Powdery": 0.06, "Rust": 0.91},
    "advice": "Rust: remove and destroy infected leaves…",
    "model_version": "best_model-20261011-7b3b5f9e", "inference_ms": 74.3,
    "created_at": "…",
    "correction": {
      "id": 1, "corrected_class": 2, "corrected_class_name": "Powdery",
      "confirms_prediction": false, "notes": "White coating, not rust.",
      "agronomist": 2, "agronomist_name": "Dr Ben Ali", "created_at": "…"
    }
  },
  "verified_label": "Powdery",
  "message_count": 2,
  "last_message": {
    "id": 9, "sender": 3, "sender_name": "Dr Ben Ali", "sender_role": "agronomist",
    "body": "Wait until the leaves are dry.", "created_at": "…"
  },
  "submitted_at": "…", "updated_at": "…", "closed_at": null
}
```

`message_count` and `last_message` (`null` when the thread is empty) summarise the case's chat,
so an inbox can be drawn from the list without one request per case.

`diagnosis` is `null` until the model has run. `correction` and `verified_label` are `null`
until an agronomist has reviewed it. Show the farmer `verified_label` when it is present, and
otherwise `diagnosis.predicted_class`.

### Chat about a submission

The farmer who sent a submission, agronomists and admins can read and post in its thread. Other
farmers get `404`, as for the submission itself.

| Method | Path | Body | Notes |
| --- | --- | --- | --- |
| GET | `/submissions/{id}/messages/` | | Oldest first, at most the 500 most recent. `?after={message id}` returns only newer ones; poll with the last id you have |
| POST | `/submissions/{id}/messages/` | `{body}` | 1–2000 characters after trimming; `400` once the case is `closed` (the thread becomes read-only) |

```json
{
  "id": 7, "submission": 42, "sender": 3, "sender_name": "Dr Ben Ali",
  "sender_role": "agronomist", "body": "Wait until the leaves are dry.", "created_at": "…"
}
```

### Agronomist and admin actions

| Method | Path | Body | Allowed when |
| --- | --- | --- | --- |
| POST | `/submissions/{id}/prediction/` | `{}` | status `submitted`; `503` if the model is still down |
| POST | `/submissions/{id}/review/` | `{corrected_class: disease id, notes?}` | status `diagnosed`; send the predicted disease's id to confirm |
| POST | `/submissions/{id}/close/` | `{}` | status `reviewed` |
| GET | `/stats/` | | Same filters as the list; counts, 30-day trend, model agreement |
| GET | `/map/` | | Same filters as the list; located submissions as `{points, total, truncated}` (2000 most recent). Each point: `id, latitude, longitude, status, label` (verified label, else prediction, else `null`), `verified, confidence, crop_name, region_name, submitted_at` |
| GET | `/model-performance/` | | Same filters; over reviewed cases: `accuracy, macro_f1, classes, matrix` (rows verified, columns predicted), `per_class` precision/recall/F1, agreement `by_model_version`, `by_confidence` band and `weekly` |
| GET | `/training-set/` | | CSV of closed cases with verified labels, for retraining |

## Admin only

| Method | Path | Notes |
| --- | --- | --- |
| GET | `/users/` | Filters `role`, `is_active`, `search` |
| PATCH | `/users/{id}/` | `{role?, is_active?}`; admins cannot demote or deactivate themselves |
| GET | `/audit-log/` | Changes to submissions, diagnoses and corrections; filter `content_type__model`, `search` |

## Inference contract (ML side)

The backend calls `predict(image_bytes)` from `apps/ml/predict_api.py` and expects at least
`{predicted_class, confidence, model_version}`, plus optionally `scores` and `inference_ms`.
`predicted_class` should match a `Disease.name`, so that advice text and corrections line up.
The trained checkpoint must be at `apps/ml/artifacts/best_model.pt`.
