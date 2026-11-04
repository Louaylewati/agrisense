import 'diagnosis.dart';

/// Lifecycle of a sickness-review request.
class RequestStatus {
  const RequestStatus._();

  static const String pending = 'pending';
  static const String diagnosed = 'diagnosed';
  static const String reviewed = 'reviewed';
  static const String rejected = 'rejected';

  static const List<String> all = <String>[
    pending,
    diagnosed,
    reviewed,
    rejected,
  ];
}

/// A farmer's request for a crop-sickness review, optionally carrying an AI
/// diagnosis produced by the ML inference endpoint.
class ReviewRequest {
  const ReviewRequest({
    required this.id,
    required this.farmerId,
    required this.farmerName,
    required this.crop,
    required this.region,
    required this.symptoms,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.imagePath,
    this.diagnosis,
    this.expertNote,
  });

  final String id;
  final String farmerId;
  final String farmerName;
  final String crop;
  final String region;
  final String symptoms;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? imagePath;
  final Diagnosis? diagnosis;
  final String? expertNote;

  bool get hasDiagnosis => diagnosis != null;

  factory ReviewRequest.fromJson(Map<String, dynamic> json) {
    final Object? rawDiagnosis = json['diagnosis'];
    return ReviewRequest(
      id: json['id'] as String? ?? '',
      farmerId: json['farmerId'] as String? ?? '',
      farmerName: json['farmerName'] as String? ?? '',
      crop: json['crop'] as String? ?? '',
      region: json['region'] as String? ?? '',
      symptoms: json['symptoms'] as String? ?? '',
      status: json['status'] as String? ?? RequestStatus.pending,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      imagePath: json['imagePath'] as String?,
      diagnosis: rawDiagnosis is Map
          ? Diagnosis.fromJson(Map<String, dynamic>.from(rawDiagnosis))
          : null,
      expertNote: json['expertNote'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'farmerId': farmerId,
        'farmerName': farmerName,
        'crop': crop,
        'region': region,
        'symptoms': symptoms,
        'status': status,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'imagePath': imagePath,
        'diagnosis': diagnosis?.toJson(),
        'expertNote': expertNote,
      };

  ReviewRequest copyWith({
    String? status,
    Diagnosis? diagnosis,
    String? expertNote,
    DateTime? updatedAt,
  }) {
    return ReviewRequest(
      id: id,
      farmerId: farmerId,
      farmerName: farmerName,
      crop: crop,
      region: region,
      symptoms: symptoms,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      imagePath: imagePath,
      diagnosis: diagnosis ?? this.diagnosis,
      expertNote: expertNote ?? this.expertNote,
    );
  }
}
