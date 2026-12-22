import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/routes.dart';
import 'core/theme.dart';
import 'l10n/app_localizations.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_shell.dart';
import 'screens/not_found_screen.dart';
import 'screens/splash_screen.dart';
import 'services/auth_controller.dart';
import 'services/notification_service.dart';
import 'services/settings_controller.dart';
import 'services/submission_controller.dart';

/// Root widget: provides the controllers (Provider), applies the saved theme
/// and language, and shows sign-in or the signed-in shell.
class AgriSenseApp extends StatefulWidget {
  const AgriSenseApp({
    super.key,
    required this.auth,
    required this.submissions,
    required this.settings,
    required this.notifications,
  });

  final AuthController auth;
  final SubmissionController submissions;
  final SettingsController settings;
  final NotificationService notifications;

  /// The root navigator, for pages opened from outside the widget tree
  /// (notification taps) and to clear pages when the session ends.
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  State<AgriSenseApp> createState() => _AgriSenseAppState();
}

class _AgriSenseAppState extends State<AgriSenseApp> {
  String? _language;

  @override
  void initState() {
    super.initState();
    _language = widget.settings.languageCode;
    widget.settings.addListener(_onSettingsChanged);
    widget.auth.restoreSession();
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    final String language = widget.settings.languageCode;
    if (language == _language) return;
    _language = language;
    // Push notifications follow the app's language.
    widget.notifications.languageChanged();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: widget.auth),
        ChangeNotifierProvider<SubmissionController>.value(value: widget.submissions),
        ChangeNotifierProvider<SettingsController>.value(value: widget.settings),
        Provider<NotificationService>.value(value: widget.notifications),
      ],
      child: Consumer<SettingsController>(
        builder: (BuildContext context, SettingsController settings, _) => MaterialApp(
          navigatorKey: AgriSenseApp.navigatorKey,
          onGenerateTitle: (BuildContext context) => AppLocalizations.of(context).appName,
          debugShowCheckedModeBanner: false,
          theme: buildLightTheme(),
          darkTheme: buildDarkTheme(),
          themeMode: settings.themeMode,
          // Arabic is laid out right-to-left by these delegates.
          locale: settings.locale,
          supportedLocales: SettingsController.supportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const _AuthGate(),
          onGenerateRoute: onGenerateAppRoute,
          onUnknownRoute: (RouteSettings settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const NotFoundScreen(),
          ),
        ),
      ),
    );
  }
}

class _AuthGate extends StatefulWidget {
  const _AuthGate();

  @override
  State<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<_AuthGate> {
  bool _wasSignedIn = false;

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();
    final bool signedIn = auth.isAuthenticated;

    if (_wasSignedIn != signedIn) {
      final bool signedOut = _wasSignedIn && !signedIn;
      _wasSignedIn = signedIn;
      // Signing out or an expired session must not leave a case or chat open on top.
      if (signedOut) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          AgriSenseApp.navigatorKey.currentState?.popUntil((Route<dynamic> r) => r.isFirst);
        });
      }
    }

    if (auth.loading) return const SplashScreen();
    if (!signedIn) return const LoginScreen();
    return HomeShell(key: ValueKey<int>(auth.user!.id));
  }
}
