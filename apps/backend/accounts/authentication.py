from auditlog.context import auditlog_value
from rest_framework import exceptions
from rest_framework.authentication import CSRFCheck
from rest_framework_simplejwt.authentication import JWTAuthentication


class CookieJWTAuthentication(JWTAuthentication):
    def authenticate(self, request):
        raw = request.COOKIES.get("access")
        if not raw:
            return None
        token = self.get_validated_token(raw)
        check = CSRFCheck(lambda r: None)
        check.process_request(request)
        reason = check.process_view(request, None, (), {})
        if reason:
            raise exceptions.PermissionDenied(f"CSRF Failed: {reason}")
        user = self.get_user(token)
        record_audit_actor(user)
        return user, token


def record_audit_actor(user):
    """AuditlogMiddleware captures request.user before DRF has read the JWT cookie,
    so hand it the authenticated user here; it is read when each log entry is saved."""
    try:
        auditlog_value.get()["actor"] = user
    except LookupError:
        pass
