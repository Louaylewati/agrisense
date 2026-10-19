import csv
import logging
from datetime import timedelta

from auditlog.models import LogEntry
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.db.models import Avg, Count, F
from django.db.models.functions import Coalesce, TruncDate
from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import generics, serializers, status
from rest_framework.exceptions import APIException
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsAdmin, IsAgronomist

from .filters import SubmissionFilter
from .inference import InferenceUnavailable, predict_leaf_image
from .models import Correction, Crop, Diagnosis, Disease, Region, Submission
from .serializers import (
    CropSerializer,
    DiseaseSerializer,
    PredictionResultSerializer,
    RegionSerializer,
    ReviewSerializer,
    SubmissionSerializer,
)

logger = logging.getLogger(__name__)

TREND_DAYS = 30


class ModelUnavailableResponse(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_code = "model_unavailable"


def advance(submission, new_status):
    try:
        submission.advance_to(new_status)
    except DjangoValidationError as error:
        raise serializers.ValidationError({"detail": error.messages[0]}) from error


def visible_submissions(user):
    """Business rule 1: farmers only ever see their own submissions."""
    submissions = Submission.objects.select_related(
        "farmer",
        "crop",
        "region",
        "diagnosis__correction__corrected_class",
        "diagnosis__correction__agronomist",
    )
    if user.role == "farmer":
        return submissions.filter(farmer=user)
    return submissions


def apply_prediction(submission):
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
        Diagnosis.objects.create(
            submission=submission,
            predicted_class=values["predicted_class"],
            disease=disease,
            confidence=values["confidence"],
            scores=values.get("scores", {}),
            advice=disease.advice if disease else "",
            model_version=values["model_version"],
            inference_ms=values.get("inference_ms"),
        )
        advance(submission, Submission.Status.DIAGNOSED)
        submission.prediction_error = ""
        submission.save(update_fields=("status", "prediction_error", "updated_at"))


def record_prediction_error(submission, error):
    submission.prediction_error = str(error)
    submission.save(update_fields=("prediction_error", "updated_at"))


class ReferenceListView(generics.ListCreateAPIView):
    """Reference data everyone signed in can read; only admins can add to it."""

    pagination_class = None
    filter_backends = ()

    def get_permissions(self):
        if self.request.method == "POST":
            return (IsAdmin(),)
        return (IsAuthenticated(),)


class CropListView(ReferenceListView):
    queryset = Crop.objects.all()
    serializer_class = CropSerializer


class RegionListView(ReferenceListView):
    queryset = Region.objects.all()
    serializer_class = RegionSerializer


class DiseaseListView(ReferenceListView):
    queryset = Disease.objects.prefetch_related("crops")
    serializer_class = DiseaseSerializer


class SubmissionListCreateView(generics.ListCreateAPIView):
    serializer_class = SubmissionSerializer
    filterset_class = SubmissionFilter
    search_fields = ("description", "crop__name", "farmer__username", "farmer__first_name")
    ordering_fields = ("submitted_at", "updated_at", "diagnosis__confidence", "status")

    def get_queryset(self):
        return visible_submissions(self.request.user)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        submission = serializer.save(farmer=request.user)
        try:
            apply_prediction(submission)
        except InferenceUnavailable as error:
            record_prediction_error(submission, error)
            logger.warning("Submission %s is queued without a diagnosis: %s", submission.pk, error)

        submission = visible_submissions(request.user).get(pk=submission.pk)
        return Response(self.get_serializer(submission).data, status=status.HTTP_201_CREATED)


class SubmissionDetailView(generics.RetrieveAPIView):
    serializer_class = SubmissionSerializer

    def get_queryset(self):
        return visible_submissions(self.request.user)


class SubmissionPredictionView(APIView):
    permission_classes = (IsAgronomist,)

    def post(self, request, pk):
        submission = get_object_or_404(Submission, pk=pk)
        if submission.status != Submission.Status.SUBMITTED:
            raise serializers.ValidationError(
                {"detail": "Only submissions still waiting for a diagnosis can be re-run."}
            )

        try:
            apply_prediction(submission)
        except InferenceUnavailable as error:
            record_prediction_error(submission, error)
            raise ModelUnavailableResponse(str(error)) from error

        submission = visible_submissions(request.user).get(pk=pk)
        return Response(SubmissionSerializer(submission, context={"request": request}).data)


class SubmissionReviewView(APIView):
    """Business rule 2: only agronomists and admins confirm or correct a diagnosis."""

    permission_classes = (IsAgronomist,)

    def post(self, request, pk):
        review = ReviewSerializer(data=request.data)
        review.is_valid(raise_exception=True)

        with transaction.atomic():
            submission = get_object_or_404(Submission.objects.select_for_update(), pk=pk)
            diagnosis = Diagnosis.objects.filter(submission=submission).first()
            # Business rule 3: a diagnosis has at most one correction.
            if diagnosis is None or Correction.objects.filter(diagnosis=diagnosis).exists():
                raise serializers.ValidationError(
                    {"detail": "Only diagnosed submissions that are not yet reviewed can be reviewed."}
                )
            advance(submission, Submission.Status.REVIEWED)
            Correction.objects.create(
                diagnosis=diagnosis,
                agronomist=request.user,
                corrected_class=review.validated_data["corrected_class"],
                notes=review.validated_data["notes"].strip(),
            )
            submission.save(update_fields=("status", "updated_at"))

        submission = visible_submissions(request.user).get(pk=pk)
        return Response(SubmissionSerializer(submission, context={"request": request}).data)


class SubmissionCloseView(APIView):
    permission_classes = (IsAgronomist,)

    def post(self, request, pk):
        with transaction.atomic():
            submission = get_object_or_404(Submission.objects.select_for_update(), pk=pk)
            advance(submission, Submission.Status.CLOSED)
            submission.closed_at = timezone.now()
            submission.save(update_fields=("status", "closed_at", "updated_at"))

        submission = visible_submissions(request.user).get(pk=pk)
        return Response(SubmissionSerializer(submission, context={"request": request}).data)


class StatsView(APIView):
    """Counts and trends for the dashboard, honouring the same filters as the submission list."""

    permission_classes = (IsAgronomist,)

    def get(self, request):
        filterset = SubmissionFilter(request.query_params, queryset=Submission.objects.all())
        if not filterset.is_valid():
            raise serializers.ValidationError(filterset.errors)
        submissions = filterset.qs

        by_status = dict(
            submissions.order_by().values_list("status").annotate(count=Count("id"))
        )
        by_crop = list(
            submissions.order_by()
            .values(name=F("crop__name"))
            .annotate(count=Count("id"))
            .order_by("-count", "name")
        )
        by_label = list(
            submissions.filter(diagnosis__isnull=False)
            .order_by()
            .values(
                label=Coalesce(
                    "diagnosis__correction__corrected_class__name",
                    "diagnosis__predicted_class",
                )
            )
            .annotate(count=Count("id"))
            .order_by("-count", "label")
        )

        today = timezone.localdate()
        trend_end = filterset.form.cleaned_data.get("submitted_before") or today
        trend_start = filterset.form.cleaned_data.get("submitted_after") or (
            trend_end - timedelta(days=TREND_DAYS - 1)
        )
        daily_counts = dict(
            submissions.filter(
                submitted_at__date__gte=trend_start,
                submitted_at__date__lte=trend_end,
            )
            .order_by()
            .annotate(day=TruncDate("submitted_at"))
            .values_list("day")
            .annotate(count=Count("id"))
        )
        trend = []
        day = trend_start
        while day <= trend_end and len(trend) < 366:
            trend.append({"date": day.isoformat(), "count": daily_counts.get(day, 0)})
            day += timedelta(days=1)

        reviewed = submissions.filter(diagnosis__correction__isnull=False)
        reviewed_count = reviewed.count()
        confirmed_count = reviewed.filter(
            diagnosis__correction__corrected_class__name__iexact=F("diagnosis__predicted_class")
        ).count()

        return Response(
            {
                "total": sum(by_status.values()),
                "by_status": {
                    choice: by_status.get(choice, 0) for choice in Submission.Status.values
                },
                "by_crop": by_crop,
                "by_label": by_label,
                "trend": trend,
                "reviewed": reviewed_count,
                "model_agreement": (
                    round(confirmed_count / reviewed_count, 4) if reviewed_count else None
                ),
                "average_confidence": submissions.aggregate(
                    value=Avg("diagnosis__confidence")
                )["value"],
            }
        )


class TrainingSetExportView(APIView):
    """CSV of closed cases with their verified labels, for the ML retraining set."""

    permission_classes = (IsAgronomist,)

    def get(self, request):
        response = HttpResponse(content_type="text/csv")
        response["Content-Disposition"] = 'attachment; filename="agrisense-training-set.csv"'
        writer = csv.writer(response)
        writer.writerow(
            (
                "submission_id",
                "image_url",
                "crop",
                "verified_label",
                "predicted_class",
                "confidence",
                "model_version",
                "closed_at",
            )
        )
        closed = (
            Submission.objects.filter(status=Submission.Status.CLOSED)
            .select_related("crop", "diagnosis__correction__corrected_class")
            .order_by("closed_at")
        )
        for submission in closed:
            diagnosis = submission.diagnosis
            writer.writerow(
                (
                    submission.pk,
                    request.build_absolute_uri(submission.image.url),
                    submission.crop.name,
                    diagnosis.correction.corrected_class.name,
                    diagnosis.predicted_class,
                    diagnosis.confidence,
                    diagnosis.model_version,
                    submission.closed_at.isoformat(),
                )
            )
        return response


class AuditLogSerializer(serializers.ModelSerializer):
    actor = serializers.SerializerMethodField()
    action = serializers.CharField(source="get_action_display")
    model = serializers.CharField(source="content_type.model")
    changes = serializers.SerializerMethodField()

    class Meta:
        model = LogEntry
        fields = (
            "id",
            "timestamp",
            "actor",
            "action",
            "model",
            "object_pk",
            "object_repr",
            "changes",
            "remote_addr",
        )

    def get_actor(self, entry):
        return entry.actor.username if entry.actor else None

    def get_changes(self, entry):
        return entry.changes_dict


class AuditLogView(generics.ListAPIView):
    permission_classes = (IsAdmin,)
    serializer_class = AuditLogSerializer
    filterset_fields = ("action", "content_type__model", "actor")
    search_fields = ("object_repr", "actor__username")
    ordering_fields = ("timestamp",)

    def get_queryset(self):
        return LogEntry.objects.select_related("actor", "content_type").order_by("-timestamp")
