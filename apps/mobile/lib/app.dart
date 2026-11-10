import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_shell.dart';
import 'screens/splash_screen.dart';
import 'services/auth_controller.dart';
import 'services/submission_controller.dart';

/// Root widget: wires the controllers and decides which screen to show based
/// on the authentication state.
class AgriSenseApp extends StatefulWidget {
  const AgriSenseApp({
    super.key,
    required this.auth,
    required this.submissions,
  });

  final AuthController auth;
  final SubmissionController submissions;

  @override
  State<AgriSenseApp> createState() => _AgriSenseAppState();
}

class _AgriSenseAppState extends State<AgriSenseApp> {
  @override
  void initState() {
    super.initState();
    widget.auth.restoreSession();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthController>.value(value: widget.auth),
        ChangeNotifierProvider<SubmissionController>.value(value: widget.submissions),
      ],
      child: MaterialApp(
        title: 'AgriSense',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final AuthController auth = context.watch<AuthController>();

    if (auth.loading) return const SplashScreen();
    if (!auth.isAuthenticated) return const LoginScreen();

    return HomeShell(key: ValueKey<int>(auth.user!.id));
  }
}
