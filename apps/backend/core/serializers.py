from django.urls import reverse
from rest_framework import serializers

from .images import InvalidImage, sanitize_image
from .models import Correction, Crop, Diagnosis, Disease, Message, Region, Submission

MAX_IMAGE_BYTES = 5 * 1024 * 1024


def submission_image_url(request, submission):
    """The permission-checked URL of a submission's photo (never a public /media/ path)."""
    path = reverse("submission-image", args=(submission.pk,))
    return request.build_absolute_uri(path) if request else path


class CropSerializer(serializers.ModelSerializer):
    class Meta:
        model = Crop
        fields = ("id", "name", "category")


class RegionSerializer(serializers.ModelSerializer):
    class Meta:
        model = Region
        fields = ("id", "name", "country")


class DiseaseSerializer(serializers.ModelSerializer):
    crops = serializers.PrimaryKeyRelatedField(
        many=True,
        queryset=Crop.objects.all(),
        required=False,
    )

    class Meta:
        model = Disease
        fields = ("id", "name", "advice", "crops")


class CorrectionSerializer(serializers.ModelSerializer):
    corrected_class_name = serializers.CharField(source="corrected_class.name", read_only=True)
    agronomist_name = serializers.SerializerMethodField()
    confirms_prediction = serializers.BooleanField(read_only=True)

    class Meta:
        model = Correction
        fields = (
            "id",
            "corrected_class",
            "corrected_class_name",
            "confirms_prediction",
            "notes",
            "agronomist",
            "agronomist_name",
            "created_at",
        )
        read_only_fields = fields

    def get_agronomist_name(self, correction):
        return correction.agronomist.get_full_name() or correction.agronomist.username


class DiagnosisSerializer(serializers.ModelSerializer):
    correction = CorrectionSerializer(read_only=True, allow_null=True)

    class Meta:
        model = Diagnosis
        fields = (
            "id",
            "predicted_class",
            "disease",
            "confidence",
            "scores",
            "advice",
            "model_version",
            "inference_ms",
            "created_at",
            "correction",
        )
        read_only_fields = fields


class LastMessageSerializer(serializers.ModelSerializer):
    """The newest message of a case, for the conversation list's preview line."""

    sender_name = serializers.SerializerMethodField()
    sender_role = serializers.CharField(source="sender.role", read_only=True)

    class Meta:
        model = Message
        fields = ("id", "sender", "sender_name", "sender_role", "body", "created_at")
        read_only_fields = fields

    def get_sender_name(self, message):
        return message.sender.get_full_name() or message.sender.username


class SubmissionListSerializer(serializers.ListSerializer):
    """Loads the latest message of every case on the page in one query."""

    def to_representation(self, data):
        submissions = list(data.all() if hasattr(data, "all") else data)
        ids = [getattr(s, "last_message_id", None) for s in submissions]
        self.context["last_messages"] = Message.objects.select_related("sender").in_bulk(
            [pk for pk in ids if pk]
        )
        return super().to_representation(submissions)


