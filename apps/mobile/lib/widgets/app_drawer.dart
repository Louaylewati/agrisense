import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../models/app_user.dart';
import '../services/auth_controller.dart';

/// Navigation drawer of the signed-in shell. Its first four entries are the
/// same destinations as the bottom navigation bar.
class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onNewRequest,
    required this.onSettings,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onNewRequest;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final AppUser? user = context.watch<AuthController>().user;

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[AppColors.primaryDark, AppColors.primary],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    child: Text(
                      user?.initials ?? '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    user?.displayName ?? l.farmerFallback,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user?.email.isNotEmpty == true ? user!.email : l.appName,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: <Widget>[
                  _item(context, Icons.dashboard_outlined, Icons.dashboard_rounded, l.navDashboard, 0),
                  _item(context, Icons.assignment_outlined, Icons.assignment_rounded,
                      l.navRequestHistory, 1),
                  _item(context, Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded,
                      l.navConversations, 2),
                  _item(context, Icons.person_outline_rounded, Icons.person_rounded,
                      l.navMyProfile, 3),
                  const Divider(indent: 20, endIndent: 20),
                  ListTile(
                    leading: Icon(Icons.add_a_photo_outlined, color: p.brand),
                    title: Text(
                      l.navNewCheck,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      onNewRequest();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(l.navSettings, style: const TextStyle(fontSize: 14.5)),
                    onTap: () {
                      Navigator.of(context).pop();
                      onSettings();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: Text(l.navAbout, style: const TextStyle(fontSize: 14.5)),
                    onTap: () {
                      Navigator.of(context).pop();
                      showAboutDialog(
                        context: context,
                        applicationName: l.appName,
                        applicationVersion: AppConfig.appVersion,
                        applicationLegalese: l.appTagline,
                        children: <Widget>[const SizedBox(height: 12), Text(l.aboutBody)],
                      );
                    },
                  ),
                ],
              ),
            ),
            const Divider(indent: 20, endIndent: 20),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: p.danger),
              title: Text(l.signOut, style: TextStyle(color: p.danger, fontSize: 14.5)),
              onTap: () async {
                Navigator.of(context).pop();
                await context.read<AuthController>().logout();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    IconData icon,
    IconData selectedIcon,
    String label,
    int index,
  ) {
    final AppPalette p = context.palette;
    final bool selected = currentIndex == index;
    return ListTile(
      selected: selected,
      selectedTileColor: p.brand.withValues(alpha: 0.1),
      leading: Icon(selected ? selectedIcon : icon, color: selected ? p.brand : p.muted),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? p.brand : p.ink,
        ),
      ),
      onTap: () {
        Navigator.of(context).pop();
        onSelect(index);
      },
    );
  }
}
