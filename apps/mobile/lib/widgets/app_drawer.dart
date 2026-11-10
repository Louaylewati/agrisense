import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../models/app_user.dart';
import '../services/auth_controller.dart';

/// Navigation drawer shared by the signed-in shell.
class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.onNewRequest,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onNewRequest;

  @override
  Widget build(BuildContext context) {
    final AppUser? user = context.watch<AuthController>().user;

    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[AppColors.primaryDark, AppColors.primary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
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
                    user?.fullName ?? 'Farmer',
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
                    user?.region.isNotEmpty == true ? user!.region : 'AgriSense',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _item(
              context,
              icon: Icons.dashboard_outlined,
              selectedIcon: Icons.dashboard_rounded,
              label: 'Dashboard',
              index: 0,
            ),
            _item(
              context,
              icon: Icons.assignment_outlined,
              selectedIcon: Icons.assignment_rounded,
              label: 'Request history',
              index: 1,
            ),
            _item(
              context,
              icon: Icons.chat_bubble_outline_rounded,
              selectedIcon: Icons.chat_bubble_rounded,
              label: 'Chat with expert',
              index: 2,
            ),
            _item(
              context,
              icon: Icons.person_outline_rounded,
              selectedIcon: Icons.person_rounded,
              label: 'Profile',
              index: 3,
            ),
            const Divider(indent: 20, endIndent: 20),
            ListTile(
              leading: const Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
              title: const Text(
                'New sickness review',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
              ),
              onTap: () {
                Navigator.of(context).pop();
                onNewRequest();
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded, color: AppColors.muted),
              title: const Text('About AgriSense', style: TextStyle(fontSize: 14.5)),
              onTap: () {
                Navigator.of(context).pop();
                showAboutDialog(
                  context: context,
                  applicationName: AppConfig.appName,
                  applicationVersion: AppConfig.appVersion,
                  applicationLegalese: AppConfig.appTagline,
                  children: const <Widget>[
                    SizedBox(height: 12),
                    Text(
                      'AgriSense helps farmers photograph a symptomatic leaf and '
                      'receive an AI-assisted diagnosis, then connects the case to '
                      'an agronomist for confirmation and advice.',
                    ),
                  ],
                );
              },
            ),
            const Spacer(),
            const Divider(indent: 20, endIndent: 20),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
              title: const Text(
                'Sign out',
                style: TextStyle(color: AppColors.danger, fontSize: 14.5),
              ),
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
    BuildContext context, {
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required int index,
  }) {
    final bool selected = currentIndex == index;
    return ListTile(
      selected: selected,
      selectedTileColor: AppColors.primary.withValues(alpha: 0.08),
      leading: Icon(
        selected ? selectedIcon : icon,
        color: selected ? AppColors.primary : AppColors.muted,
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AppColors.primary : AppColors.ink,
        ),
      ),
      onTap: () {
        Navigator.of(context).pop();
        onSelect(index);
      },
    );
  }
}
