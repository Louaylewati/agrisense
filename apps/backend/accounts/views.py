import re

from decouple import config
from django.conf import settings
from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.middleware.csrf import get_token
from django.utils import timezone
from rest_framework import generics, serializers, status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.tokens import RefreshToken, TokenError

from .firebase import FirebaseNotConfigured, InvalidFirebaseToken, verify_id_token
from .models import DeviceToken, User
from .permissions import IsAdmin


class PublicUserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ("id", "username", "email", "first_name", "role")


class RegistrationSerializer(serializers.Serializer):
    username = serializers.CharField(max_length=150)
    email = serializers.EmailField()
    first_name = serializers.CharField(max_length=150)
    # Sign-up only creates farmers; an admin promotes accounts to agronomist from the Users page.
    # The field stays optional so older clients that still send "farmer" keep working.
    role = serializers.ChoiceField(
        choices=((User.Role.FARMER, "Farmer"),),
        required=False,
        default=User.Role.FARMER,
        error_messages={
            "invalid_choice": "Sign-up creates farmer accounts only. Ask an admin for other roles."
        },
    )
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    def validate_username(self, value):
        if User.objects.filter(username__iexact=value).exists():
            raise serializers.ValidationError("This username is already taken.")
        return value

    def validate_email(self, value):
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("An account with this email already exists.")
        return value

    def validate_password(self, value):
        try:
            validate_password(value)
        except DjangoValidationError as error:
            raise serializers.ValidationError(error.messages) from error
        return value

    def create(self, validated_data):
        return User.objects.create_user(**validated_data)


class LoginSerializer(serializers.Serializer):
    identifier = serializers.CharField()
    password = serializers.CharField(
        write_only=True,
        trim_whitespace=False,
        style={"input_type": "password"},
    )


def set_auth_cookies(response, user):
    refresh = RefreshToken.for_user(user)
    cookie_options = {
        "httponly": True,
        "secure": settings.USE_HTTPS,
        "samesite": "Lax",
        "path": "/",
    }
    response.set_cookie(
        "access",
        str(refresh.access_token),
        max_age=int(api_settings.ACCESS_TOKEN_LIFETIME.total_seconds()),
        **cookie_options,
    )
    response.set_cookie(
        "refresh",
        str(refresh),
        max_age=int(api_settings.REFRESH_TOKEN_LIFETIME.total_seconds()),
        **cookie_options,
    )


def clear_auth_cookies(response):
    response.delete_cookie("access", path="/", samesite="Lax")
    response.delete_cookie("refresh", path="/", samesite="Lax")


class CsrfCookieView(APIView):
    permission_classes = (AllowAny,)
    authentication_classes = ()

    def get(self, request):
        get_token(request)
        return Response({"detail": "CSRF cookie set."})


class DevCredentialsView(APIView):
    """Hands the bootstrap accounts' credentials to the login page, in local development only."""

    permission_classes = (AllowAny,)
    authentication_classes = ()

    def get(self, request):
        if not settings.DEBUG:
            return Response(status=status.HTTP_404_NOT_FOUND)
        accounts = []
        for prefix, role in (
            ("ADMIN", "admin"),
            ("FARMER", "farmer"),
            ("AGRONOMIST", "agronomist"),
        ):
            username = config(f"{prefix}_USERNAME", default="")
            password = config(f"{prefix}_PASSWORD", default="")
            if username and password:
                accounts.append({"role": role, "identifier": username, "password": password})
        if not accounts:
            return Response(status=status.HTTP_404_NOT_FOUND)
        return Response(accounts)


class RegistrationView(APIView):
    permission_classes = (AllowAny,)
    throttle_scope = "register"
    authentication_classes = ()

    def post(self, request):
        serializer = RegistrationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        response = Response(
            PublicUserSerializer(user).data,
            status=status.HTTP_201_CREATED,
        )
        get_token(request)
        set_auth_cookies(response, user)
        return response


class LoginView(APIView):
    permission_classes = (AllowAny,)
    throttle_scope = "login"
    authentication_classes = ()

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user, failure = sign_in(request, serializer.validated_data)
        if failure is not None:
            return failure

        response = Response(PublicUserSerializer(user).data)
        get_token(request)
        set_auth_cookies(response, user)
        return response


def sign_in(request, credentials):
    """Checks a username-or-email and password. Returns (user, None) or (None, error response)."""
    identifier = credentials["identifier"]
    username = identifier
    if "@" in identifier:
        account = User.objects.filter(email__iexact=identifier).only("username").first()
        if account is not None:
            username = account.username

    # django-axes flags lockouts on the underlying HttpRequest, not DRF's wrapper.
    user = authenticate(request._request, username=username, password=credentials["password"])
    if getattr(request._request, "axes_locked_out", False):
        return None, Response(
            {"detail": "Too many failed sign-in attempts. Try again in one hour."},
            status=status.HTTP_429_TOO_MANY_REQUESTS,
        )
    if user is None:
        return None, Response(
            {"detail": "Invalid username/email or password."},
            status=status.HTTP_401_UNAUTHORIZED,
        )
    return user, None


