import 'package:agrisense/core/validators.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:agrisense/models/app_user.dart';
import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/submission.dart';
import 'package:agrisense/services/notification_service.dart';
import 'package:flutter/widgets.dart';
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

  test('form validators explain each problem in the chosen language', () {
    final AppLocalizations l = lookupAppLocalizations(const Locale('en'));
    final Validators en = Validators(l);
    expect(en.newPassword('short1'), l.validationPasswordShort(8));
    expect(en.newPassword('12345678'), l.validationPasswordWeak);
    expect(en.newPassword('FieldNotes2026'), isNull);
    expect(en.email('grower@'), l.validationEmailInvalid);
    expect(en.email('grower@example.com'), isNull);
    expect(en.name(' '), l.validationNameRequired);
    expect(en.confirmPassword(() => 'abc')('abd'), l.validationPasswordMismatch);
    expect(en.message(5)('   '), l.validationMessageRequired);
    expect(en.message(5)('too long'), l.validationTooLong(5));

    // The same rule speaks French and Arabic when the app does.
    final AppLocalizations fr = lookupAppLocalizations(const Locale('fr'));
    final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
    expect(Validators(fr).email(''), fr.validationEmailRequired);
    expect(Validators(ar).passwordPresent(''), ar.validationPasswordRequired);
    expect(fr.validationEmailRequired, isNot(l.validationEmailRequired));
    expect(ar.validationPasswordRequired, isNot(l.validationPasswordRequired));
  });

  test('Submission reads its conversation summary', () {
    final Submission submission = Submission.fromJson(
      submissionJson(lastMessage: messageJson(4, role: 'agronomist', body: 'Spray at dusk.')),
    );
    expect(submission.messageCount, 1);
    expect(submission.lastMessage?.body, 'Spray at dusk.');
    expect(submission.lastMessage?.isExpert, isTrue);
    expect(submission.lastActivity, submission.lastMessage?.createdAt);
    expect(Submission.fromJson(submissionJson()).lastActivity, isNotNull);
  });

  test('notification data opens the right screen', () {
    final NotificationTarget? chat = NotificationTarget.fromData(
      <String, dynamic>{'type': 'new_message', 'submission_id': '7', 'message_id': '3'},
    );
    expect(chat?.submissionId, 7);
    expect(chat?.opensChat, isTrue);
    expect(NotificationTarget.fromPayload(chat!.toPayload())?.submissionId, 7);
    expect(NotificationTarget.fromData(<String, dynamic>{'type': 'diagnosis_ready', 'submission_id': '9'})?.opensChat, isFalse);
    expect(NotificationTarget.fromData(<String, dynamic>{'type': 'x'}), isNull);
  });
}
