// Renders the app's screens to PNG files for the project report.
//
// The real widgets run against an in-memory backend with sample cases and real
// leaf photos (from the training dataset), with Roboto, the Material icons and
// an Arabic-capable font loaded, at a 412x892 phone size (2x pixels).
//
//   flutter test --update-goldens tool/report_screens/report_screens_test.dart
//
// The images are written to tool/report_screens/out/; copy them to
// report_agrisense/img/screens/. Not part of `flutter test` (outside test/).
import 'dart:io';

import 'package:agrisense/app.dart';
import 'package:agrisense/core/routes.dart';
import 'package:agrisense/screens/home/home_shell.dart';
import 'package:agrisense/screens/splash_screen.dart';
import 'package:agrisense/core/theme.dart';
import 'package:agrisense/l10n/app_localizations.dart';
import 'package:agrisense/services/api_client.dart';
import 'package:agrisense/services/auth_controller.dart';
import 'package:agrisense/services/notification_service.dart';
import 'package:agrisense/services/settings_controller.dart';
import 'package:agrisense/services/submission_controller.dart';
import 'package:agrisense/services/token_store.dart';
import 'package:agrisense/widgets/authenticated_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../test/fake_backend.dart';
import '../../test/fake_identity.dart';

const Size phone = Size(412, 892);
final Key shot = UniqueKey();

/// Run with --dart-define=ARABIC_FONTS=true for the Arabic screens: the test
/// engine has no per-glyph font fallback, so the main family itself has to
/// cover Arabic. Segoe UI (from Windows) covers both scripts.
const bool arabicFonts = bool.fromEnvironment('ARABIC_FONTS');

Future<void> loadFonts() async {
  final String flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/flutter';
  final String fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final List<String> files = arabicFonts
      ? <String>['/mnt/c/Windows/Fonts/segoeui.ttf', '/mnt/c/Windows/Fonts/segoeuib.ttf']
      : <String>[
          for (final String name in <String>[
            'Roboto-Regular.ttf',
            'Roboto-Medium.ttf',
            'Roboto-Bold.ttf',
            'Roboto-Light.ttf',
            'Roboto-Black.ttf',
            'Roboto-Italic.ttf',
          ])
            '$fonts/$name',
        ];
  // The theme's text styles use Roboto; styles that only set a size or a
  // weight use the test default family, so it gets the same files.
  for (final String family in <String>['Roboto', 'FlutterTest', 'Ahem']) {
    final FontLoader loader = FontLoader(family);
    for (final String path in files) {
      loader.addFont(file(path));
    }
    await loader.load();
  }
  await (FontLoader('MaterialIcons')..addFont(file('$fonts/MaterialIcons-Regular.otf'))).load();
}

final Map<String, List<int>> photos = <String, List<int>>{
  for (final String name in <String>['rust', 'rust_spots', 'powdery', 'powdery_2', 'healthy'])
    name: File('tool/report_screens/photos/$name.jpg').readAsBytesSync(),
};

String ago(Duration d) => DateTime.now().toUtc().subtract(d).toIso8601String();

Map<String, dynamic> farmer() => <String, dynamic>{
      'id': 1,
      'username': 'amina',
      'email': 'amina.bensalah@example.com',
      'first_name': 'Amina Ben Salah',
      'role': 'farmer',
    };

const Map<String, String> advice = <String, String>{
  'Healthy':
      'No disease detected. Keep monitoring the crop and maintain regular irrigation and nutrition.',
  'Powdery':
      'Powdery mildew: remove badly infected leaves, improve air flow between plants, avoid overhead '
          'watering, and apply a sulfur- or potassium bicarbonate-based fungicide if it spreads.',
  'Rust':
      'Rust: remove and destroy infected leaves, keep foliage dry, rotate crops next season, and treat '
          'with a registered fungicide early if pustules spread.',
};

Map<String, dynamic> message(int id, int submission, String role, String body, Duration age) =>
    <String, dynamic>{
      'id': id,
      'submission': submission,
      'sender': role == 'farmer' ? 1 : 5,
      'sender_name': role == 'farmer' ? 'Amina Ben Salah' : 'Dr Karim Mansouri',
      'sender_role': role,
      'body': body,
      'created_at': ago(age),
    };

