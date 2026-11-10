import 'app_config.dart';

final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

/// Django usernames: letters, digits and @ . + - _ only.
final RegExp _usernamePattern = RegExp(r'^[\w.@+-]+$');

String? validateName(String? value) {
  if (value == null || value.trim().length < 2) {
    return 'Enter your full name';
  }
  return null;
}

String? validateUsername(String? value) {
  final String username = (value ?? '').trim();
  if (username.length < 3) return 'Use at least 3 characters';
  if (username.length > 150) return 'Use at most 150 characters';
  if (!_usernamePattern.hasMatch(username)) {
    return 'Use letters, numbers and @ . + - _ only';
  }
  return null;
}

String? validateEmail(String? value) {
  final String email = (value ?? '').trim();
  if (email.isEmpty) return 'Enter your email';
  if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address';
  return null;
}

/// Sign-in accepts a username or an email address.
String? validateIdentifier(String? value) {
  if ((value ?? '').trim().isEmpty) return 'Enter your username or email';
  return null;
}

/// For sign-in: the server checks the password itself.
String? validatePasswordPresent(String? value) {
  if (value == null || value.isEmpty) return 'Enter your password';
  return null;
}

/// For sign-up: mirrors the server's length and all-digits rules.
String? validateNewPassword(String? value) {
  if (value == null || value.isEmpty) return 'Enter a password';
  if (value.length < AppConfig.minPasswordLength) {
    return 'Use at least ${AppConfig.minPasswordLength} characters';
  }
  if (RegExp(r'^\d+$').hasMatch(value)) return 'Do not use only numbers';
  return null;
}
