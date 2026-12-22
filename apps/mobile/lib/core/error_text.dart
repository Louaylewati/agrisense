import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/auth_controller.dart';

/// An API failure in the app's language. The server's own explanations
/// (validation and business rules) are shown as the server wrote them.
String apiErrorText(AppLocalizations l, Object error) {
  if (error is! ApiException) return l.errorGeneric(0);
  return switch (error.kind) {
    ApiErrorKind.network => l.errorNetwork,
    ApiErrorKind.timeout => l.errorTimeout,
    ApiErrorKind.sessionExpired => l.authErrorSessionExpired,
    ApiErrorKind.permission => l.errorPermission,
    ApiErrorKind.notFound => l.errorNotFound,
    ApiErrorKind.tooLarge => l.errorTooLarge,
    ApiErrorKind.throttled => l.errorThrottled,
    ApiErrorKind.server => l.errorServer,
    ApiErrorKind.unexpected => l.errorUnexpected,
    ApiErrorKind.detail => error.message,
    ApiErrorKind.other => l.errorGeneric(error.statusCode),
  };
}

String authErrorText(AppLocalizations l, AuthFailure failure) {
  return switch (failure.reason) {
    AuthFailureReason.invalidCredentials => l.authErrorInvalidCredentials,
    AuthFailureReason.emailInUse => l.authErrorEmailInUse,
    AuthFailureReason.weakPassword => l.authErrorWeakPassword,
    AuthFailureReason.invalidEmail => l.authErrorInvalidEmail,
    AuthFailureReason.userDisabled => l.authErrorUserDisabled,
    AuthFailureReason.tooManyRequests => l.authErrorTooManyRequests,
    AuthFailureReason.network => l.authErrorNetwork,
    AuthFailureReason.google => l.authErrorGoogle,
    AuthFailureReason.notConfigured => l.authErrorNotConfigured,
    AuthFailureReason.farmersOnly => l.authErrorFarmersOnly,
    AuthFailureReason.sessionExpired => l.authErrorSessionExpired,
    AuthFailureReason.api => apiErrorText(l, failure.apiError!),
    AuthFailureReason.unknown => l.authErrorUnknown,
  };
}
