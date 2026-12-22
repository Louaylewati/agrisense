import 'package:flutter/material.dart';

import 'language_menu_button.dart';
import 'theme_toggle_button.dart';

/// Language and theme buttons on the green header of the sign-in screens.
class AuthHeaderActions extends StatelessWidget {
  const AuthHeaderActions({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        LanguageMenuButton(color: Colors.white),
        ThemeToggleButton(color: Colors.white),
      ],
    );
  }
}