def token_pair(user):
    refresh = RefreshToken.for_user(user)
    return {"access": str(refresh.access_token), "refresh": str(refresh)}


class TokenLoginView(APIView):
    """Mobile sign-in: the tokens come back in the body for the app's secure storage."""

    permission_classes = (AllowAny,)
    throttle_scope = "login"
    authentication_classes = ()

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user, failure = sign_in(request, serializer.validated_data)
        if failure is not None:
            return failure
        return Response({**token_pair(user), "user": PublicUserSerializer(user).data})


class TokenRegistrationView(APIView):
    """Mobile sign-up: creates a farmer account and signs it in with tokens."""

    permission_classes = (AllowAny,)
    throttle_scope = "register"
    authentication_classes = ()

    def post(self, request):
        serializer = RegistrationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        return Response(
            {**token_pair(user), "user": PublicUserSerializer(user).data},
            status=status.HTTP_201_CREATED,
        )


class FirebaseSignInSerializer(serializers.Serializer):
    id_token = serializers.CharField(max_length=4096, trim_whitespace=True)
    # Sent by the app's sign-up form; Google accounts carry their name in the token instead.
    full_name = serializers.CharField(max_length=150, required=False, allow_blank=True)


class FirebaseAccountConflict(Exception):
    pass


def _username_from_email(email):
    """A free Django username derived from the email's local part (letters, digits, @.+-_)."""
    base = re.sub(r"[^\w.@+-]", "", email.split("@")[0])[:140] or "farmer"
    candidate, suffix = base, 1
    while User.objects.filter(username__iexact=candidate).exists():
        suffix += 1
        candidate = f"{base}{suffix}"
    return candidate


def user_for_firebase(claims, full_name=""):
    """Finds or creates the AgriSense account behind a verified Firebase identity.

    Returns (user, created). An existing account with the same email is linked only when
    Firebase has verified that the person owns the address (always true for Google). An
    unverified email/password sign-up must not take over somebody else's account.
    """
    uid = claims["uid"]
    email = (claims.get("email") or "").strip().lower()
    email_verified = bool(claims.get("email_verified"))
    name = (full_name or claims.get("name") or "").strip()[:150]

    linked = User.objects.filter(firebase_uid=uid).first()
    if linked is not None:
        return linked, False
    if not email:
        raise FirebaseAccountConflict("Your Firebase account has no email address.")

    existing = User.objects.filter(email__iexact=email).first()
    if existing is not None:
        if existing.firebase_uid or not email_verified:
            raise FirebaseAccountConflict(
                "An AgriSense account already uses this email. Sign in with Google using "
                "this address to link it."
            )
        existing.firebase_uid = uid
        update_fields = ["firebase_uid"]
        if name and not existing.first_name:
            existing.first_name = name
            update_fields.append("first_name")
        existing.save(update_fields=update_fields)
        return existing, False

    try:
        with transaction.atomic():
            user = User(
                username=_username_from_email(email),
                email=email,
                first_name=name,
                role=User.Role.FARMER,
                firebase_uid=uid,
            )
            # Firebase holds the credentials; this account cannot sign in with a password here.
            user.set_unusable_password()
            user.save()
    except IntegrityError:
        # Two first sign-ins of the same account raced; the other one created it.
        return User.objects.get(firebase_uid=uid), False
    return user, True


