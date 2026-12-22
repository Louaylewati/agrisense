import 'dart:convert';

import 'package:agrisense/app.dart';
import 'package:agrisense/core/routes.dart';
import 'package:agrisense/core/theme.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:agrisense/screens/auth/signup_screen.dart';
import 'package:agrisense/screens/chat/chat_screen.dart';
import 'package:agrisense/screens/chat/conversations_screen.dart';
import 'package:agrisense/screens/review/history_screen.dart';
import 'package:agrisense/screens/review/request_detail_screen.dart';
import 'package:agrisense/screens/settings/settings_screen.dart';
import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/identity_service.dart';
import 'package:agrisense/services/notification_service.dart';
import 'package:agrisense/services/settings_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:agrisense/widgets/authenticated_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import 'fake_backend.dart';
import 'fake_identity.dart';

final AppLocalizations en = lookupAppLocalizations(const Locale('en'));

/// A backend with a signed-in farmer, photos, and an empty submission list.
FakeBackend signedInBackend() => FakeBackend()
  ..on('GET', '/api/auth/me/', (_) => json(userJson()))
  ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{'next': null, 'results': <Object>[]}))
  ..on('GET', '/api/submissions/7/image/', (_) => http.Response.bytes(tinyPng, 200))
  ..on('GET', '/api/submissions/8/image/', (_) => http.Response.bytes(tinyPng, 200));

/// Everything the app needs, wired to [backend].
class TestApp {
  TestApp(FakeBackend backend, {bool signedIn = true, FakeIdentityService? identity, this.store})
      : api = backend.api(
          tokens: MemoryTokenStore(signedIn ? const AuthTokens(access: 'a', refresh: 'r') : null),
        ) {
    this.identity = identity ?? FakeIdentityService();
    auth = AuthController(api, this.identity);
    submissions = SubmissionController(api);
    settings = SettingsController(store ?? MemorySettingsStore());
    notifications = NotificationService(api, languageCode: () => settings.languageCode);
  }

  final ApiClient api;
  final MemorySettingsStore? store;
  late final FakeIdentityService identity;
  late final AuthController auth;
  late final SubmissionController submissions;
  late final SettingsController settings;
  late final NotificationService notifications;

  /// The whole app, as main() starts it.
  Future<void> pumpApp(WidgetTester tester) async {
    useTallPhone(tester);
    await settings.load();
    await tester.pumpWidget(AgriSenseApp(
      auth: auth,
      submissions: submissions,
      settings: settings,
      notifications: notifications,
    ));
    await settle(tester);
  }

  /// One screen inside the app's providers, theme and translations.
  Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
    useTallPhone(tester);
    await auth.restoreSession();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthController>.value(value: auth),
          ChangeNotifierProvider<SubmissionController>.value(value: submissions),
          ChangeNotifierProvider<SettingsController>.value(value: settings),
          Provider<NotificationService>.value(value: notifications),
        ],
        child: Consumer<SettingsController>(
          builder: (BuildContext context, SettingsController settings, _) => MaterialApp(
            navigatorKey: AgriSenseApp.navigatorKey,
            theme: buildLightTheme(),
            darkTheme: buildDarkTheme(),
            themeMode: settings.themeMode,
            locale: settings.locale ?? const Locale('en'),
            supportedLocales: SettingsController.supportedLocales,
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            onGenerateRoute: onGenerateAppRoute,
            home: screen,
          ),
        ),
      ),
    );
  }
}

