import 'package:flutter/material.dart';

import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/review/request_detail_screen.dart';
import '../screens/review/request_review_screen.dart';
import '../screens/settings/settings_screen.dart';

/// Named routes of the app's root navigator.
///
/// Each tab of the signed-in shell also has its own nested navigator, where
/// [requestDetail] opens inside the tab (see `HomeShell`).
class Routes {
  const Routes._();

  static const String signup = '/signup';
  static const String forgotPassword = '/forgot-password';
  static const String newRequest = '/requests/new';
  static const String requestDetail = '/requests/detail';
  static const String chat = '/chat';
  static const String settings = '/settings';
}

/// Arguments of [Routes.requestDetail].
class RequestDetailArgs {
  const RequestDetailArgs(this.submissionId, {this.isNew = false});

  final int submissionId;

  /// Just submitted: the screen confirms it and waits for the diagnosis.
  final bool isNew;
}

/// Arguments of [Routes.chat].
class ChatArgs {
  const ChatArgs(this.submissionId);

  final int submissionId;
}

/// Arguments of [Routes.forgotPassword]: the email typed on the sign-in form.
class ForgotPasswordArgs {
  const ForgotPasswordArgs({this.email = ''});

  final String email;
}

/// Builds the root navigator's pages. Returns null for unknown names, which
/// lets [MaterialApp.onUnknownRoute] show a fallback.
Route<dynamic>? onGenerateAppRoute(RouteSettings settings) {
  final Object? args = settings.arguments;
  final Widget? page = switch (settings.name) {
    Routes.signup => const SignupScreen(),
    Routes.forgotPassword => ForgotPasswordScreen(
        initialEmail: args is ForgotPasswordArgs ? args.email : '',
      ),
    Routes.newRequest => const RequestReviewScreen(),
    Routes.requestDetail when args is RequestDetailArgs =>
      RequestDetailScreen(submissionId: args.submissionId, isNew: args.isNew),
    Routes.chat when args is ChatArgs => ChatScreen(submissionId: args.submissionId),
    Routes.settings => const SettingsScreen(),
    _ => null,
  };
  if (page == null) return null;
  return MaterialPageRoute<dynamic>(settings: settings, builder: (_) => page);
}