/// One case. [predicted] null means the model has not run yet.
Map<String, dynamic> caseJson({
  required int id,
  required String status,
  required String crop,
  required String region,
  required String description,
  required Duration age,
  String? predicted,
  double confidence = 0,
  Map<String, double> scores = const <String, double>{},
  String? correctedTo,
  String notes = '',
  List<Map<String, dynamic>> thread = const <Map<String, dynamic>>[],
}) {
  final bool reviewed = correctedTo != null;
  return <String, dynamic>{
    'id': id,
    'farmer': 1,
    'farmer_name': 'Amina Ben Salah',
    'crop': 1,
    'crop_name': crop,
    'region': 3,
    'region_name': '$region, Tunisia',
    'image': '$baseUrl/api/submissions/$id/image/',
    'description': description,
    'latitude': '36.456100',
    'longitude': '10.737600',
    'status': status,
    'prediction_error': '',
    'diagnosis': predicted == null
        ? null
        : <String, dynamic>{
            'id': id + 100,
            'predicted_class': predicted,
            'disease': 1,
            'confidence': confidence,
            'scores': scores,
            'advice': advice[predicted],
            'model_version': 'best_model-20261011-7b3b5f9e',
            'inference_ms': 74.3,
            'created_at': ago(age - const Duration(seconds: 20)),
            'correction': reviewed
                ? <String, dynamic>{
                    'id': id + 200,
                    'corrected_class': 2,
                    'corrected_class_name': correctedTo,
                    'confirms_prediction': correctedTo == predicted,
                    'notes': notes,
                    'agronomist': 5,
                    'agronomist_name': 'Dr Karim Mansouri',
                    'created_at': ago(age - const Duration(hours: 5)),
                  }
                : null,
          },
    'verified_label': reviewed ? correctedTo : null,
    'submitted_at': ago(age),
    'updated_at': ago(age),
    'closed_at': status == 'closed' ? ago(age - const Duration(days: 1)) : null,
    'message_count': thread.length,
    'last_message': thread.isEmpty ? null : thread.last,
  };
}

final List<Map<String, dynamic>> thread42 = <Map<String, dynamic>>[
  message(1, 42, 'farmer', 'The spots appeared after last week\'s rain. Should I treat the whole row?',
      const Duration(hours: 3, minutes: 10)),
  message(2, 42, 'agronomist',
      'Yes, it looks like leaf rust. Remove the spotted leaves first and keep the foliage dry.',
      const Duration(hours: 2, minutes: 40)),
  message(3, 42, 'farmer', 'Thank you. Which fungicide do you recommend?',
      const Duration(hours: 2, minutes: 5)),
  message(4, 42, 'agronomist',
      'A registered copper-based product, applied early in the morning. Send me a new photo in a week.',
      const Duration(minutes: 35)),
];

final List<Map<String, dynamic>> cases = <Map<String, dynamic>>[
  caseJson(
    id: 42,
    status: 'diagnosed',
    crop: 'Bean',
    region: 'Nabeul',
    description: 'Orange spots on several leaves, mostly on the lower branches.',
    age: const Duration(hours: 4),
    predicted: 'Rust',
    confidence: 0.94,
    scores: <String, double>{'Healthy': 0.02, 'Powdery': 0.04, 'Rust': 0.94},
    thread: thread42,
  ),
  caseJson(
    id: 41,
    status: 'reviewed',
    crop: 'Cucumber',
    region: 'Nabeul',
    description: 'White powder on the upper side of the leaves.',
    age: const Duration(days: 1, hours: 2),
    predicted: 'Powdery',
    confidence: 0.88,
    scores: <String, double>{'Healthy': 0.05, 'Powdery': 0.88, 'Rust': 0.07},
    correctedTo: 'Powdery',
    notes: 'Confirmed powdery mildew. Improve air flow between the rows and avoid watering from above.',
    thread: <Map<String, dynamic>>[
      message(5, 41, 'agronomist', 'Confirmed. Start the treatment this week.',
          const Duration(hours: 20)),
    ],
  ),
  caseJson(
    id: 40,
    status: 'submitted',
    crop: 'Grape',
    region: 'Bizerte',
    description: 'Small yellow dots, just noticed them this morning.',
    age: const Duration(minutes: 2),
  ),
  caseJson(
    id: 38,
    status: 'reviewed',
    crop: 'Tomato',
    region: 'Jendouba',
    description: 'Some leaves turned pale and spotted.',
    age: const Duration(days: 3),
    predicted: 'Powdery',
    confidence: 0.61,
    scores: <String, double>{'Healthy': 0.08, 'Powdery': 0.61, 'Rust': 0.31},
    correctedTo: 'Rust',
    notes: 'The pustules are rust, not powdery mildew. Remove the infected leaves and rotate next season.',
  ),
  caseJson(
    id: 35,
    status: 'closed',
    crop: 'Bean',
    region: 'Sfax',
    description: 'Checking a healthy plant for comparison.',
    age: const Duration(days: 6),
    predicted: 'Healthy',
    confidence: 0.97,
    scores: <String, double>{'Healthy': 0.97, 'Powdery': 0.02, 'Rust': 0.01},
    correctedTo: 'Healthy',
    notes: 'No disease. Keep monitoring.',
  ),
];

