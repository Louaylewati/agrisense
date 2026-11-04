/// The AI diagnosis attached to a review request.
class Diagnosis {
  const Diagnosis({
    required this.predictedClass,
    required this.confidence,
    required this.scores,
    required this.advisory,
    required this.createdAt,
    this.modelVersion,
    this.inferenceMs,
  });

  final String predictedClass;
  final double confidence;
  final Map<String, double> scores;
  final String advisory;
  final DateTime createdAt;
  final String? modelVersion;
  final double? inferenceMs;

  /// Build a diagnosis from the response of the ML inference API
  /// (`apps/ml/serve.py`, contract defined in `src/infer.py`).
  factory Diagnosis.fromMl(Map<String, dynamic> json) {
    final Map<String, double> scores = <String, double>{};
    final Object? rawScores = json['scores'];
    if (rawScores is Map) {
      rawScores.forEach((Object? key, Object? value) {
        if (value is num) scores[key.toString()] = value.toDouble();
      });
    }

    final String predicted = json['predicted_class'] as String? ?? 'Unknown';
    return Diagnosis(
      predictedClass: predicted,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      scores: scores,
      advisory: advisoryFor(predicted),
      modelVersion: json['model_version'] as String?,
      inferenceMs: (json['inference_ms'] as num?)?.toDouble(),
      createdAt: DateTime.now(),
    );
  }

  factory Diagnosis.fromJson(Map<String, dynamic> json) {
    final Map<String, double> scores = <String, double>{};
    final Object? rawScores = json['scores'];
    if (rawScores is Map) {
      rawScores.forEach((Object? key, Object? value) {
        if (value is num) scores[key.toString()] = value.toDouble();
      });
    }
    return Diagnosis(
      predictedClass: json['predictedClass'] as String? ?? 'Unknown',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      scores: scores,
      advisory: json['advisory'] as String? ?? '',
      modelVersion: json['modelVersion'] as String?,
      inferenceMs: (json['inferenceMs'] as num?)?.toDouble(),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'predictedClass': predictedClass,
        'confidence': confidence,
        'scores': scores,
        'advisory': advisory,
        'modelVersion': modelVersion,
        'inferenceMs': inferenceMs,
        'createdAt': createdAt.toIso8601String(),
      };

  /// Curated, static treatment guidance (V1 is not LLM-generated).
  static String advisoryFor(String className) {
    switch (className) {
      case 'Healthy':
        return 'No disease detected. Keep monitoring your crop and maintain '
            'good field hygiene and balanced irrigation.';
      case 'Powdery':
        return 'Powdery mildew detected. Remove affected leaves, improve air '
            'circulation, and apply a suitable fungicide. Avoid overhead watering.';
      case 'Rust':
        return 'Leaf rust detected. Apply a recommended fungicide, remove heavily '
            'infected leaves, and avoid overhead irrigation to limit spread.';
      default:
        return 'An agronomist will review this case and follow up with advice.';
    }
  }
}
