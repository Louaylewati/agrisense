import 'package:agrisense/models/app_user.dart';
import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/diagnosis.dart';
import 'package:agrisense/models/review_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Diagnosis', () {
    test('maps the ML response and attaches the curated advisory', () {
      final Diagnosis diagnosis = Diagnosis.fromMl(<String, dynamic>{
        'predicted_class': 'Rust',
        'confidence': 0.93,
        'scores': <String, dynamic>{
          'Healthy': 0.02,
          'Powdery': 0.05,
          'Rust': 0.93,
        },
        'model_version': 'best_model-test',
        'inference_ms': 18.5,
      });

      expect(diagnosis.predictedClass, 'Rust');
      expect(diagnosis.confidence, 0.93);
      expect(diagnosis.scores['Rust'], 0.93);
      expect(diagnosis.advisory, Diagnosis.advisoryFor('Rust'));
      expect(diagnosis.modelVersion, 'best_model-test');
      expect(diagnosis.inferenceMs, 18.5);
    });

    test('round-trips through JSON', () {
      final Diagnosis original = Diagnosis(
        predictedClass: 'Healthy',
        confidence: 0.99,
        scores: <String, double>{'Healthy': 0.99, 'Rust': 0.01},
        advisory: Diagnosis.advisoryFor('Healthy'),
        createdAt: DateTime(2026, 1, 2, 3, 4),
        modelVersion: 'v1',
        inferenceMs: 12,
      );

      final Diagnosis restored = Diagnosis.fromJson(original.toJson());

      expect(restored.predictedClass, original.predictedClass);
      expect(restored.confidence, original.confidence);
      expect(restored.scores, original.scores);
      expect(restored.advisory, original.advisory);
      expect(restored.modelVersion, original.modelVersion);
      expect(restored.inferenceMs, original.inferenceMs);
      expect(restored.createdAt, original.createdAt);
    });
  });

  group('ReviewRequest', () {
    test('round-trips with a nested diagnosis', () {
      final DateTime created = DateTime(2026, 2, 3, 10, 30);
      final ReviewRequest original = ReviewRequest(
        id: 'r_1',
        farmerId: 'u_1',
        farmerName: 'Demo Farmer',
        crop: 'Tomato',
        region: 'Souss-Massa',
        symptoms: 'Yellow spots',
        status: RequestStatus.diagnosed,
        createdAt: created,
        updatedAt: created,
        imagePath: '/tmp/leaf.jpg',
        diagnosis: Diagnosis(
          predictedClass: 'Powdery',
          confidence: 0.88,
          scores: <String, double>{'Powdery': 0.88},
          advisory: Diagnosis.advisoryFor('Powdery'),
          createdAt: created,
        ),
        expertNote: 'Confirmed.',
      );

      final ReviewRequest restored = ReviewRequest.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.farmerId, original.farmerId);
      expect(restored.crop, original.crop);
      expect(restored.status, original.status);
      expect(restored.imagePath, original.imagePath);
      expect(restored.expertNote, original.expertNote);
      expect(restored.diagnosis?.predictedClass, 'Powdery');
      expect(restored.hasDiagnosis, isTrue);
      expect(restored.createdAt, created);
    });
  });

  group('AppUser', () {
    test('exposes initials and expert role', () {
      final AppUser farmer = AppUser(
        id: 'u_1',
        fullName: 'Amina El Idrissi',
        email: 'amina@example.com',
        phone: '+212 600 000 000',
        region: 'Rabat-Salé-Kénitra',
        role: 'farmer',
        createdAt: DateTime(2026, 1, 1),
      );

      expect(farmer.initials, 'AI');
      expect(farmer.isExpert, isFalse);
      expect(farmer.copyWith(region: 'Oriental').region, 'Oriental');
      expect(
        AppUser.fromJson(farmer.copyWith().toJson()).email,
        'amina@example.com',
      );
    });
  });

  group('ChatMessage', () {
    test('round-trips through JSON', () {
      final ChatMessage original = ChatMessage(
        id: 'm_1',
        threadId: 'r_1',
        senderId: 'u_1',
        senderName: 'Demo Farmer',
        isExpert: false,
        text: 'Hello',
        createdAt: DateTime(2026, 3, 4, 5, 6),
      );

      final ChatMessage restored = ChatMessage.fromJson(original.toJson());

      expect(restored.id, original.id);
      expect(restored.threadId, original.threadId);
      expect(restored.senderName, original.senderName);
      expect(restored.isExpert, isFalse);
      expect(restored.text, 'Hello');
      expect(restored.createdAt, original.createdAt);
    });
  });
}
