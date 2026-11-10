import 'dart:convert';

import 'package:agrisense/app.dart';
import 'package:agrisense/core/theme.dart';
import 'package:agrisense/models/submission.dart';
import 'package:agrisense/screens/auth/signup_screen.dart';
import 'package:agrisense/screens/chat/chat_screen.dart';
import 'package:agrisense/screens/review/history_screen.dart';
import 'package:agrisense/screens/review/request_detail_screen.dart';
import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:agrisense/widgets/authenticated_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'fake_backend.dart';

/// A backend with a signed-in farmer, photos, and an empty submission list.
FakeBackend signedInBackend() => FakeBackend()
  ..on('GET', '/api/auth/me/', (_) => json(userJson()))
  ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{'next': null, 'results': <Object>[]}))
  ..on('GET', '/api/submissions/7/image/', (_) => http.Response.bytes(tinyPng, 200));

/// Signs in, then shows [screen] inside the app's providers and theme.
Future<(AuthController, SubmissionController)> pumpScreen(
  WidgetTester tester,
  FakeBackend backend,
  Widget screen,
) async {
  useTallPhone(tester);
  final ApiClient api = backend.api(tokens: MemoryTokenStore(const AuthTokens(access: 'a', refresh: 'r')));
  final AuthController auth = AuthController(api);
  final SubmissionController submissions = SubmissionController(api);
  await auth.restoreSession();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<SubmissionController>.value(value: submissions),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: screen),
    ),
  );
  return (auth, submissions);
}

/// A 400x1600 phone, so detail screens build their whole list without scrolling.
void useTallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Unmounts the tree so screens cancel their polling timers before the test ends.
Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

void main() {
  setUp(AuthenticatedImage.clearCache);

  testWidgets('signing in with wrong credentials shows the server message, then succeeds', (WidgetTester tester) async {
    bool acceptPassword = false;
    final FakeBackend backend = signedInBackend()
      ..on('POST', '/api/auth/token/', (_) => acceptPassword
          ? json(tokenResponse())
          : json(<String, String>{'detail': 'Invalid username/email or password.'}, 401));
    final ApiClient api = backend.api();
    await tester.pumpWidget(AgriSenseApp(auth: AuthController(api), submissions: SubmissionController(api)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'fieldgrower');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong-password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Invalid username/email or password.'), findsOneWidget);

    acceptPassword = true;
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Field'), findsOneWidget);
    expect(find.text('No submissions yet'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('sign-up shows server validation errors under their field', (WidgetTester tester) async {
    final FakeBackend backend = FakeBackend()
      ..on('POST', '/api/auth/token/register/', (_) => json(<String, dynamic>{
            'email': <String>['An account with this email already exists.'],
          }, 400));
    await pumpScreen(tester, backend, const SignupScreen());

    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'New Grower');
    await tester.enterText(find.widgetWithText(TextFormField, 'Username'), 'newgrower');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'grower@example.com');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password'), 'FieldNotes!2026');
    await tester.enterText(find.widgetWithText(TextFormField, 'Confirm password'), 'FieldNotes!2026');
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('An account with this email already exists.'), findsOneWidget);
    expect(backend.to('POST', '/api/auth/token/register/'), hasLength(1));
  });

  testWidgets('the detail screen waits for the model, then shows the diagnosis', (WidgetTester tester) async {
    Map<String, dynamic> current = submissionJson(status: 'submitted', diagnosed: false);
    final FakeBackend backend = signedInBackend()..on('GET', '/api/submissions/7/', (_) => json(current));
    await pumpScreen(tester, backend, const RequestDetailScreen(submissionId: 7, isNew: true));
    await tester.pump();
    await tester.pump();

    expect(find.text('Analysing your photo…'), findsOneWidget);

    current = submissionJson();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();

    expect(find.text('Rust'), findsWidgets); // The headline and its class-score row.
    expect(find.text('91.0% confidence'), findsOneWidget);
    expect(find.textContaining('apply a fungicide'), findsOneWidget);
    expect(backend.to('GET', '/api/submissions/7/'), hasLength(2));
    await unmount(tester);
  });

  testWidgets('the detail screen shows the agronomist verdict and notes', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson(
            status: 'reviewed',
            verifiedLabel: 'Powdery',
            correction: <String, dynamic>{
              'corrected_class_name': 'Powdery',
              'confirms_prediction': false,
              'notes': 'White coating, not rust.',
              'agronomist_name': 'Dr Ben Ali',
              'created_at': '2026-11-10T11:00:00Z',
            },
          )));
    await pumpScreen(tester, backend, const RequestDetailScreen(submissionId: 7));
    await tester.pumpAndSettle();

    expect(find.text('Agronomist review'), findsOneWidget);
    expect(find.text('Dr Ben Ali corrected the diagnosis to Powdery.'), findsOneWidget);
    expect(find.text('White coating, not rust.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('chat shows the thread, sends a message and picks up replies', (WidgetTester tester) async {
    final List<Map<String, dynamic>> thread = <Map<String, dynamic>>[messageJson(1, body: 'Is it rust?')];
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/messages/', (http.Request r) {
        final int after = int.tryParse(r.url.queryParameters['after'] ?? '') ?? 0;
        return json(thread.where((Map<String, dynamic> m) => (m['id'] as int) > after).toList());
      })
      ..on('POST', '/api/submissions/7/messages/', (http.Request r) {
        final Map<String, dynamic> message =
            messageJson(thread.length + 1, body: jsonDecode(r.body)['body'] as String);
        thread.add(message);
        return json(message, 201);
      });
    final Submission submission = Submission.fromJson(submissionJson());
    await pumpScreen(tester, backend, ChatScreen(submission: submission));
    await tester.pump();
    await tester.pump();

    expect(find.text('Is it rust?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Photo attached above.');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    expect(find.text('Photo attached above.'), findsOneWidget);

    thread.add(messageJson(3, sender: 5, role: 'agronomist', body: 'Yes, leaf rust.'));
    await tester.pump(ChatScreen.pollInterval);
    await tester.pump();
    expect(find.text('Yes, leaf rust.'), findsOneWidget);
    expect(find.textContaining('Dr Ben Ali · Agronomist'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('closed cases show a read-only chat', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/messages/', (_) => json(<Object>[messageJson(1)]));
    await pumpScreen(tester, backend, ChatScreen(submission: Submission.fromJson(submissionJson(status: 'closed'))));
    await tester.pump();
    await tester.pump();

    expect(find.text('This case is closed, so the conversation is read-only.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await unmount(tester);
  });

  testWidgets('history filters submissions by status', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{
            'next': null,
            'results': <Object>[
              submissionJson(id: 7),
              submissionJson(id: 8, status: 'reviewed', verifiedLabel: 'Rust'),
            ],
          }))
      ..on('GET', '/api/submissions/8/image/', (_) => http.Response.bytes(tinyPng, 200));
    final (_, SubmissionController submissions) =
        await pumpScreen(tester, backend, const Scaffold(body: HistoryScreen()));
    await submissions.load();
    await tester.pumpAndSettle();

    expect(find.textContaining('#7 ·'), findsOneWidget);
    expect(find.textContaining('#8 ·'), findsOneWidget);

    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Reviewed'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Reviewed'));
    await tester.pumpAndSettle();

    expect(find.textContaining('#7 ·'), findsNothing);
    expect(find.textContaining('#8 ·'), findsOneWidget);
    expect(find.text('Verified by an agronomist: Rust'), findsOneWidget);
  });
}
