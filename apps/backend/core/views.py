import csv
from datetime import timedelta

from auditlog.models import LogEntry
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import transaction
from django.db.models import Avg, Count, F, OuterRef, ProtectedError, Subquery
from django.db.models.functions import Coalesce, TruncDate
from django.http import FileResponse, Http404, HttpResponse
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import generics, serializers, status
from rest_framework.exceptions import APIException
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsAdmin, IsAgronomist, IsFarmer

from .filters import SubmissionFilter
from .inference import InferenceUnavailable
from .models import Correction, Crop, Diagnosis, Disease, Message, Region, Submission
from .notifications import NEW_MESSAGE, REVIEW_DONE, SUBMISSION_RECEIVED, notify_farmer_on_commit
from .serializers import (
    CropSerializer,
    DiseaseSerializer,
    MessageSerializer,
    RegionSerializer,
    ReviewSerializer,
    SubmissionSerializer,
    SubmissionUpdateSerializer,
    submission_image_url,
)
from .tasks import apply_prediction, predict_submission, record_prediction_error

TREND_DAYS = 30
MAP_POINT_LIMIT = 2000
MESSAGE_LIMIT = 500
# Agreement per confidence band shows whether low-confidence predictions are wrong more often.
CONFIDENCE_BANDS = ((0.0, 0.6, "Below 60%"), (0.6, 0.8, "60–80%"), (0.8, 1.01, "80% and above"))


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


def with_chat_summary(submissions):
    """Adds each case's message count and latest message id (the conversation list needs them).

    Kept apart from visible_submissions so row-locking queries stay free of subqueries.
    """
    thread = Message.objects.filter(submission=OuterRef("pk"))
    return submissions.annotate(
        message_count=Coalesce(
            Subquery(
                thread.order_by().values("submission").annotate(total=Count("id")).values("total")[:1]
            ),
            0,
        ),
        last_message_id=Subquery(thread.order_by("-created_at", "-id").values("id")[:1]),
    )


class ReferenceListView(generics.ListCreateAPIView):
    """Reference data everyone signed in can read; only admins can add to it."""

    pagination_class = None
    filter_backends = ()

    def get_permissions(self):
        if self.request.method == "POST":
            return (IsAdmin(),)
        return (IsAuthenticated(),)


class ReferenceDetailView(generics.RetrieveUpdateDestroyAPIView):
    """One reference item: everyone signed in reads it, only admins change or delete it.

    Business rule 7: an item still used by a submission, diagnosis or correction cannot be
    deleted (the database protects it); the API answers 409 instead of failing.
    """

    def get_permissions(self):
        if self.request.method in ("GET", "HEAD", "OPTIONS"):
            return (IsAuthenticated(),)
        return (IsAdmin(),)

    def perform_destroy(self, instance):
        try:
            instance.delete()
        except ProtectedError as error:
            raise ReferenceInUse() from error


class ReferenceInUse(APIException):
    status_code = status.HTTP_409_CONFLICT
    default_detail = "This item is still used by submissions and cannot be deleted."
    default_code = "in_use"


class CropListView(ReferenceListView):
    queryset = Crop.objects.all()
    serializer_class = CropSerializer


class CropDetailView(ReferenceDetailView):
    queryset = Crop.objects.all()
    serializer_class = CropSerializer


class RegionListView(ReferenceListView):
    queryset = Region.objects.all()
    serializer_class = RegionSerializer


class RegionDetailView(ReferenceDetailView):
    queryset = Region.objects.all()
    serializer_class = RegionSerializer


class DiseaseListView(ReferenceListView):
    queryset = Disease.objects.prefetch_related("crops")
    serializer_class = DiseaseSerializer


class DiseaseDetailView(ReferenceDetailView):
    queryset = Disease.objects.prefetch_related("crops")
    serializer_class = DiseaseSerializer


