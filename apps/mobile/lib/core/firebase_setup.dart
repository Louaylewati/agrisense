import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Starts Firebase when the project has been configured with FlutterFire.
///
/// The repository ships a placeholder `firebase_options.dart`; with it the app
/// still starts, without sign-in or push notifications.
class FirebaseSetup {
  const FirebaseSetup._();

  static bool _ready = false;

  /// Firebase was initialised and its services can be used.
  static bool get ready => _ready;

  /// False with the placeholder file, and on platforms `flutterfire configure`
  /// was not run for (the generated options throw there, e.g. on web).
  static bool get configured {
    try {
      return !DefaultFirebaseOptions.currentPlatform.apiKey.startsWith('REPLACE_WITH');
    } on UnsupportedError {
      return false;
    }
  }

  static Future<bool> initialize() async {
    if (_ready) return true;
    if (!configured) {
      debugPrint('Firebase is not configured: run `flutterfire configure` (see README).');
      return false;
    }
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      _ready = true;
    } catch (error) {
      debugPrint('Firebase failed to start: $error');
    }
    return _ready;
  }
}
