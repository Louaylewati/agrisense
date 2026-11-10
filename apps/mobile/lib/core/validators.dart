final RegExp _emailPattern = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

String? validateName(String? value) {
  if (value == null || value.trim().length < 2) {
    return 'Enter your full name';
  }
  return null;
}

String? validateEmail(String? value) {
  final String email = (value ?? '').trim();
  if (email.isEmpty) return 'Enter your email';
  if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address';
  return null;
}

String? validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Enter a password';
  if (value.length < 6) return 'Use at least 6 characters';
  return null;
}

String? validatePhone(String? value) {
  final String phone = (value ?? '').trim();
  if (phone.isEmpty) return 'Enter your phone number';
  if (phone.replaceAll(RegExp(r'[^0-9]'), '').length < 6) {
    return 'Enter a valid phone number';
  }
  return null;
}

String? validateRequired(String? value, String label) {
  if (value == null || value.trim().isEmpty) return '$label is required';
  return null;
}