class SubmissionListCreateView(generics.ListCreateAPIView):
    serializer_class = SubmissionSerializer
    filterset_class = SubmissionFilter
    search_fields = ("description", "crop__name", "farmer__username", "farmer__first_name")
    ordering_fields = ("submitted_at", "updated_at", "diagnosis__confidence", "status")

    def get_permissions(self):
        # Only farmers submit photos; everyone signed in can list what they are allowed to see.
        if self.request.method == "POST":
            return (IsFarmer(),)
        return (IsAuthenticated(),)

    def get_queryset(self):
        return with_chat_summary(visible_submissions(self.request.user))

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        # REL-5: the row and its queued diagnosis are saved together or not at all. A row without
        # a task would wait for the model forever, and the farmer would send it again.
        try:
            with transaction.atomic():
                submission = serializer.save(farmer=request.user)
                # The worker diagnoses it; the farmer polls the submission until it is diagnosed.
                # With the database backend the task row commits with this transaction.
                # Confirms the request on the farmer's phone (push notification).
                notify_farmer_on_commit(submission, SUBMISSION_RECEIVED)
                predict_submission.enqueue(submission.pk)
        except Exception:
            if serializer.instance is not None:
                serializer.instance.image.delete(save=False)
            raise

        submission = with_chat_summary(visible_submissions(request.user)).get(pk=submission.pk)
        return Response(self.get_serializer(submission).data, status=status.HTTP_201_CREATED)


class SubmissionDetailView(generics.RetrieveUpdateDestroyAPIView):
    """Read, edit or delete one submission.

    Business rule 8: a farmer can edit or delete their own submission only while it is still
    waiting for the model (status "submitted"); once diagnosed it is part of the record. An admin
    can delete any submission. The photo itself cannot be replaced: delete and submit again.
    """

    serializer_class = SubmissionSerializer

    def get_queryset(self):
        return with_chat_summary(visible_submissions(self.request.user))

    def check_change_allowed(self, submission):
        user = self.request.user
        if self.request.method == "DELETE" and user.role == "admin":
            return
        if user.role != "farmer" or submission.farmer_id != user.pk:
            self.permission_denied(self.request, "Only the farmer who sent it can change it.")
        if submission.status != Submission.Status.SUBMITTED:
            raise serializers.ValidationError(
                {"detail": "Only submissions still waiting for the model can be changed."}
            )

    def update(self, request, *args, **kwargs):
        partial = kwargs.pop("partial", False)
        with transaction.atomic():
            # Lock the row so the worker cannot diagnose it half-way through the edit.
            submission = get_object_or_404(
                visible_submissions(request.user).select_for_update(of=("self",)), pk=kwargs["pk"]
            )
            self.check_change_allowed(submission)
            serializer = SubmissionUpdateSerializer(submission, data=request.data, partial=partial)
            serializer.is_valid(raise_exception=True)
            serializer.save()
        submission = self.get_queryset().get(pk=submission.pk)
        return Response(self.get_serializer(submission).data)

    def destroy(self, request, *args, **kwargs):
        with transaction.atomic():
            submission = get_object_or_404(
                visible_submissions(request.user).select_for_update(of=("self",)), pk=kwargs["pk"]
            )
            self.check_change_allowed(submission)
            image = submission.image
            submission.delete()
            # Remove the photo only once the row is gone for good.
            transaction.on_commit(lambda: image.delete(save=False))
        return Response(status=status.HTTP_204_NO_CONTENT)


class SubmissionImageView(APIView):
    """Serves a submission's photo to the people allowed to see the submission (rule 1).

    Photos are never served as public /media/ files: farmers' images stay private.
    """

    def get(self, request, pk):
        submission = get_object_or_404(visible_submissions(request.user), pk=pk)
        try:
            image = submission.image.open("rb")
        except (FileNotFoundError, ValueError) as error:
            raise Http404("This submission's image is missing.") from error
        response = FileResponse(image, content_type=image_content_type(submission.image.name))
        response["Cache-Control"] = "private, max-age=3600"
        return response


