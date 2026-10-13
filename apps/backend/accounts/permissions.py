from rest_framework.permissions import BasePermission


class HasRole(BasePermission):
    allowed = ()

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and user.role in self.allowed)


class IsFarmer(HasRole):
    allowed = ("farmer",)


class IsAgronomist(HasRole):
    allowed = ("agronomist", "admin")


class IsAdmin(HasRole):
    allowed = ("admin",)