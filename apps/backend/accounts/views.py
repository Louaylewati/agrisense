from decouple import config
from django.conf import settings
from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.middleware.csrf import get_token
from rest_framework import generics, serializers, status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.settings import api_settings
from rest_framework_simplejwt.tokens import RefreshToken, TokenError

from .models import User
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
