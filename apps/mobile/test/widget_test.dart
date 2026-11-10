import 'dart:convert';
import 'dart:io';

import 'package:agrisense/app.dart';
import 'package:agrisense/core/theme.dart';
import 'package:agrisense/core/validators.dart';
import 'package:agrisense/models/app_user.dart';
import 'package:agrisense/models/diagnosis.dart';
import 'package:agrisense/models/review_request.dart';
import 'package:agrisense/screens/review/history_screen.dart';
import 'package:agrisense/screens/review/request_detail_screen.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/local_store.dart';
import 'package:agrisense/services/review_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A valid 1x1 PNG so `Image.file` can decode the test photo.
const String _tinyPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

ReviewRequest _request({
  required String id,
  required String farmerId,
  required String crop,
  required String status,
  String? imagePath,
  Diagnosis? diagnosis,
}) {
  return ReviewRequest(
    id: id,
    farmerId: farmerId,
    farmerName: 'Test Farmer',
    crop: crop,
    region: 'Souss-Massa',
    symptoms: '',
    status: status,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    imagePath: imagePath,
    diagnosis: diagnosis,
  );
}

Widget _provide(
  AuthController auth,
  ReviewController reviews,
  Widget child,
) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthController>.value(value: auth),
      ChangeNotifierProvider<ReviewController>.value(value: reviews),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      home: child,
    ),
  );
}

/// Seeds a signed-in farmer without going through `AuthController.signup`,
/// whose simulated delay would stall the widget-test fake clock.
Future<AppUser> _seedSignedInUser(
  LocalStore store,
  AuthController auth, {
  String email = 'test@example.com',
}) async {
  final AppUser user = AppUser(
    id: 'u_test',
    fullName: 'Test Farmer',
    email: email,
    phone: '',
    region: 'Souss-Massa',
    role: 'farmer',
    createdAt: DateTime(2026, 1, 1),
  );
  await store.writeList('agrisense.users', <Map<String, dynamic>>[
    <String, dynamic>{
      ...user.toJson(),
      'passwordHash': 'not-used-in-widget-tests',
      'salt': 'salt',
    },
  ]);
  await store.writeString('agrisense.session', user.id);
  await auth.restoreSession();
  return user;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('validators', () {
    test('accepts a well-formed email', () {
      expect(validateEmail('farmer@example.com'), isNull);
    });

    test('rejects a malformed email', () {
      expect(validateEmail('farmer@'), isNotNull);
      expect(validateEmail(''), isNotNull);
    });

    test('requires a password of at least six characters', () {
      expect(validatePassword('123'), isNotNull);
      expect(validatePassword('123456'), isNull);
    });
  });

  testWidgets('shows the sign-in screen when no session exists',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final ReviewController reviews = ReviewController(store, auth);

    await tester.pumpWidget(AgriSenseApp(auth: auth, reviews: reviews));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Try the demo account'), findsOneWidget);
  });

  testWidgets('demo sign-in opens the dashboard', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final ReviewController reviews = ReviewController(store, auth);

    await tester.pumpWidget(AgriSenseApp(auth: auth, reviews: reviews));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Try the demo account'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hello,'), findsOneWidget);
    expect(find.text('Check a sick crop'), findsOneWidget);
  });

  testWidgets('history filters requests by status', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final AppUser user = await _seedSignedInUser(
      store,
      auth,
      email: 'history@example.com',
    );

    final Diagnosis diagnosis = Diagnosis(
      predictedClass: 'Rust',
      confidence: 0.9,
      scores: <String, double>{'Rust': 0.9},
      advisory: Diagnosis.advisoryFor('Rust'),
      createdAt: DateTime(2026, 1, 1),
    );
    await store.writeList('agrisense.requests', <Map<String, dynamic>>[
      _request(
        id: 'r_pending',
        farmerId: user.id,
        crop: 'Tomato',
        status: RequestStatus.pending,
      ).toJson(),
      _request(
        id: 'r_diagnosed',
        farmerId: user.id,
        crop: 'Potato',
        status: RequestStatus.diagnosed,
        diagnosis: diagnosis,
      ).toJson(),
    ]);

    final ReviewController reviews = ReviewController(store, auth);
    await reviews.load();

    await tester.pumpWidget(
      _provide(auth, reviews, const Scaffold(body: HistoryScreen())),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Tomato'), findsOneWidget);
    expect(find.textContaining('Potato'), findsOneWidget);

    await tester.tap(find.text('Pending'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tomato'), findsOneWidget);
    expect(find.textContaining('Potato'), findsNothing);

    await tester.tap(find.text('Diagnosed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tomato'), findsNothing);
    expect(find.textContaining('Potato'), findsOneWidget);
  });

  testWidgets('pending detail offers retry and shows the new diagnosis',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(<String, Object>{});
    final Directory tempDir = Directory.systemTemp.createTempSync('agrisense-w-');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final File image = File('${tempDir.path}/leaf.png')
      ..writeAsBytesSync(base64Decode(_tinyPng));

    final LocalStore store = LocalStore();
    await store.init();
    final AuthController auth = AuthController(store);
    final AppUser user = await _seedSignedInUser(
      store,
      auth,
      email: 'retry@example.com',
    );

    await store.writeList('agrisense.requests', <Map<String, dynamic>>[
      _request(
        id: 'r_retry',
        farmerId: user.id,
        crop: 'Tomato',
        status: RequestStatus.pending,
        imagePath: image.path,
      ).toJson(),
    ]);

    final ReviewController reviews = ReviewController(
      store,
      auth,
      predictor: (File file) async => Diagnosis(
        predictedClass: 'Powdery',
        confidence: 0.87,
        scores: <String, double>{'Powdery': 0.87},
        advisory: Diagnosis.advisoryFor('Powdery'),
        createdAt: DateTime(2026, 1, 1),
      ),
    );
    await reviews.load();

    await tester.pumpWidget(
      _provide(
        auth,
        reviews,
        const RequestDetailScreen(requestId: 'r_retry', isNew: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Queued for expert review'), findsOneWidget);
    expect(find.text('Retry AI analysis'), findsOneWidget);

    await tester.tap(find.text('Retry AI analysis'));
    await tester.pumpAndSettle();

    expect(find.text('AI diagnosis'), findsOneWidget);
    expect(find.text('Powdery'), findsOneWidget);
    expect(find.text('87.0% confidence'), findsOneWidget);
    expect(find.textContaining('Diagnosis ready'), findsOneWidget);
    expect(find.text('Queued for expert review'), findsNothing);
    expect(reviews.findById('r_retry')?.status, RequestStatus.diagnosed);
  });
}
