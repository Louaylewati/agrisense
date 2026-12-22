"""Push notifications to the farmer's phones about their cases.

Sent from the worker (`manage.py db_worker`) so a slow or unreachable Firebase never delays an
API request. Each device gets the text in the language its app is set to.
"""

import logging

from django.db.transaction import on_commit
from django.tasks import task

from accounts.firebase import push_enabled, send_to_tokens
from accounts.models import DeviceToken

from .models import Message, Submission

logger = logging.getLogger(__name__)

SUBMISSION_RECEIVED = "submission_received"
DIAGNOSIS_READY = "diagnosis_ready"
REVIEW_DONE = "review_done"
NEW_MESSAGE = "new_message"

# (title, body) per event and language. Placeholders: crop, label, sender, body.
TEXTS = {
    SUBMISSION_RECEIVED: {
        "en": ("Request received", "We received your {crop} photo. The diagnosis is on its way."),
        "fr": ("Demande reçue", "Nous avons reçu votre photo de {crop}. Le diagnostic arrive."),
        "ar": ("تم استلام الطلب", "استلمنا صورة {crop}. التشخيص في الطريق."),
    },
    DIAGNOSIS_READY: {
        "en": ("Diagnosis ready", "Your {crop} photo was analysed: {label}."),
        "fr": ("Diagnostic prêt", "Votre photo de {crop} a été analysée : {label}."),
        "ar": ("التشخيص جاهز", "تم تحليل صورة {crop}: {label}."),
    },
    REVIEW_DONE: {
        "en": ("Agronomist review", "An agronomist reviewed your {crop} case: {label}."),
        "fr": ("Avis de l'agronome", "Un agronome a examiné votre cas {crop} : {label}."),
        "ar": ("مراجعة المهندس الزراعي", "راجع مهندس زراعي حالة {crop}: {label}."),
    },
    NEW_MESSAGE: {
        "en": ("New message from {sender}", "{body}"),
        "fr": ("Nouveau message de {sender}", "{body}"),
        "ar": ("رسالة جديدة من {sender}", "{body}"),
    },
}

BODY_PREVIEW_LENGTH = 140


def notify_farmer_on_commit(submission, event, message_id=None):
    """Queues a notification for the submission's farmer once the current transaction commits.

    Nothing is queued when push is not configured or the farmer has no registered phone.
    """
    if not push_enabled():
        return
    if not DeviceToken.objects.filter(user_id=submission.farmer_id).exists():
        return
    submission_id = submission.pk
    on_commit(
        lambda: notify_farmer.enqueue(submission_id, event, message_id),
        robust=True,
    )


def _label(submission):
    diagnosis = getattr(submission, "diagnosis", None)
    correction = getattr(diagnosis, "correction", None) if diagnosis else None
    if correction is not None:
        return correction.corrected_class.name
    return diagnosis.predicted_class if diagnosis else ""


@task
def notify_farmer(submission_id, event, message_id=None):
    submission = (
        Submission.objects.select_related("crop", "diagnosis__correction__corrected_class")
        .filter(pk=submission_id)
        .first()
    )
    if submission is None or event not in TEXTS:
        return

    values = {"crop": submission.crop.name, "label": _label(submission), "sender": "", "body": ""}
    if message_id is not None:
        message = Message.objects.select_related("sender").filter(pk=message_id).first()
        if message is None:
            return
        body = message.body
        if len(body) > BODY_PREVIEW_LENGTH:
            body = body[: BODY_PREVIEW_LENGTH - 1].rstrip() + "…"
        values["sender"] = message.sender.get_full_name() or message.sender.username
        values["body"] = body

    data = {"type": event, "submission_id": submission.pk}
    if message_id is not None:
        data["message_id"] = message_id

    outgoing = {}
    for device in DeviceToken.objects.filter(user_id=submission.farmer_id):
        texts = TEXTS[event].get(device.language) or TEXTS[event]["en"]
        title, body = (text.format(**values) for text in texts)
        outgoing[device.token] = (title, body, data)

    try:
        stale = send_to_tokens(outgoing)
    except Exception:
        # A push is a courtesy: the farmer sees the same update in the app.
        logger.exception("Push notification %s for submission %s failed.", event, submission_id)
        return
    if stale:
        DeviceToken.objects.filter(token__in=stale).delete()