def image_content_type(name):
    extension = name.rsplit(".", 1)[-1].lower()
    return {"png": "image/png", "webp": "image/webp"}.get(extension, "image/jpeg")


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

        submission = with_chat_summary(visible_submissions(request.user)).get(pk=pk)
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
                    {
                        "detail": "Only diagnosed submissions that are not yet reviewed can be reviewed."
                    }
                )
            advance(submission, Submission.Status.REVIEWED)
            Correction.objects.create(
                diagnosis=diagnosis,
                agronomist=request.user,
                corrected_class=review.validated_data["corrected_class"],
                notes=review.validated_data["notes"].strip(),
            )
            submission.save(update_fields=("status", "updated_at"))
            notify_farmer_on_commit(submission, REVIEW_DONE)

        submission = with_chat_summary(visible_submissions(request.user)).get(pk=pk)
        return Response(SubmissionSerializer(submission, context={"request": request}).data)


class SubmissionCloseView(APIView):
    permission_classes = (IsAgronomist,)

    def post(self, request, pk):
        with transaction.atomic():
            submission = get_object_or_404(Submission.objects.select_for_update(), pk=pk)
            advance(submission, Submission.Status.CLOSED)
            submission.closed_at = timezone.now()
            submission.save(update_fields=("status", "closed_at", "updated_at"))

        submission = with_chat_summary(visible_submissions(request.user)).get(pk=pk)
        return Response(SubmissionSerializer(submission, context={"request": request}).data)


class SubmissionMessagesView(generics.ListCreateAPIView):
    """The chat thread of one submission.

    Whoever can see the submission can read and post: its farmer (rule 1), agronomists and
    admins. Closed cases are archived, so their thread is read-only. `?after=<id>` returns
    only newer messages, which keeps polling cheap.
    """

    serializer_class = MessageSerializer
    pagination_class = None
    filter_backends = ()

    def get_submission(self):
        if not hasattr(self, "_submission"):
            self._submission = get_object_or_404(
                visible_submissions(self.request.user), pk=self.kwargs["pk"]
            )
        return self._submission

    def get_queryset(self):
        messages = Message.objects.filter(submission=self.get_submission()).select_related("sender")
        after = self.request.query_params.get("after")
        if after:
            if not after.isdigit():
                raise serializers.ValidationError({"after": "Must be a message id."})
            return messages.filter(id__gt=int(after))[:MESSAGE_LIMIT]
        # The most recent messages, oldest first.
        latest = messages.order_by("-created_at", "-id")[:MESSAGE_LIMIT]
        return list(reversed(latest))

    def perform_create(self, serializer):
        submission = self.get_submission()
        if submission.status == Submission.Status.CLOSED:
            raise serializers.ValidationError(
                {"detail": "This case is closed, so its chat is read-only."}
            )
        message = serializer.save(submission=submission, sender=self.request.user)
        # The farmer hears about answers from the agronomists, not about their own messages.
        if message.sender_id != submission.farmer_id:
            notify_farmer_on_commit(submission, NEW_MESSAGE, message_id=message.pk)


class StatsView(APIView):
    """Counts and trends for the dashboard, honouring the same filters as the submission list."""

    permission_classes = (IsAgronomist,)

    def get(self, request):
        filterset = SubmissionFilter(request.query_params, queryset=Submission.objects.all())
        if not filterset.is_valid():
            raise serializers.ValidationError(filterset.errors)
        submissions = filterset.qs

        by_status = dict(submissions.order_by().values_list("status").annotate(count=Count("id")))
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
                "average_confidence": submissions.aggregate(value=Avg("diagnosis__confidence"))[
                    "value"
                ],
            }
        )


def filtered_submissions(request):
    filterset = SubmissionFilter(request.query_params, queryset=Submission.objects.all())
    if not filterset.is_valid():
        raise serializers.ValidationError(filterset.errors)
    return filterset.qs


def agreement(confirmed, reviewed):
    return round(confirmed / reviewed, 4) if reviewed else None


