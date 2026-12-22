from django.urls import path

from .views import (
    CsrfCookieView,
    CurrentUserView,
    DevCredentialsView,
    DeviceRegistrationView,
    DeviceUnregistrationView,
    FirebaseTokenView,
    LoginView,
    LogoutView,
    RefreshView,
    RegistrationView,
    TokenLoginView,
    TokenLogoutView,
    TokenRefreshView,
    TokenRegistrationView,
)

urlpatterns = [
    path("csrf/", CsrfCookieView.as_view(), name="auth-csrf"),
    path("dev-credentials/", DevCredentialsView.as_view(), name="auth-dev-credentials"),
    path("register/", RegistrationView.as_view(), name="auth-register"),
    path("login/", LoginView.as_view(), name="auth-login"),
    path("me/", CurrentUserView.as_view(), name="auth-me"),
    path("refresh/", RefreshView.as_view(), name="auth-refresh"),
    path("logout/", LogoutView.as_view(), name="auth-logout"),
    # Mobile app: tokens in the JSON body, sent back as `Authorization: Bearer <access>`.
    path("token/", TokenLoginView.as_view(), name="auth-token"),
    path("token/register/", TokenRegistrationView.as_view(), name="auth-token-register"),
    path("token/refresh/", TokenRefreshView.as_view(), name="auth-token-refresh"),
    path("token/logout/", TokenLogoutView.as_view(), name="auth-token-logout"),
    # Mobile app: Firebase Authentication proves the identity, AgriSense issues the tokens.
    path("token/firebase/", FirebaseTokenView.as_view(), name="auth-token-firebase"),
    # Mobile app: push notification devices.
    path("devices/", DeviceRegistrationView.as_view(), name="auth-devices"),
    path("devices/unregister/", DeviceUnregistrationView.as_view(), name="auth-devices-unregister"),
]