/// A 400x1600 phone, so detail screens build their whole list without scrolling.
void useTallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Lets navigation and form animations finish. The Lottie leaf loops forever,
/// so pumpAndSettle would never return on screens that show it.
Future<void> settle(WidgetTester tester) async {
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Unmounts the tree so screens cancel their polling timers before the test ends.
Future<void> unmount(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Future<void> openDrawerItem(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(en.openMenu).first);
  await settle(tester);
  await tester.tap(find.descendant(of: find.byType(Drawer), matching: find.text(label)));
  await settle(tester);
}

void main() {
  setUp(AuthenticatedImage.clearCache);

  testWidgets('a wrong password shows a clear error, then sign-in succeeds', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('POST', '/api/auth/token/firebase/', (_) => json(tokenResponse()));
    final TestApp app = TestApp(backend, signedIn: false);
    await app.pumpApp(tester);

    // The form checks the fields before anything is sent.
    await tester.tap(find.text(en.signIn));
    await settle(tester);
    expect(find.text(en.validationEmailRequired), findsOneWidget);
    expect(find.text(en.validationPasswordRequired), findsOneWidget);
    expect(app.identity.calls, isEmpty);

    await tester.enterText(find.byType(TextFormField).at(0), 'grower@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'wrong-password');
    app.identity.failNext = const IdentityException(IdentityError.invalidCredentials);
    await tester.tap(find.text(en.signIn));
    await settle(tester);
    expect(find.text(en.authErrorInvalidCredentials), findsOneWidget);

    await tester.tap(find.text(en.signIn));
    await settle(tester);
    expect(find.text(en.helloName('Field')), findsOneWidget);
    expect(find.text(en.noSubmissionsTitle), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('sign-up explains every invalid field before calling Firebase', (WidgetTester tester) async {
    final TestApp app = TestApp(FakeBackend(), signedIn: false);
    await app.pumpScreen(tester, const SignupScreen());
    await settle(tester);

    await tester.enterText(find.widgetWithText(TextFormField, en.emailLabel), 'grower@');
    await tester.enterText(find.widgetWithText(TextFormField, en.passwordLabel), 'short');
    await tester.enterText(find.widgetWithText(TextFormField, en.confirmPasswordLabel), 'other');
    await tester.ensureVisible(find.text(en.createAccount));
    await tester.tap(find.text(en.createAccount));
    await settle(tester);

    expect(find.text(en.validationNameRequired), findsOneWidget);
    expect(find.text(en.validationEmailInvalid), findsOneWidget);
    expect(find.text(en.validationPasswordShort(8)), findsOneWidget);
    expect(find.text(en.validationPasswordMismatch), findsOneWidget);
    expect(app.identity.calls, isEmpty);
  });

  testWidgets('the detail screen waits for the model, then shows the diagnosis', (WidgetTester tester) async {
    Map<String, dynamic> current = submissionJson(status: 'submitted', diagnosed: false);
    final FakeBackend backend = signedInBackend()..on('GET', '/api/submissions/7/', (_) => json(current));
    await TestApp(backend).pumpScreen(tester, const RequestDetailScreen(submissionId: 7, isNew: true));
    await tester.pump();
    await tester.pump();

    expect(find.text(en.analysingPhoto), findsOneWidget);

    current = submissionJson();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Rust'), findsWidgets); // The headline and its class-score row.
    expect(find.text(en.confidenceValue('91.0')), findsOneWidget);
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
    await TestApp(backend).pumpScreen(tester, const RequestDetailScreen(submissionId: 7));
    await settle(tester);

    expect(find.text(en.agronomistReview), findsOneWidget);
    expect(find.textContaining('Powdery'), findsWidgets);
    expect(find.text('White coating, not rust.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('chat shows the thread, sends a message and picks up replies', (WidgetTester tester) async {
    final List<Map<String, dynamic>> thread = <Map<String, dynamic>>[messageJson(1, body: 'Is it rust?')];
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson()))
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
    await TestApp(backend).pumpScreen(tester, const ChatScreen(submissionId: 7));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Is it rust?'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Photo attached above.');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Photo attached above.'), findsOneWidget);
    // The keyboard stays usable for the next message.
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).enabled, isTrue);

    thread.add(messageJson(3, sender: 5, role: 'agronomist', body: 'Yes, leaf rust.'));
    await tester.pump(ChatScreen.pollInterval);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Yes, leaf rust.'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('a chat that fails to load says so and can retry', (WidgetTester tester) async {
    bool online = false;
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson()))
      ..on('GET', '/api/submissions/7/messages/', (_) => online
          ? json(<Object>[messageJson(1, body: 'Back online')])
          : json(<String, String>{'detail': 'down'}, 503));
    await TestApp(backend).pumpScreen(tester, const ChatScreen(submissionId: 7));
    await tester.pump();
    await tester.pump();

    expect(find.text(en.chatLoadFailed), findsOneWidget);

    online = true;
    await tester.tap(find.text(en.retry));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text(en.chatLoadFailed), findsNothing);
    expect(find.text('Back online'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('closed cases show a read-only chat', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson(status: 'closed')))
      ..on('GET', '/api/submissions/7/messages/', (_) => json(<Object>[messageJson(1)]));
    await TestApp(backend).pumpScreen(tester, const ChatScreen(submissionId: 7));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text(en.chatClosed), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await unmount(tester);
  });

  testWidgets('history has one tab per status', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{
            'next': null,
            'results': <Object>[
              submissionJson(id: 7),
              submissionJson(id: 8, status: 'reviewed', verifiedLabel: 'Rust'),
            ],
          }));
    final TestApp app = TestApp(backend);
    await app.pumpScreen(tester, const HistoryScreen());
    await app.submissions.load();
    await settle(tester);

    expect(find.textContaining('#7 ·'), findsOneWidget);
    expect(find.textContaining('#8 ·'), findsOneWidget);

    final Finder reviewedTab = find.widgetWithText(Tab, '${en.statusReviewed} (1)');
    await tester.ensureVisible(reviewedTab);
    await settle(tester);
    await tester.tap(reviewedTab);
    await settle(tester);

    expect(find.textContaining('#7 ·').hitTestable(), findsNothing);
    expect(find.textContaining('#8 ·').hitTestable(), findsOneWidget);
    expect(find.text(en.cardVerified('Rust')), findsOneWidget);
  });

  testWidgets('Conversations in the drawer opens the inbox, not the history', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{
            'next': null,
            'results': <Object>[
              submissionJson(id: 7, lastMessage: messageJson(2, sender: 5, role: 'agronomist', body: 'Spray at dusk.')),
            ],
          }))
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson()))
      ..on('GET', '/api/submissions/7/messages/', (_) => json(<Object>[messageJson(2, sender: 5, role: 'agronomist', body: 'Spray at dusk.')]));
    await TestApp(backend).pumpApp(tester);

    await openDrawerItem(tester, en.navConversations);

    expect(find.byType(ConversationsScreen), findsOneWidget);
    expect(find.byType(HistoryScreen), findsNothing);
    expect(find.text(en.conversationsIntro), findsOneWidget);
    expect(find.textContaining('Spray at dusk.'), findsOneWidget);

    // Tapping the conversation opens the chat itself; back returns to the inbox.
    await tester.tap(find.textContaining('Spray at dusk.'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(ChatScreen), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text(en.conversationsIntro), findsOneWidget);
    expect(find.byType(HistoryScreen), findsNothing);
    await unmount(tester);
  });

  testWidgets('a case opened from the dashboard returns to the dashboard', (WidgetTester tester) async {
    final FakeBackend backend = signedInBackend()
      ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{
            'next': null,
            'results': <Object>[submissionJson(id: 7)],
          }))
      ..on('GET', '/api/submissions/7/', (_) => json(submissionJson()));
    await TestApp(backend).pumpApp(tester);

    await tester.tap(find.textContaining('#7 ·'));
    await settle(tester);
    expect(find.byType(RequestDetailScreen), findsOneWidget);
    // The case opens inside the tab, with the bottom bar still there.
    expect(find.byType(BottomNavigationBar), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    expect(find.text(en.helloName('Field')), findsOneWidget);
    expect(find.byType(HistoryScreen), findsNothing);
    await unmount(tester);
  });

  testWidgets('settings change the theme and language at once and remember them', (WidgetTester tester) async {
    final MemorySettingsStore store = MemorySettingsStore();
    final TestApp app = TestApp(signedInBackend(), store: store);
    await app.pumpScreen(tester, const SettingsScreen());
    await settle(tester);

    await tester.tap(find.text(en.themeDark));
    await settle(tester);
    expect(Theme.of(tester.element(find.byType(SettingsScreen))).brightness, Brightness.dark);

    await tester.tap(find.text('العربية'));
    await settle(tester);
    final BuildContext context = tester.element(find.byType(SettingsScreen));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(find.text(lookupAppLocalizations(const Locale('ar')).settingsTitle), findsOneWidget);

    expect(store.values, <String, String>{'agrisense.theme': 'dark', 'agrisense.locale': 'ar'});
  });

  testWidgets('the app opens in the saved language, right-to-left for Arabic', (WidgetTester tester) async {
    final TestApp app = TestApp(
      FakeBackend(),
      signedIn: false,
      store: MemorySettingsStore(<String, String>{'agrisense.locale': 'ar', 'agrisense.theme': 'dark'}),
    );
    await app.pumpApp(tester);

    final AppLocalizations ar = lookupAppLocalizations(const Locale('ar'));
    final BuildContext context = tester.element(find.text(ar.signIn).first);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(Theme.of(context).brightness, Brightness.dark);
    await unmount(tester);
  });
}
