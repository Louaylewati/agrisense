import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/settings_controller.dart';

/// Switches between the light and dark themes; the choice is remembered.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Brightness brightness = Theme.of(context).brightness;
    final bool dark = brightness == Brightness.dark;
    return IconButton(
      tooltip: AppLocalizations.of(context).switchTheme,
      color: color,
      onPressed: () => context.read<SettingsController>().toggleTheme(brightness),
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (Widget child, Animation<double> animation) =>
            RotationTransition(turns: animation, child: FadeTransition(opacity: animation, child: child)),
        child: Icon(
          dark ? Icons.light_mode_rounded : Icons.dark_mode_outlined,
          key: ValueKey<bool>(dark),
        ),
      ),
    );
  }
}
