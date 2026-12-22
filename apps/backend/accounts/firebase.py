"""Firebase Admin: verifies the mobile app's sign-ins and sends push notifications.

Configuration (environment variables, see BACKEND.md):

- ``FIREBASE_PROJECT_ID`` is enough to verify ID tokens: the signing keys are public,
  so sign-in verification uses google-auth directly and needs no credentials.
- ``FIREBASE_CREDENTIALS`` is the path of a service-account JSON file. Sending push
  notifications needs it; without it, notifications are skipped and everything else works.
"""

import json
import logging
import threading

from django.conf import settings

logger = logging.getLogger(__name__)

_lock = threading.Lock()
_app = None
_request = None


class FirebaseNotConfigured(Exception):
    pass


class InvalidFirebaseToken(Exception):
    pass


def sign_in_enabled():
    return bool(project_id())


def push_enabled():
    return bool(settings.FIREBASE_CREDENTIALS)


def project_id():
    """The Firebase project: FIREBASE_PROJECT_ID, else the one in the service-account file."""
    if settings.FIREBASE_PROJECT_ID:
        return settings.FIREBASE_PROJECT_ID
    if settings.FIREBASE_CREDENTIALS:
        try:
            with open(settings.FIREBASE_CREDENTIALS, encoding="utf-8") as handle:
                return json.load(handle).get("project_id", "")
        except (OSError, ValueError):
            logger.exception("Cannot read FIREBASE_CREDENTIALS")
    return ""


def _firebase_app():
    """The Firebase Admin app, used to send push notifications (needs the credentials)."""
    global _app
    if not push_enabled():
        raise FirebaseNotConfigured("Firebase push notifications are not configured.")
    with _lock:
        if _app is None:
            import firebase_admin
            from firebase_admin import credentials

            _app = firebase_admin.initialize_app(
                credentials.Certificate(settings.FIREBASE_CREDENTIALS),
                {"projectId": project_id()},
                name="agrisense",
            )
    return _app


def _key_request():
    """An HTTP transport that caches Google's public signing keys as their headers allow."""
    global _request
    with _lock:
        if _request is None:
            import cachecontrol
            import requests
            from google.auth.transport.requests import Request

            _request = Request(cachecontrol.CacheControl(requests.Session()))
    return _request


def verify_id_token(id_token):
    """Returns the token's claims (uid, email, email_verified, name, ...) or raises.

    Checks what Firebase Admin's verify_id_token checks: Google's signature, expiry and
    issue time, audience and issuer (this project), and a non-empty subject (the UID).
    Only public keys are involved, so no service-account credentials are needed.
    """
    from google.auth import exceptions
    from google.oauth2 import id_token as google_id_token

    project = project_id()
    if not project:
        raise FirebaseNotConfigured("Firebase is not configured on this server.")
    try:
        claims = google_id_token.verify_firebase_token(
            id_token, _key_request(), audience=project, clock_skew_in_seconds=10
        )
    except exceptions.TransportError as error:
        # Google's public keys could not be downloaded: a server-side problem, not the user's.
        raise FirebaseNotConfigured(f"Cannot reach Firebase: {error}") from error
    except (ValueError, exceptions.GoogleAuthError) as error:
        raise InvalidFirebaseToken(str(error)) from error

    if claims.get("iss") != f"https://securetoken.google.com/{project}":
        raise InvalidFirebaseToken("The token was not issued for this Firebase project.")
    uid = claims.get("sub")
    if not isinstance(uid, str) or not uid or len(uid) > 128:
        raise InvalidFirebaseToken("The token has no valid user ID.")
    claims["uid"] = uid
    return claims


def send_to_tokens(messages_by_token):
    """Sends one notification per device.

    ``messages_by_token`` maps a device's FCM target (its Firebase Installation ID) to
    ``(title, body, data)``. Returns the tokens
    Firebase reported as no longer valid (app uninstalled, token rotated), so the caller
    can forget them.
    """
    if not push_enabled() or not messages_by_token:
        return []
    from firebase_admin import messaging

    app = _firebase_app()
    tokens = list(messages_by_token)
    messages = []
    for token in tokens:
        title, body, data = messages_by_token[token]
        messages.append(
            messaging.Message(
                # The app registers with FCM and sends its Firebase Installation ID (FID).
                fid=token,
                notification=messaging.Notification(title=title, body=body),
                data={key: str(value) for key, value in data.items()},
                android=messaging.AndroidConfig(
                    priority="high",
                    notification=messaging.AndroidNotification(
                        channel_id="agrisense_updates",
                        click_action="FLUTTER_NOTIFICATION_CLICK",
                    ),
                ),
            )
        )

    response = messaging.send_each(messages, app=app)
    stale = []
    for token, result in zip(tokens, response.responses, strict=True):
        if result.success:
            continue
        if isinstance(
            result.exception, (messaging.UnregisteredError, messaging.SenderIdMismatchError)
        ):
            stale.append(token)
        else:
            logger.warning("Push to a device failed: %s", result.exception)
    return stale