const Map<int, String> photoOf = <int, String>{
  42: 'rust',
  41: 'powdery',
  40: 'rust_spots',
  38: 'rust_spots',
  35: 'healthy',
};

FakeBackend sampleBackend() {
  final FakeBackend backend = FakeBackend()
    ..on('GET', '/api/auth/me/', (_) => json(farmer()))
    ..on('GET', '/api/submissions/', (_) => json(<String, dynamic>{'next': null, 'results': cases}))
    ..on('GET', '/api/crops/', (_) => json(<Object>[
          for (final (int i, String n) in <(int, String)>[
            (1, 'Bean'),
            (2, 'Cucumber'),
            (3, 'Grape'),
            (4, 'Tomato'),
            (5, 'Wheat'),
          ])
            <String, dynamic>{'id': i, 'name': n},
        ]))
    ..on('GET', '/api/regions/', (_) => json(<Object>[
          for (final (int i, String n) in <(int, String)>[
            (1, 'Bizerte'),
            (2, 'Jendouba'),
            (3, 'Nabeul'),
            (4, 'Sfax'),
          ])
            <String, dynamic>{'id': i, 'name': n, 'country': 'Tunisia'},
        ]));
  for (final Map<String, dynamic> c in cases) {
    final int id = c['id'] as int;
    backend
      ..on('GET', '/api/submissions/$id/', (_) => json(c))
      ..on('GET', '/api/submissions/$id/image/',
          (_) => http.Response.bytes(photos[photoOf[id]]!, 200,
              headers: <String, String>{'content-type': 'image/jpeg'}))
      ..on('GET', '/api/submissions/$id/messages/',
          (_) => json(id == 42 ? thread42 : (c['last_message'] == null ? <Object>[] : <Object>[c['last_message']])));
  }
  return backend;
}

class Harness {
  Harness({bool signedIn = true, Map<String, String>? settings}) {
    final ApiClient api = sampleBackend().api(
      tokens: MemoryTokenStore(signedIn ? const AuthTokens(access: 'a', refresh: 'r') : null),
    );
    auth = AuthController(api, FakeIdentityService());
    submissions = SubmissionController(api);
    this.settings = SettingsController(MemorySettingsStore(settings));
    notifications = NotificationService(api, languageCode: () => this.settings.languageCode);
    notifications.status.value = PushStatus.enabled;
  }

  late final AuthController auth;
  late final SubmissionController submissions;
  late final SettingsController settings;
  late final NotificationService notifications;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = phone * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await settings.load();
    await tester.pumpWidget(RepaintBoundary(
      key: shot,
      child: AgriSenseApp(
        auth: auth,
        submissions: submissions,
        settings: settings,
        notifications: notifications,
      ),
    ));
    await settle(tester);
  }
}

/// Lets requests, navigation and image decoding finish. Photos decode on the
/// engine's threads, so real time has to pass too.
Future<void> settle(WidgetTester tester, {int rounds = 6}) async {
  for (int i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 120));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> capture(WidgetTester tester, String name) async {
  await settle(tester);
  await expectLater(find.byKey(shot), matchesGoldenFile('out/$name.png'));
}

HomeShellState shell(WidgetTester tester) => tester.state<HomeShellState>(find.byType(HomeShell));

NavigatorState get root => AgriSenseApp.navigatorKey.currentState!;

/// A widget test that draws real shadows. Flutter tests disable shadows by
/// default and check the flag is back on before tear-down, so the body
/// restores it itself.
/// Arabic tests run only in the Arabic font mode, the others only outside it.
void shotTest(String name, Future<void> Function(WidgetTester) body, {bool arabic = false}) {
  testWidgets(skip: arabic != arabicFonts, name, (WidgetTester tester) async {
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = true;
    }
  });
}

