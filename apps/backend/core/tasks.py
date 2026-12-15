import logging
import time

from django.conf import settings
from prometheus_client import Counter, Histogram, Gauge
from django.db import transaction
from django.tasks import task
from django.utils import timezone
from rest_framework import serializers

from .inference import InferenceUnavailable, predict_leaf_image
from .models import Diagnosis, Disease, Submission
from .serializers import PredictionResultSerializer

logger = logging.getLogger(__name__)

PREDICTIONS_TOTAL = Counter(
    "agrisense_predictions_total",
    "Total leaf disease predictions processed",
    ["status"],
)
PREDICTION_DURATION_SECONDS = Histogram(
    "agrisense_prediction_duration_seconds",
    "Time spent running ML prediction and storing diagnosis",
    buckets=(0.05, 0.1, 0.25, 0.5, 1, 2, 5, 10, 30, 60, 120),
)
PREDICTION_ATTEMPTS_TOTAL = Counter(
    "agrisense_prediction_attempts_total",
    "Prediction task attempts by outcome",
    ["outcome"],
)
PENDING_SUBMISSIONS = Gauge(
    "agrisense_pending_submissions",
    "Current number of submissions waiting for diagnosis",
)
PREDICTION_QUEUE_DEPTH = Gauge(
    "agrisense_prediction_queue_depth",
    "Current number of queued/running DB tasks for prediction",
)



def apply_prediction(submission):
    """Run the model on a submission and store its diagnosis.

    Returns False when another run diagnosed the submission first (the worker and an
    agronomist's re-run can race), True otherwise.
    """
    started = time.perf_counter()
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
    PREDICTION_DURATION_SECONDS.observe(time.perf_counter() - started)
    PREDICTIONS_TOTAL.labels(status="success").inc()
    PENDING_SUBMISSIONS.set(Submission.objects.filter(status=Submission.Status.SUBMITTED).count())
    return True


def record_prediction_error(submission, error):
    submission.prediction_error = str(error)
    submission.save(update_fields=("prediction_error", "updated_at"))
    PREDICTIONS_TOTAL.labels(status="error").inc()


@task
def predict_submission(submission_id, attempt=1):
    """Diagnose a new submission in the background, retrying while the model is unavailable."""
    submission = Submission.objects.filter(
        pk=submission_id, status=Submission.Status.SUBMITTED
    ).first()
    if submission is None:
        return
    PENDING_SUBMISSIONS.set(Submission.objects.filter(status=Submission.Status.SUBMITTED).count())
    try:
        from django_tasks_db.models import DBTaskResult
        PREDICTION_QUEUE_DEPTH.set(DBTaskResult.objects.filter(status__in=["READY","RUNNING"], task_path__endswith="predict_submission").count())
    except Exception:
        pass

    try:
        apply_prediction(submission)
    except InferenceUnavailable as error:
        record_prediction_error(submission, error)
        backend = predict_submission.get_backend()
        if attempt < settings.PREDICTION_MAX_ATTEMPTS and backend.supports_defer:
            run_after = timezone.now() + settings.PREDICTION_RETRY_DELAY * attempt
            predict_submission.using(run_after=run_after).enqueue(submission_id, attempt + 1)
            PREDICTION_ATTEMPTS_TOTAL.labels(outcome="retry_scheduled").inc()
            logger.warning(
                "Submission %s: model unavailable (attempt %s), retrying at %s: %s",
                submission_id,
                attempt,
                run_after.isoformat(),
                error,
            )
        else:
            PREDICTION_ATTEMPTS_TOTAL.labels(outcome="exhausted").inc()
            logger.warning("Submission %s is queued without a diagnosis: %s", submission_id, error)
    except serializers.ValidationError:
        logger.exception("Submission %s: the model returned an invalid result.", submission_id)
        PREDICTION_ATTEMPTS_TOTAL.labels(outcome="invalid_result").inc()
        record_prediction_error(submission, "The model returned an invalid result.")
