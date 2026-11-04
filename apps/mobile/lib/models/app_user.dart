import '../core/formatters.dart';

/// A registered AgriSense user. Farmers use the mobile app; agronomists /
/// admins use the web dashboard, but the role is part of the shared model.
class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.region,
    required this.role,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final String region;
  final String role;
  final DateTime createdAt;

  bool get isExpert => role == 'agronomist' || role == 'admin';

  String get initials => initialsOf(fullName);

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      phone: json['phone'] as String? ?? '',
      region: json['region'] as String? ?? '',
      role: json['role'] as String? ?? 'farmer',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'fullName': fullName,
        'email': email,
        'phone': phone,
        'region': region,
        'role': role,
        'createdAt': createdAt.toIso8601String(),
      };

  AppUser copyWith({
    String? fullName,
    String? phone,
    String? region,
  }) {
    return AppUser(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email,
      phone: phone ?? this.phone,
      region: region ?? this.region,
      role: role,
      createdAt: createdAt,
    );
  }
}
