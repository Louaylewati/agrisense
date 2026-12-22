import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../screens/home/home_shell.dart';
import 'theme_toggle_button.dart';

/// App bar of the shell's tab pages: opens the shell's drawer and always
/// offers the theme button.
class ShellAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ShellAppBar({super.key, required this.title, this.actions = const <Widget>[], this.bottom});

  final Widget title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: IconButton(
        tooltip: AppLocalizations.of(context).openMenu,
        icon: const Icon(Icons.menu_rounded),
        onPressed: () => HomeShell.maybeOf(context)?.openDrawer(),
      ),
      title: title,
      actions: <Widget>[...actions, const ThemeToggleButton(), const SizedBox(width: 4)],
      bottom: bottom,
    );
  }
}
