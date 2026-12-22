import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'app.dart';
import 'core/app_config.dart';
import 'core/firebase_setup.dart';
import 'services/api_client.dart';
import 'services/auth_controller.dart';
import 'services/identity_service.dart';
import 'services/notification_service.dart';
import 'services/settings_controller.dart';
import 'services/submission_controller.dart';
import 'services/token_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

 if (await FirebaseSetup.initialize()) {
  if (!kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
  }
}

  // Theme and language are restored before the first frame, so the app opens as it was left.
  final SettingsController settings = SettingsController(SharedPreferencesSettingsStore());
  await settings.load();

  final ApiClient api = ApiClient(baseUrl: AppConfig.apiBaseUrl, tokens: SecureTokenStore());
  final NotificationService notifications =
      NotificationService(api, languageCode: () => settings.languageCode);
  final AuthController auth = AuthController(api, FirebaseIdentityService(), hooks: notifications);
  final SubmissionController submissions = SubmissionController(api);
  await notifications.start();

  runApp(AgriSenseApp(
    auth: auth,
    submissions: submissions,
    settings: settings,
    notifications: notifications,
  ));
}