void main() {
  setUpAll(loadFonts);
  setUp(() {
    AuthenticatedImage.clearCache();
  });

  shotTest('splash', (WidgetTester tester) async {
    tester.view.physicalSize = phone * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(
      key: shot,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildLightTheme(),
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: SettingsController.supportedLocales,
        home: const SplashScreen(),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 900));
    await capture(tester, 'mobile_splash');
    await tester.pumpWidget(const SizedBox());
  });

  shotTest('signed out: sign-in, sign-up, password reset', (WidgetTester tester) async {
    final Harness app = Harness(signedIn: false);
    await app.pump(tester);
    await capture(tester, 'mobile_login');

    root.pushNamed(Routes.signup);
    await capture(tester, 'mobile_signup');

    // The form explains each problem under its field.
    final Finder fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'A');
    await tester.enterText(fields.at(1), 'amina@');
    await tester.enterText(fields.at(2), 'short');
    await tester.enterText(fields.at(3), 'other');
    final AppLocalizations l = lookupAppLocalizations(const Locale('en'));
    await tester.ensureVisible(find.text(l.createAccount));
    await tester.tap(find.text(l.createAccount));
    await tester.pump();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
    await capture(tester, 'mobile_signup_validation');

    root.pop();
    await settle(tester);
    root.pushNamed(Routes.forgotPassword, arguments: const ForgotPasswordArgs(email: 'amina.bensalah@example.com'));
    await capture(tester, 'mobile_forgot_password');
    await tester.pumpWidget(const SizedBox());
  });

  shotTest('signed in: every tab and page', (WidgetTester tester) async {
    final Harness app = Harness();
    await app.pump(tester);
    await capture(tester, 'mobile_dashboard');

    shell(tester).openDrawer();
    await capture(tester, 'mobile_drawer');
    Navigator.of(tester.element(find.byType(Drawer))).pop();
    await settle(tester);

    // A case opened from the dashboard stays in the tab, under the bottom bar.
    await tester.tap(find.textContaining('#42 ·'));
    await settle(tester, rounds: 10);
    await capture(tester, 'mobile_detail_diagnosed');
    shell(tester).selectTab(HomeShell.dashboardTab);
    await settle(tester);

    root.pushNamed(Routes.requestDetail, arguments: const RequestDetailArgs(38));
    await settle(tester, rounds: 10);
    await capture(tester, 'mobile_detail_reviewed');
    root.pop();

    root.pushNamed(Routes.requestDetail, arguments: const RequestDetailArgs(40, isNew: true));
    await settle(tester, rounds: 10);
    await capture(tester, 'mobile_detail_analysing');
    root.pop();
    await settle(tester);

    root.pushNamed(Routes.newRequest);
    await settle(tester, rounds: 8);
    await capture(tester, 'mobile_new_request');
    root.pop();
    await settle(tester);

    shell(tester).selectTab(HomeShell.historyTab);
    await capture(tester, 'mobile_history');

    shell(tester).selectTab(HomeShell.chatsTab);
    await capture(tester, 'mobile_conversations');

    shell(tester).openChat(42);
    await settle(tester, rounds: 10);
    await capture(tester, 'mobile_chat');
    root.pop();
    await settle(tester);

    shell(tester).selectTab(HomeShell.profileTab);
    await capture(tester, 'mobile_profile');

    shell(tester).openSettings();
    await capture(tester, 'mobile_settings');
    root.pop();
    await settle(tester);

    root.pushNamed('/does-not-exist');
    await capture(tester, 'mobile_not_found');
    await tester.pumpWidget(const SizedBox());
  });

  shotTest('dark theme', (WidgetTester tester) async {
    final Harness app = Harness(settings: <String, String>{'agrisense.theme': 'dark'});
    await app.pump(tester);
    await capture(tester, 'mobile_dashboard_dark');
    shell(tester).openSettings();
    await capture(tester, 'mobile_settings_dark');
    await tester.pumpWidget(const SizedBox());
  });

  shotTest('Arabic, right to left', (WidgetTester tester) async {
    final Harness app = Harness(settings: <String, String>{'agrisense.locale': 'ar'});
    await app.pump(tester);
    await capture(tester, 'mobile_dashboard_ar');
    shell(tester).selectTab(HomeShell.chatsTab);
    await capture(tester, 'mobile_conversations_ar');
    await tester.pumpWidget(const SizedBox());
  }, arabic: true);

  shotTest('French', (WidgetTester tester) async {
    final Harness app = Harness(settings: <String, String>{'agrisense.locale': 'fr'}, signedIn: false);
    await app.pump(tester);
    await capture(tester, 'mobile_login_fr');
    await tester.pumpWidget(const SizedBox());
  });
}
