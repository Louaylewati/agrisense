import 'dart:io';

import 'package:agrisense/models/chat_message.dart';
import 'package:agrisense/models/diagnosis.dart';
import 'package:agrisense/models/review_request.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/local_store.dart';
import 'package:agrisense/services/review_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Diagnosis _diagnosis(String predictedClass, double confidence) {
  return Diagnosis(
    predictedClass: predictedClass,
    confidence: confidence,
    scores: <String, double>{predictedClass: confidence},
    advisory: Diagnosis.advisoryFor(predictedClass),
    createdAt: DateTime.now(),
    modelVersion: 'test-model',
    inferenceMs: 10,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File image;
  late LocalStore store;
  late AuthController auth;
  late bool shouldFail;
  late Diagnosis nextDiagnosis;
  late ReviewController reviews;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = Directory.systemTemp.createTempSync('agrisense-test-');
    image = File('${tempDir.path}/leaf.jpg')..writeAsBytesSync(<int>[1, 2, 3]);

    store = LocalStore();
    await store.init();
    auth = AuthController(store);
    await auth.signup(
      fullName: 'Test Farmer',
      email: 'test@example.com',
      phone: '+212 600 000 000',
      region: 'Souss-Massa',
      password: 'secret123',
    );

    shouldFail = false;
    nextDiagnosis = _diagnosis('Rust', 0.91);
    reviews = ReviewController(
      store,
      auth,
      predictor: (File file) async {
        if (shouldFail) throw const SocketException('offline');
        return nextDiagnosis;
      },
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('creates a diagnosed request when the AI service responds', () async {
    final ReviewRequest? request = await reviews.createRequest(
      crop: 'Tomato',
      region: 'Souss-Massa',
      symptoms: 'Orange spots',
      imagePath: image.path,
    );

    expect(request, isNotNull);
    expect(request!.status, RequestStatus.diagnosed);
    expect(request.diagnosis?.predictedClass, 'Rust');
    expect(reviews.notice, isNull);
    expect(reviews.total, 1);
    expect(reviews.diagnosedCount, 1);
    expect(reviews.pendingCount, 0);
    expect(reviews.findById(request.id)?.hasDiagnosis, isTrue);
  });

  test('queues a pending request with a notice when the AI service fails',
      () async {
    shouldFail = true;

    final ReviewRequest? request = await reviews.createRequest(
      crop: 'Potato',
      region: 'Fès-Meknès',
      symptoms: '',
      imagePath: image.path,
    );

    expect(request, isNotNull);
    expect(request!.status, RequestStatus.pending);
    expect(request.diagnosis, isNull);
    expect(reviews.notice, contains('queued for expert review'));
    expect(reviews.pendingCount, 1);
    expect(reviews.lastSyncAttempt, isNotNull);
  });

  test('retryDiagnosis attaches a diagnosis to a pending request', () async {
    shouldFail = true;
    final ReviewRequest pending = (await reviews.createRequest(
      crop: 'Maize',
      region: 'Oriental',
      symptoms: 'Yellowing',
      imagePath: image.path,
    ))!;

    shouldFail = false;
    final bool ok = await reviews.retryDiagnosis(pending.id);

    expect(ok, isTrue);
    final ReviewRequest updated = reviews.findById(pending.id)!;
    expect(updated.status, RequestStatus.diagnosed);
    expect(updated.diagnosis?.predictedClass, 'Rust');
    expect(reviews.isRetrying(pending.id), isFalse);
    expect(reviews.pendingCount, 0);
  });

  test('retryDiagnosis keeps the request pending on failure', () async {
    shouldFail = true;
    final ReviewRequest pending = (await reviews.createRequest(
      crop: 'Pepper',
      region: 'Marrakech-Safi',
      symptoms: '',
      imagePath: image.path,
    ))!;

    final bool ok = await reviews.retryDiagnosis(pending.id);

    expect(ok, isFalse);
    final ReviewRequest unchanged = reviews.findById(pending.id)!;
    expect(unchanged.status, RequestStatus.pending);
    expect(unchanged.diagnosis, isNull);
    expect(reviews.isRetrying(pending.id), isFalse);
  });

  test('retryDiagnosis ignores requests without an image or already diagnosed',
      () async {
    final ReviewRequest diagnosed = (await reviews.createRequest(
      crop: 'Tomato',
      region: 'Souss-Massa',
      symptoms: '',
      imagePath: image.path,
    ))!;

    expect(await reviews.retryDiagnosis(diagnosed.id), isFalse);
    expect(await reviews.retryDiagnosis('missing'), isFalse);
  });

  test('syncPendingDiagnoses processes queued requests once the AI is back',
      () async {
    shouldFail = true;
    await reviews.createRequest(
      crop: 'Tomato',
      region: 'Souss-Massa',
      symptoms: '',
      imagePath: image.path,
    );
    expect(reviews.pendingCount, 1);

    shouldFail = false;
    await reviews.syncPendingDiagnoses(force: true);

    expect(reviews.pendingCount, 0);
    expect(reviews.diagnosedCount, 1);
    expect(reviews.requests.first.diagnosis?.predictedClass, 'Rust');
  });

  test('chat messages are persisted per thread and sorted by time', () async {
    final ChatMessage first =
        await reviews.addMessage('general_u_1', text: 'Hello', isExpert: false);
    final ChatMessage reply = await reviews.addMessage(
      'general_u_1',
      text: 'Hi, how can I help?',
      isExpert: true,
    );
    await reviews.addMessage('general_u_2', text: 'Other user', isExpert: false);

    final List<ChatMessage> thread = reviews.messagesFor('general_u_1');

    expect(thread, hasLength(2));
    expect(thread.first.id, first.id);
    expect(thread.last.id, reply.id);
    expect(thread.last.isExpert, isTrue);
    expect(thread.last.senderName, 'AgriSense Expert');
    expect(reviews.messagesFor('general_u_2'), hasLength(1));
  });

  test('load isolates requests by farmer account', () async {
    await reviews.createRequest(
      crop: 'Tomato',
      region: 'Souss-Massa',
      symptoms: '',
      imagePath: image.path,
    );
    expect(reviews.total, 1);

    await auth.logout();
    await auth.signup(
      fullName: 'Second Farmer',
      email: 'second@example.com',
      phone: '',
      region: 'Oriental',
      password: 'secret123',
    );
    await reviews.load();

    expect(reviews.total, 0);
  });
}
