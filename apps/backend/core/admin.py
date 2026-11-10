from django.contrib import admin

from .models import Correction, Crop, Diagnosis, Disease, Message, Region, Submission


@admin.register(Crop)
class CropAdmin(admin.ModelAdmin):
    list_display = ("name", "category")
    search_fields = ("name",)


@admin.register(Region)
class RegionAdmin(admin.ModelAdmin):
    list_display = ("name", "country")
    list_filter = ("country",)
    search_fields = ("name",)


@admin.register(Disease)
class DiseaseAdmin(admin.ModelAdmin):
    list_display = ("name",)
    filter_horizontal = ("crops",)
    search_fields = ("name",)


@admin.register(Submission)
class SubmissionAdmin(admin.ModelAdmin):
    list_display = ("id", "farmer", "crop", "region", "status", "submitted_at")
    list_filter = ("status", "crop", "region")
    search_fields = ("farmer__username", "description")
    readonly_fields = ("status", "submitted_at", "updated_at", "closed_at")


@admin.register(Diagnosis)
class DiagnosisAdmin(admin.ModelAdmin):
    list_display = ("submission", "predicted_class", "confidence", "model_version", "created_at")
    list_filter = ("predicted_class", "model_version")


@admin.register(Correction)
class CorrectionAdmin(admin.ModelAdmin):
    list_display = ("diagnosis", "corrected_class", "agronomist", "created_at")
    list_filter = ("corrected_class",)


@admin.register(Message)
class MessageAdmin(admin.ModelAdmin):
    list_display = ("submission", "sender", "created_at")
    search_fields = ("body", "sender__username")
    readonly_fields = ("created_at",)
