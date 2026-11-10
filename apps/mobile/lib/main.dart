import 'package:flutter/material.dart';

import 'app.dart';
import 'services/auth_controller.dart';
import 'services/local_store.dart';
import 'services/review_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final LocalStore store = LocalStore();
  await store.init();

  final AuthController auth = AuthController(store);
  final ReviewController reviews = ReviewController(store, auth);

  runApp(AgriSenseApp(auth: auth, reviews: reviews));
}