class SubmissionSerializer(serializers.ModelSerializer):
    farmer_name = serializers.SerializerMethodField()
    crop_name = serializers.CharField(source="crop.name", read_only=True)
    region_name = serializers.SerializerMethodField()
    diagnosis = serializers.SerializerMethodField()
    verified_label = serializers.SerializerMethodField()
    message_count = serializers.SerializerMethodField()
    last_message = serializers.SerializerMethodField()

    class Meta:
        model = Submission
        list_serializer_class = SubmissionListSerializer
        fields = (
            "id",
            "farmer",
            "farmer_name",
            "crop",
            "crop_name",
            "region",
            "region_name",
            "image",
            "description",
            "latitude",
            "longitude",
            "status",
            "prediction_error",
            "diagnosis",
            "verified_label",
            "message_count",
            "last_message",
            "submitted_at",
            "updated_at",
            "closed_at",
        )
        read_only_fields = (
            "id",
            "farmer",
            "farmer_name",
            "crop_name",
            "region_name",
            "status",
            "prediction_error",
            "diagnosis",
            "verified_label",
            "message_count",
            "last_message",
            "submitted_at",
            "updated_at",
            "closed_at",
        )
        extra_kwargs = {"image": {"required": True, "allow_empty_file": False}}

    def get_farmer_name(self, submission):
        return submission.farmer.get_full_name() or submission.farmer.username

    def get_region_name(self, submission):
        return str(submission.region) if submission.region else None

    def get_diagnosis(self, submission):
        diagnosis = getattr(submission, "diagnosis", None)
        return DiagnosisSerializer(diagnosis, context=self.context).data if diagnosis else None

    def get_verified_label(self, submission):
        diagnosis = getattr(submission, "diagnosis", None)
        correction = getattr(diagnosis, "correction", None) if diagnosis else None
        return correction.corrected_class.name if correction else None

    def get_message_count(self, submission):
        count = getattr(submission, "message_count", None)
        return submission.messages.count() if count is None else count

    def get_last_message(self, submission):
        if hasattr(submission, "last_message_id"):
            pk = submission.last_message_id
            if pk is None:
                return None
            message = self.context.get("last_messages", {}).get(pk)
            if message is None:
                message = Message.objects.select_related("sender").filter(pk=pk).first()
        else:
            message = submission.messages.select_related("sender").order_by("-created_at", "-id").first()
        return LastMessageSerializer(message).data if message else None

    def to_representation(self, submission):
        data = super().to_representation(submission)
        if submission.image:
            data["image"] = submission_image_url(self.context.get("request"), submission)
        return data

    def create(self, validated_data):
        submission = Submission(**validated_data)
        try:
            submission.save()
        except Exception:
            # REL-5: the photo is written to storage before the row is inserted. If the insert
            # fails, remove it: a private photo with no row is unreachable and never deleted.
            if submission.image.name:
                submission.image.delete(save=False)
            raise
        return submission

    def validate_image(self, image):
        # Business rule 5: images only, at most 5 MB. The type is checked from the file's
        # contents, and the stored copy is re-encoded without EXIF (GPS) metadata.
        if image.size > MAX_IMAGE_BYTES:
            raise serializers.ValidationError("Image must be 5 MB or smaller.")
        try:
            return sanitize_image(image, image.name)
        except InvalidImage as error:
            raise serializers.ValidationError(str(error)) from error

    def validate(self, attrs):
        has_latitude = attrs.get("latitude") is not None
        has_longitude = attrs.get("longitude") is not None
        if has_latitude != has_longitude:
            raise serializers.ValidationError(
                {"latitude": "Provide both latitude and longitude, or neither."}
            )
        return attrs


class SubmissionUpdateSerializer(serializers.ModelSerializer):
    """The fields a farmer may change while the submission waits for the model."""

    class Meta:
        model = Submission
        fields = ("crop", "region", "description", "latitude", "longitude")

    def validate(self, attrs):
        latitude = attrs.get("latitude", getattr(self.instance, "latitude", None))
        longitude = attrs.get("longitude", getattr(self.instance, "longitude", None))
        if (latitude is None) != (longitude is None):
            raise serializers.ValidationError(
                {"latitude": "Provide both latitude and longitude, or neither."}
            )
        return attrs


class PredictionResultSerializer(serializers.Serializer):
    predicted_class = serializers.CharField(max_length=100)
    confidence = serializers.FloatField(min_value=0, max_value=1)
    model_version = serializers.CharField(max_length=100)
    scores = serializers.DictField(child=serializers.FloatField(), required=False)
    inference_ms = serializers.FloatField(required=False, allow_null=True)


class ReviewSerializer(serializers.Serializer):
    corrected_class = serializers.PrimaryKeyRelatedField(queryset=Disease.objects.all())
    notes = serializers.CharField(max_length=5000, allow_blank=True, required=False, default="")


class MessageSerializer(serializers.ModelSerializer):
    sender_name = serializers.SerializerMethodField()
    sender_role = serializers.CharField(source="sender.role", read_only=True)

    class Meta:
        model = Message
        fields = ("id", "submission", "sender", "sender_name", "sender_role", "body", "created_at")
        read_only_fields = (
            "id",
            "submission",
            "sender",
            "sender_name",
            "sender_role",
            "created_at",
        )

    def get_sender_name(self, message):
        return message.sender.get_full_name() or message.sender.username

    def validate_body(self, body):
        body = body.strip()
        if not body:
            raise serializers.ValidationError("Message cannot be empty.")
        return body
