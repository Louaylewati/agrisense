"""
URL configuration for config project.
"""
from django.contrib import admin
from django.urls import include, path
from django_prometheus import exports as prometheus_exports
from drf_spectacular.views import SpectacularAPIView

from accounts.views import UserDetailView, UserListView
from config import health

urlpatterns = [
    path('admin/', admin.site.urls),
    path('metrics', prometheus_exports.ExportToDjangoView, name='prometheus-metrics'),
    path("api/health/live/", health.live, name="health-live"),
    path("api/health/ready/", health.ready, name="health-ready"),
    path("api/auth/", include("accounts.urls")),
    path("api/users/", UserListView.as_view(), name="user-list"),
    path("api/users/<int:pk>/", UserDetailView.as_view(), name="user-detail"),
    path("api/", include("core.urls")),
    path("api/schema/", SpectacularAPIView.as_view(), name="schema"),
]

# Uploaded photos are deliberately not served from MEDIA_URL, even in DEBUG: they are private
# and only reachable through /api/submissions/<id>/image/, which checks permissions.
