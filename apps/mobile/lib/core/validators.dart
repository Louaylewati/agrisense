import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'app_config.dart';

final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');

/// Form validators. Each takes the screen's [AppLocalizations] so the error
/// appears in the app's language, under the field it concerns.
class Validators {
  const Validators(this.l);

  final AppLocalizations l;

  FormFieldValidator<String> get name => (String? value) =>
      (value ?? '').trim().length < 2 ? l.validationNameRequired : null;

  FormFieldValidator<String> get email => (String? value) {
        final String email = (value ?? '').trim();
        if (email.isEmpty) return l.validationEmailRequired;
        if (!_emailPattern.hasMatch(email)) return l.validationEmailInvalid;
        return null;
      };

  /// For sign-in: Firebase checks the password itself.
  FormFieldValidator<String> get passwordPresent => (String? value) =>
      (value == null || value.isEmpty) ? l.validationPasswordRequired : null;

  /// For sign-up: long enough, with at least a letter and a digit.
  FormFieldValidator<String> get newPassword => (String? value) {
        if (value == null || value.isEmpty) return l.validationPasswordRequired;
        if (value.length < AppConfig.minPasswordLength) {
          return l.validationPasswordShort(AppConfig.minPasswordLength);
        }
        if (!RegExp(r'[A-Za-zÀ-ɏ؀-ۿ]').hasMatch(value) ||
            !RegExp(r'\d').hasMatch(value)) {
          return l.validationPasswordWeak;
        }
        return null;
      };

  FormFieldValidator<String> confirmPassword(String Function() password) =>
      (String? value) => value != password() ? l.validationPasswordMismatch : null;

  FormFieldValidator<String> maxLength(int max) =>
      (String? value) => (value ?? '').trim().length > max ? l.validationTooLong(max) : null;

  FormFieldValidator<String> message(int max) => (String? value) {
        final String text = (value ?? '').trim();
        if (text.isEmpty) return l.validationMessageRequired;
        if (text.length > max) return l.validationTooLong(max);
        return null;
      };

  FormFieldValidator<T> required<T>(String message) =>
      (T? value) => value == null ? message : null;
}
