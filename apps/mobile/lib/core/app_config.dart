/// Application-wide configuration.
///
/// The server address is supplied at build time with `--dart-define`, so the
/// same source tree can talk to a local server, staging or production:
///
///   flutter run --dart-define=API_BASE_URL=https://agrisense.example.com
class AppConfig {
  const AppConfig._();

  static const String appName = 'AgriSense';
  static const String appVersion = '0.9.0';

  /// Origin of the Django server (no trailing slash, no `/api`).
  ///
  /// Defaults to the Android emulator's alias for the host machine, where
  /// `npm run dev` serves Django on port 8000. With Docker Compose the API is
  /// reached through the dashboard's proxy instead: pass
  /// `--dart-define=API_BASE_URL=http://10.0.2.2:8081`. On a physical device
  /// use your computer's LAN address and add it to Django's `ALLOWED_HOSTS`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// The OAuth "Web client" ID of the Firebase project, used by Google Sign-In
  /// to obtain an ID token. Optional on Android once `flutterfire configure`
  /// has added `google-services.json` (the plugin reads it from there).
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    // Web OAuth client of the agrisense-262ea Firebase project (public, not a secret).
    defaultValue: '578400528244-9pkfv09uk64i8i4b3avkvem37i2qtdg9.apps.googleusercontent.com',
  );

  /// The backend rejects photos larger than 5 MB (business rule 5).
  static const int maxUploadBytes = 5 * 1024 * 1024;

  /// Firebase accepts 6 characters; AgriSense asks for a little more.
  static const int minPasswordLength = 8;

  /// The server's limits on free text.
  static const int maxMessageLength = 2000;
  static const int maxSymptomsLength = 5000;
}
