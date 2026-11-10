/// The agronomist's verdict on a diagnosis.
class Correction {
  const Correction({
    required this.correctedClassName,
    required this.confirmsPrediction,
    required this.notes,
    required this.agronomistName,
    required this.createdAt,
  });

  final String correctedClassName;
  final bool confirmsPrediction;
  final String notes;
  final String agronomistName;
  final DateTime createdAt;

  factory Correction.fromJson(Map<String, dynamic> json) {
    return Correction(
      correctedClassName: json['corrected_class_name'] as String? ?? '',
      confirmsPrediction: json['confirms_prediction'] as bool? ?? false,
      notes: json['notes'] as String? ?? '',
      agronomistName: json['agronomist_name'] as String? ?? 'An agronomist',
      createdAt: parseDate(json['created_at']),
    );
  }
}

/// The model's prediction for a submission, made on the server.
class Diagnosis {
  const Diagnosis({
    required this.predictedClass,
    required this.confidence,
    required this.scores,
    required this.advice,
    required this.createdAt,
    this.modelVersion,
    this.inferenceMs,
    this.correction,
  });

  final String predictedClass;
  final double confidence;
  final Map<String, double> scores;

  /// Treatment advice for the predicted disease, maintained by the agronomists.
  final String advice;
  final DateTime createdAt;
  final String? modelVersion;
  final double? inferenceMs;
  final Correction? correction;

  factory Diagnosis.fromJson(Map<String, dynamic> json) {
    final Map<String, double> scores = <String, double>{};
    final Object? rawScores = json['scores'];
    if (rawScores is Map) {
      rawScores.forEach((Object? key, Object? value) {
        if (value is num) scores[key.toString()] = value.toDouble();
      });
    }
    final Object? correction = json['correction'];
    return Diagnosis(
      predictedClass: json['predicted_class'] as String? ?? 'Unknown',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      scores: scores,
      advice: json['advice'] as String? ?? '',
      modelVersion: json['model_version'] as String?,
      inferenceMs: (json['inference_ms'] as num?)?.toDouble(),
      createdAt: parseDate(json['created_at']),
      correction: correction is Map ? Correction.fromJson(Map<String, dynamic>.from(correction)) : null,
    );
  }
}

DateTime parseDate(Object? value) =>
    (value is String ? DateTime.tryParse(value)?.toLocal() : null) ?? DateTime.now();
