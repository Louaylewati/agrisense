import 'package:agrisense/core/validators.dart';
import 'package:agrisense/models/app_user.dart';
import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/submission.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  test('Submission parses the API payload with its diagnosis and review', () {
    final Submission submission = Submission.fromJson(submissionJson(
      status: 'reviewed',
      verifiedLabel: 'Powdery',
      correction: <String, dynamic>{
        'corrected_class_name': 'Powdery',
        'confirms_prediction': false,
        'notes': 'White coating, not rust.',
        'agronomist_name': 'Dr Ben Ali',
        'created_at': '2026-11-10T11:00:00Z',
      },
    ));

    expect(submission.id, 7);
    expect(submission.title, 'Bean · Nabeul, Tunisia');
    expect(submission.imageUrl, '$baseUrl/api/submissions/7/image/');
    expect(submission.diagnosis?.confidence, 0.91);
    expect(submission.diagnosis?.scores['Rust'], 0.91);
    expect(submission.diagnosis?.advice, contains('fungicide'));
    expect(submission.diagnosis?.correction?.agronomistName, 'Dr Ben Ali');
    expect(submission.diagnosis?.correction?.confirmsPrediction, isFalse);
    expect(submission.label, 'Powdery');
    expect(submission.awaitingModel, isFalse);
  });

  test('a submitted photo is awaiting the model until the worker fails', () {
    final Submission waiting = Submission.fromJson(submissionJson(status: 'submitted', diagnosed: false));
    final Submission failed = Submission.fromJson(
      submissionJson(status: 'submitted', diagnosed: false, predictionError: 'No promoted model.'),
    );

    expect(waiting.awaitingModel, isTrue);
    expect(waiting.label, isNull);
    expect(failed.awaitingModel, isFalse);
    expect(failed.modelFailed, isTrue);
  });

  test('AppUser falls back to the username when the name is empty', () {
    final AppUser user = AppUser.fromJson(<String, dynamic>{...userJson(), 'first_name': ''});
    expect(user.displayName, 'fieldgrower');
    expect(user.isFarmer, isTrue);
  });

  test('ChatMessage marks agronomist and admin messages as expert', () {
    expect(ChatMessage.fromJson(messageJson(1)).isExpert, isFalse);
    expect(ChatMessage.fromJson(messageJson(2, role: 'agronomist')).isExpert, isTrue);
    expect(ChatMessage.fromJson(messageJson(3, role: 'admin')).isExpert, isTrue);
  });

  test('sign-up validators mirror the server rules', () {
    expect(validateNewPassword('short'), isNotNull);
    expect(validateNewPassword('123456789012'), 'Do not use only numbers');
    expect(validateNewPassword('FieldNotes!2026'), isNull);
    expect(validateUsername('ab'), isNotNull);
    expect(validateUsername('field grower'), isNotNull);
    expect(validateUsername('field.grower'), isNull);
    expect(validateIdentifier(' '), isNotNull);
  });
}