class MapView(APIView):
    """Located submissions as light map points, honouring the submission filters."""

    permission_classes = (IsAgronomist,)

    def get(self, request):
        located = filtered_submissions(request).filter(
            latitude__isnull=False, longitude__isnull=False
        )
        rows = (
            located.order_by("-submitted_at")
            .annotate(
                label=Coalesce(
                    "diagnosis__correction__corrected_class__name",
                    "diagnosis__predicted_class",
                ),
            )
            .values(
                "id",
                "latitude",
                "longitude",
                "status",
                "label",
                "submitted_at",
                crop_name=F("crop__name"),
                region_name=F("region__name"),
                confidence=F("diagnosis__confidence"),
                verified=F("diagnosis__correction__id"),
            )[:MAP_POINT_LIMIT]
        )
        points = [
            {
                **row,
                "latitude": float(row["latitude"]),
                "longitude": float(row["longitude"]),
                "verified": row["verified"] is not None,
            }
            for row in rows
        ]
        total = located.count()
        return Response({"points": points, "total": total, "truncated": total > len(points)})


class ModelPerformanceView(APIView):
    """How the model does against agronomist-verified labels: confusion matrix and agreement."""

    permission_classes = (IsAgronomist,)

    def get(self, request):
        reviewed = list(
            filtered_submissions(request)
            .filter(diagnosis__correction__isnull=False)
            .order_by("diagnosis__correction__created_at")
            .values_list(
                "diagnosis__predicted_class",
                "diagnosis__correction__corrected_class__name",
                "diagnosis__confidence",
                "diagnosis__model_version",
                "diagnosis__correction__created_at",
            )
        )

        classes = list(Disease.objects.values_list("name", flat=True))
        known = {name.lower() for name in classes}
        for predicted, verified, *_ in reviewed:
            for name in (predicted, verified):
                if name.lower() not in known:
                    classes.append(name)
                    known.add(name.lower())
        index = {name.lower(): position for position, name in enumerate(classes)}

        # Rows are the verified label, columns the model's prediction.
        matrix = [[0] * len(classes) for _ in classes]
        for predicted, verified, *_ in reviewed:
            matrix[index[verified.lower()]][index[predicted.lower()]] += 1

        per_class = []
        for position, name in enumerate(classes):
            true_positive = matrix[position][position]
            support = sum(matrix[position])
            predicted_total = sum(row[position] for row in matrix)
            precision = true_positive / predicted_total if predicted_total else None
            recall = true_positive / support if support else None
            f1 = (
                2 * precision * recall / (precision + recall)
                if precision and recall
                else (0.0 if support or predicted_total else None)
            )
            per_class.append(
                {
                    "label": name,
                    "support": support,
                    "predicted": predicted_total,
                    "precision": None if precision is None else round(precision, 4),
                    "recall": None if recall is None else round(recall, 4),
                    "f1": None if f1 is None else round(f1, 4),
                }
            )
        scored = [item["f1"] for item in per_class if item["support"]]

        def grouped(key_of, keys=None):
            totals = {}
            for row in reviewed:
                key = key_of(row)
                count, confirmed = totals.get(key, (0, 0))
                totals[key] = (count + 1, confirmed + (row[0].lower() == row[1].lower()))
            return [
                (key, *totals.get(key, (0, 0))) for key in (keys if keys is not None else totals)
            ]

        def band_of(row):
            return next(label for low, high, label in CONFIDENCE_BANDS if low <= row[2] < high)

        def week_of(row):
            day = timezone.localtime(row[4]).date()
            return (day - timedelta(days=day.weekday())).isoformat()

        confirmed = sum(
            predicted.lower() == verified.lower() for predicted, verified, *_ in reviewed
        )
        return Response(
            {
                "reviewed": len(reviewed),
                "accuracy": agreement(confirmed, len(reviewed)),
                "macro_f1": round(sum(scored) / len(scored), 4) if scored else None,
                "classes": classes,
                "matrix": matrix,
                "per_class": per_class,
                "by_model_version": [
                    {"model_version": key, "reviewed": count, "agreement": agreement(ok, count)}
                    for key, count, ok in grouped(lambda row: row[3])
                ],
                "by_confidence": [
                    {"band": key, "reviewed": count, "agreement": agreement(ok, count)}
                    for key, count, ok in grouped(
                        band_of, [label for *_, label in CONFIDENCE_BANDS]
                    )
                ],
                "weekly": [
                    {"week_start": key, "reviewed": count, "agreement": agreement(ok, count)}
                    for key, count, ok in grouped(week_of)
                ],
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
                    submission_image_url(request, submission),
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
