import logging

from django.conf import settings
from django.db import transaction
from django.tasks import task
from django.utils import timezone
from rest_framework import serializers

from .inference import InferenceUnavailable, predict_leaf_image
from .models import Diagnosis, Disease, Submission
from .notifications import DIAGNOSIS_READY, notify_farmer_on_commit
from .serializers import PredictionResultSerializer

logger = logging.getLogger(__name__)


def apply_prediction(submission):
    """Run the model on a submission and store its diagnosis.

    Returns False when another run diagnosed the submission first (the worker and an
    agronomist's re-run can race), True otherwise.
    """
    submission.image.open("rb")
    try:
        prediction = predict_leaf_image(submission.image.read())
    finally:
        submission.image.close()

    result = PredictionResultSerializer(data=prediction)
    result.is_valid(raise_exception=True)
    values = result.validated_data
    disease = Disease.objects.filter(name__iexact=values["predicted_class"]).first()

    with transaction.atomic():
        locked = Submission.objects.select_for_update().get(pk=submission.pk)
        if locked.status != Submission.Status.SUBMITTED:
            return False
        Diagnosis.objects.create(
            submission=locked,
            predicted_class=values["predicted_class"],
            disease=disease,
            confidence=values["confidence"],
            scores=values.get("scores", {}),
            advice=disease.advice if disease else "",
            model_version=values["model_version"],
            inference_ms=values.get("inference_ms"),
        )
        locked.advance_to(Submission.Status.DIAGNOSED)
        locked.prediction_error = ""
        locked.save(update_fields=("status", "prediction_error", "updated_at"))
        notify_farmer_on_commit(locked, DIAGNOSIS_READY)
    return True


def record_prediction_error(submission, error):
    submission.prediction_error = str(error)
    submission.save(update_fields=("prediction_error", "updated_at"))


@task
def predict_submission(submission_id, attempt=1):
    """Diagnose a new submission in the background, retrying while the model is unavailable."""
    submission = Submission.objects.filter(
        pk=submission_id, status=Submission.Status.SUBMITTED
    ).first()
    if submission is None:
        return

    try:
        apply_prediction(submission)
    except InferenceUnavailable as error:
        record_prediction_error(submission, error)
        backend = predict_submission.get_backend()
        if attempt < settings.PREDICTION_MAX_ATTEMPTS and backend.supports_defer:
            run_after = timezone.now() + settings.PREDICTION_RETRY_DELAY * attempt
            predict_submission.using(run_after=run_after).enqueue(submission_id, attempt + 1)
            logger.warning(
                "Submission %s: model unavailable (attempt %s), retrying at %s: %s",
                submission_id,
                attempt,
                run_after.isoformat(),
                error,
            )
        else:
            logger.warning("Submission %s is queued without a diagnosis: %s", submission_id, error)
    except serializers.ValidationError:
        logger.exception("Submission %s: the model returned an invalid result.", submission_id)
        record_prediction_error(submission, "The model returned an invalid result.")
