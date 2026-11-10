import '../core/formatters.dart';

/// The signed-in account, as returned by `/api/auth/me/`.
class AppUser {
  const AppUser({
    required this.id,
    required this.username,
    required this.email,
    required this.fullName,
    required this.role,
  });

  final int id;
  final String username;
  final String email;

  /// Django's `first_name`, which sign-up fills with the full name.
  final String fullName;
  final String role;

  bool get isFarmer => role == 'farmer';

  /// What to call the user: the full name, or the username when it is empty.
  String get displayName => fullName.trim().isEmpty ? username : fullName.trim();

  String get initials => initialsOf(displayName);

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: json['username'] as String? ?? '',
      email: json['email'] as String? ?? '',
      fullName: json['first_name'] as String? ?? '',
      role: json['role'] as String? ?? 'farmer',
    );
  }
}