class FirebaseTokenView(APIView):
    """Mobile sign-in through Firebase Authentication (email/password or Google).

    The app signs in with Firebase, then sends the Firebase ID token here. The token is verified
    with Google's public keys; the matching AgriSense account is found or created (farmer), and
    the usual AgriSense token pair comes back, so every other API call is unchanged.
    """

    permission_classes = (AllowAny,)
    throttle_scope = "login"
    authentication_classes = ()

    def post(self, request):
        serializer = FirebaseSignInSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            claims = verify_id_token(serializer.validated_data["id_token"])
        except FirebaseNotConfigured:
            return Response(
                {"detail": "Firebase sign-in is not available on this server yet."},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        except InvalidFirebaseToken:
            return Response(
                {"detail": "Your sign-in could not be verified. Please sign in again."},
                status=status.HTTP_401_UNAUTHORIZED,
            )

        try:
            user, created = user_for_firebase(
                claims, serializer.validated_data.get("full_name", "")
            )
        except FirebaseAccountConflict as error:
            return Response({"detail": str(error)}, status=status.HTTP_409_CONFLICT)
        if not user.is_active:
            return Response(
                {"detail": "This account is disabled. Contact an AgriSense administrator."},
                status=status.HTTP_403_FORBIDDEN,
            )

        user.last_login = timezone.now()
        user.save(update_fields=["last_login"])
        return Response(
            {**token_pair(user), "user": PublicUserSerializer(user).data, "created": created},
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )


class DeviceTokenSerializer(serializers.Serializer):
    token = serializers.CharField(max_length=512)
    language = serializers.ChoiceField(
        choices=DeviceToken.Language.choices, required=False, default="en"
    )


class DeviceRegistrationView(APIView):
    """Registers this phone for push notifications, or updates its language.

    A token belongs to one device; if another account used the phone before, the token moves to
    the account signed in now, so notifications never reach the previous user.
    """

    permission_classes = (IsAuthenticated,)

    def post(self, request):
        serializer = DeviceTokenSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        DeviceToken.objects.update_or_create(
            token=serializer.validated_data["token"],
            defaults={"user": request.user, "language": serializer.validated_data["language"]},
        )
        return Response(status=status.HTTP_204_NO_CONTENT)


class DeviceUnregistrationView(APIView):
    """Stops notifications to this phone, e.g. when the farmer signs out."""

    permission_classes = (IsAuthenticated,)

    def post(self, request):
        token = request.data.get("token") if isinstance(request.data, dict) else None
        if token:
            DeviceToken.objects.filter(user=request.user, token=token).delete()
        return Response(status=status.HTTP_204_NO_CONTENT)


class RefreshTokenField(serializers.Serializer):
    refresh = serializers.CharField()


class TokenRefreshView(APIView):
    """Swaps a refresh token for a new pair; the old refresh token stops working."""

    permission_classes = (AllowAny,)
    authentication_classes = ()

    def post(self, request):
        serializer = RefreshTokenField(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            old_refresh = RefreshToken(serializer.validated_data["refresh"])
            user = User.objects.get(pk=old_refresh[api_settings.USER_ID_CLAIM], is_active=True)
        except (TokenError, User.DoesNotExist, KeyError):
            return Response(
                {"detail": "Session expired. Please sign in again."},
                status=status.HTTP_401_UNAUTHORIZED,
            )
        old_refresh.blacklist()
        return Response({**token_pair(user), "user": PublicUserSerializer(user).data})


class TokenLogoutView(APIView):
    permission_classes = (AllowAny,)
    authentication_classes = ()

    def post(self, request):
        serializer = RefreshTokenField(data=request.data)
        if serializer.is_valid():
            try:
                RefreshToken(serializer.validated_data["refresh"]).blacklist()
            except TokenError:
                pass
        return Response(status=status.HTTP_204_NO_CONTENT)


class CurrentUserView(APIView):
    permission_classes = (IsAuthenticated,)

    def get(self, request):
        return Response(PublicUserSerializer(request.user).data)


class RefreshView(APIView):
    permission_classes = (AllowAny,)
    authentication_classes = ()

    def post(self, request):
        raw_refresh = request.COOKIES.get("refresh")
        if not raw_refresh:
            return Response(
                {"detail": "Authentication required."},
                status=status.HTTP_401_UNAUTHORIZED,
            )

        try:
            old_refresh = RefreshToken(raw_refresh)
            user_id = old_refresh[api_settings.USER_ID_CLAIM]
            user = User.objects.get(pk=user_id, is_active=True)
        except (TokenError, User.DoesNotExist, KeyError):
            response = Response(
                {"detail": "Session expired. Please sign in again."},
                status=status.HTTP_401_UNAUTHORIZED,
            )
            clear_auth_cookies(response)
            return response

        old_refresh.blacklist()
        response = Response(PublicUserSerializer(user).data)
        set_auth_cookies(response, user)
        return response


class LogoutView(APIView):
    permission_classes = (AllowAny,)
    authentication_classes = ()

    def post(self, request):
        raw_refresh = request.COOKIES.get("refresh")
        if raw_refresh:
            try:
                RefreshToken(raw_refresh).blacklist()
            except TokenError:
                pass

        response = Response(status=status.HTTP_204_NO_CONTENT)
        clear_auth_cookies(response)
        return response


class ManagedUserSerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = (
            "id",
            "username",
            "email",
            "first_name",
            "last_name",
            "role",
            "is_active",
            "date_joined",
            "last_login",
        )
        read_only_fields = ("id", "username", "email", "date_joined", "last_login")

    def validate(self, attrs):
        if self.instance == self.context["request"].user and (
            attrs.get("role", self.instance.role) != User.Role.ADMIN
            or attrs.get("is_active", True) is False
        ):
            raise serializers.ValidationError(
                {"detail": "You cannot remove your own admin access or deactivate yourself."}
            )
        return attrs


class UserListView(generics.ListAPIView):
    permission_classes = (IsAdmin,)
    serializer_class = ManagedUserSerializer
    queryset = User.objects.order_by("username")
    filterset_fields = ("role", "is_active")
    search_fields = ("username", "email", "first_name", "last_name")
    ordering_fields = ("username", "date_joined", "last_login")


class UserDetailView(generics.RetrieveUpdateAPIView):
    permission_classes = (IsAdmin,)
    serializer_class = ManagedUserSerializer
    queryset = User.objects.all()
    http_method_names = ("get", "patch", "head", "options")
