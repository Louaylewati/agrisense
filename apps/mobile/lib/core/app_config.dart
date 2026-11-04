/// Application-wide configuration.
///
/// Values that differ per environment are supplied at build time with
/// `--dart-define`, so the same source tree can talk to a local server, a
/// staging server or production without code changes:
///
///   flutter run --dart-define=API_BASE_URL=https://api.example.com \
///               --dart-define=ML_ENDPOINT=http://10.0.2.2:8000
class AppConfig {
  const AppConfig._();

  static const String appName = 'AgriSense';
  static const String appTagline = 'AI-powered crop health & expert advisory';
  static const String appVersion = '0.7.0';

  /// The ML inference API rejects uploads larger than 15 MB.
  static const int maxUploadBytes = 15 * 1024 * 1024;

  /// Base URL of the Django REST backend. Empty means the app runs on its
  /// local demo data layer (accounts, requests and chat are stored on device).
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Base URL of the ML inference API (`apps/ml/serve.py`).
  ///
  /// Defaults to the Android emulator alias for the host machine. On a physical
  /// device pass your computer's LAN address instead.
  static const String mlEndpoint = String.fromEnvironment(
    'ML_ENDPOINT',
    defaultValue: 'http://10.0.2.2:8000',
  );

  /// Set to `false` with `--dart-define=DEMO_REPLIES=false` to disable the
  /// locally simulated expert replies in the chat.
  static const bool demoExpertReplies = bool.fromEnvironment(
    'DEMO_REPLIES',
    defaultValue: true,
  );

  static bool get usesBackend => apiBaseUrl.isNotEmpty;
  static bool get usesMl => mlEndpoint.isNotEmpty;

  static const List<String> crops = <String>[
    'Tomato',
    'Potato',
    'Maize',
    'Pepper',
    'Other',
  ];

  static const List<String> regions = <String>[
    'Souss-Massa',
    'Rabat-Salé-Kénitra',
    'Fès-Meknès',
    'Marrakech-Safi',
    'Tanger-Tétouan-Al Hoceïma',
    'Oriental',
    'Béni Mellal-Khénifra',
    'Drâa-Tafilalet',
    'Guelmim-Oued Noun',
    'Laâyoune-Sakia El Hamra',
    'Dakhla-Oued Ed-Dahab',
    'Other',
  ];
}
