/// Application-wide configuration.
///
/// The server address is supplied at build time with `--dart-define`, so the
/// same source tree can talk to a local server, staging or production:
///
///   flutter run --dart-define=API_BASE_URL=https://agrisense.example.com
class AppConfig {
  const AppConfig._();

  static const String appName = 'AgriSense';
  static const String appTagline = 'AI-powered crop health & expert advisory';
  static const String appVersion = '0.8.0';

  /// Origin of the Django server (no trailing slash, no `/api`).
  ///
  /// Defaults to the Android emulator's alias for the host machine, where
  /// `npm run dev` serves Django on port 8000. On a physical device pass your
  /// computer's LAN address, and add it to Django's `ALLOWED_HOSTS`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// The backend rejects photos larger than 5 MB (business rule 5).
  static const int maxUploadBytes = 5 * 1024 * 1024;

  /// Django's password policy: at least 12 characters, not common, not numeric.
  static const int minPasswordLength = 12;
}
