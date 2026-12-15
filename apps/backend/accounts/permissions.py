from rest_framework.permissions import BasePermission


class HasRole(BasePermission):
    allowed = ()

    def has_permission(self, request, view):
        user = request.user
        role = getattr(user, "role", "")
        role = str(role).lower() if role else ""
        allowed = {str(a).lower() for a in self.allowed}
        return bool(user and user.is_authenticated and role in allowed)


class IsFarmer(HasRole):
    allowed = ("farmer",)


class IsAgronomist(HasRole):
    allowed = ("agronomist", "admin")


class IsAdmin(HasRole):
    allowed = ("admin",)
