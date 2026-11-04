from django.urls import path

from .views import (
    CsrfCookieView,
    CurrentUserView,
    DevCredentialsView,
    LoginView,
    LogoutView,
    RefreshView,
    RegistrationView,
)

urlpatterns = [
    path("csrf/", CsrfCookieView.as_view(), name="auth-csrf"),
    path("dev-credentials/", DevCredentialsView.as_view(), name="auth-dev-credentials"),
    path("register/", RegistrationView.as_view(), name="auth-register"),
    path("login/", LoginView.as_view(), name="auth-login"),
    path("me/", CurrentUserView.as_view(), name="auth-me"),
    path("refresh/", RefreshView.as_view(), name="auth-refresh"),
    path("logout/", LogoutView.as_view(), name="auth-logout"),
]
