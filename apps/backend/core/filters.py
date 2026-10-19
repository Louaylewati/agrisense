import django_filters

from .models import Submission


class SubmissionFilter(django_filters.FilterSet):
    submitted_after = django_filters.DateFilter(field_name="submitted_at", lookup_expr="date__gte")
    submitted_before = django_filters.DateFilter(field_name="submitted_at", lookup_expr="date__lte")
    predicted_class = django_filters.CharFilter(
        field_name="diagnosis__predicted_class",
        lookup_expr="iexact",
    )
    min_confidence = django_filters.NumberFilter(
        field_name="diagnosis__confidence",
        lookup_expr="gte",
    )
    max_confidence = django_filters.NumberFilter(
        field_name="diagnosis__confidence",
        lookup_expr="lte",
    )

    class Meta:
        model = Submission
        fields = ("status", "crop", "region", "farmer")
