// End-to-end check of the app's API layer against a running Django server.
//
// Skipped unless a server is given; it creates a farmer account and a
// submission, so point it at a throwaway database, never production:
//
//   flutter test test/live_api_test.dart \
//     --dart-define=LIVE_API_URL=http://127.0.0.1:8000 \
//     --dart-define=LIVE_AGRONOMIST=agronomist \
//     --dart-define=LIVE_AGRONOMIST_PASSWORD=...
import 'dart:convert';
import 'dart:typed_data';

import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/reference.dart';
import 'package:agrisense/models/submission.dart';
import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:flutter_test/flutter_test.dart';

const String liveUrl = String.fromEnvironment('LIVE_API_URL');
const String agronomist = String.fromEnvironment('LIVE_AGRONOMIST');
const String agronomistPassword = String.fromEnvironment('LIVE_AGRONOMIST_PASSWORD');

/// A real 32x32 green PNG, so the server's image check and the model accept it.
final Uint8List leafPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAKklEQVR4nGPQ6DGiKWIYtWDUglELRi0YtWDUglEL'
  'Ri0YtWDUglELhooFAKr2mC7H3JU6AAAAAElFTkSuQmCC',
);

void main() {
  test(
    'farmer signs up, submits, gets diagnosed and reviewed, and chats with an agronomist',
    () async {
      final MemoryTokenStore farmerTokens = MemoryTokenStore();
      final ApiClient farmerApi = ApiClient(baseUrl: liveUrl, tokens: farmerTokens);
      final AuthController farmer = AuthController(farmerApi);
      final SubmissionController farmerCases = SubmissionController(farmerApi);
      final String name = 'live${DateTime.now().millisecondsSinceEpoch}';

      // Sign up and come back with the stored session.
      expect(
        await farmer.signup(
          username: name,
          fullName: 'Live Farmer',
          email: '$name@example.com',
          password: 'LiveFarm!2026x',
        ),
        isTrue,
        reason: farmer.error,
      );
      expect(farmer.user?.role, 'farmer');
      await AuthController(farmerApi).restoreSession();

      // An expired access token is refreshed transparently.
      final AuthTokens? real = await farmerTokens.read();
      await farmerApi.saveTokens(AuthTokens(access: 'expired', refresh: real!.refresh));
      expect((await farmerApi.get('/api/auth/me/') as Map<String, dynamic>)['username'], name);
      expect((await farmerTokens.read())!.refresh, isNot(real.refresh));

      // Submit a photo, then wait for the server's worker to run the model.
      await farmerCases.loadReferenceData();
      final Crop crop = farmerCases.crops.first;
      final Region? region = farmerCases.regions.isEmpty ? null : farmerCases.regions.first;
      Submission submission = await farmerCases.create(
        cropId: crop.id,
        regionId: region?.id,
        description: 'Live test',
        imageBytes: leafPng,
        filename: 'leaf.png',
      );
      expect(submission.cropName, crop.name);
      for (int i = 0; i < 60 && submission.awaitingModel; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        submission = await farmerCases.refresh(submission.id);
      }
      expect(submission.awaitingModel, isFalse, reason: 'the worker never processed the photo');
      expect(await farmerCases.imageBytes(submission.imageUrl!), isNotEmpty);
      // ignore: avoid_print
      print('Diagnosis: ${submission.diagnosis?.predictedClass ?? 'none'} '
          '(${submission.predictionError.isEmpty ? 'ok' : submission.predictionError})');

      await farmerCases.load();
      expect(farmerCases.findById(submission.id), isNotNull);

      // Farmer asks; the agronomist answers and reviews the case.
      final ChatMessage question = await farmerCases.sendMessage(submission.id, 'Is it serious?');

      final ApiClient agroApi = ApiClient(baseUrl: liveUrl, tokens: MemoryTokenStore());
      final AuthController agro = AuthController(agroApi);
      expect(await agro.login(agronomist, agronomistPassword), isTrue, reason: agro.error);
      await SubmissionController(agroApi).sendMessage(submission.id, 'Mild. Remove the spotted leaves.');
      if (submission.diagnosis != null) {
        final List<dynamic> diseases = await agroApi.get('/api/diseases/') as List<dynamic>;
        await agroApi.post('/api/submissions/${submission.id}/review/', <String, dynamic>{
          'corrected_class': (diseases.first as Map<String, dynamic>)['id'],
          'notes': 'Checked by the live test.',
        });
      }

      final List<ChatMessage> replies =
          await farmerCases.messages(submission.id, after: question.id);
      expect(replies.single.isExpert, isTrue);
      expect(replies.single.senderName, isNotEmpty);

      if (submission.diagnosis != null) {
        submission = await farmerCases.refresh(submission.id);
        expect(submission.diagnosis?.correction?.notes, 'Checked by the live test.');
        expect(submission.verifiedLabel, isNotNull);
      }

      // Signing out revokes the refresh token on the server.
      final String refresh = (await farmerTokens.read())!.refresh;
      await farmer.logout();
      await expectLater(
        ApiClient(baseUrl: liveUrl, tokens: MemoryTokenStore())
            .post('/api/auth/token/refresh/', <String, dynamic>{'refresh': refresh}, authenticated: false),
        throwsA(isA<ApiException>().having((ApiException e) => e.statusCode, 'status', 401)),
      );
    },
    skip: liveUrl.isEmpty ? 'Set --dart-define=LIVE_API_URL to run against a server' : false,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
