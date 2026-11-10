import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_config.dart';
import 'services/api_client.dart';
import 'services/auth_controller.dart';
import 'services/submission_controller.dart';
import 'services/token_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final ApiClient api = ApiClient(baseUrl: AppConfig.apiBaseUrl, tokens: SecureTokenStore());
  final AuthController auth = AuthController(api);
  final SubmissionController submissions = SubmissionController(api);

  runApp(AgriSenseApp(auth: auth, submissions: submissions));
}
