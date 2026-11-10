from django.urls import path

from .views import (
    AuditLogView,
    CropListView,
    DiseaseListView,
    MapView,
    ModelPerformanceView,
    RegionListView,
    StatsView,
    SubmissionCloseView,
    SubmissionDetailView,
    SubmissionImageView,
    SubmissionListCreateView,
    SubmissionMessagesView,
    SubmissionPredictionView,
    SubmissionReviewView,
    TrainingSetExportView,
)

urlpatterns = [
    path("crops/", CropListView.as_view(), name="crop-list"),
    path("regions/", RegionListView.as_view(), name="region-list"),
    path("diseases/", DiseaseListView.as_view(), name="disease-list"),
    path("submissions/", SubmissionListCreateView.as_view(), name="submission-list"),
    path("submissions/<int:pk>/", SubmissionDetailView.as_view(), name="submission-detail"),
    path("submissions/<int:pk>/image/", SubmissionImageView.as_view(), name="submission-image"),
    path(
        "submissions/<int:pk>/prediction/",
        SubmissionPredictionView.as_view(),
        name="submission-prediction",
    ),
    path(
        "submissions/<int:pk>/review/",
        SubmissionReviewView.as_view(),
        name="submission-review",
    ),
    path(
        "submissions/<int:pk>/messages/",
        SubmissionMessagesView.as_view(),
        name="submission-messages",
    ),
    path("submissions/<int:pk>/close/", SubmissionCloseView.as_view(), name="submission-close"),
    path("stats/", StatsView.as_view(), name="stats"),
    path("map/", MapView.as_view(), name="map"),
    path("model-performance/", ModelPerformanceView.as_view(), name="model-performance"),
    path("training-set/", TrainingSetExportView.as_view(), name="training-set"),
    path("audit-log/", AuditLogView.as_view(), name="audit-log"),
]
