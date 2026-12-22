import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/app_user.dart';
import '../../services/auth_controller.dart';
import '../../services/submission_controller.dart';
import '../../widgets/shell_app_bar.dart';
import '../home/home_shell.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final AuthController auth = context.watch<AuthController>();
    final AppUser? user = auth.user;
    final SubmissionController submissions = context.watch<SubmissionController>();

    return Scaffold(
      appBar: ShellAppBar(
        title: Text(l.navMyProfile),
        actions: <Widget>[
          IconButton(
            tooltip: l.navSettings,
            onPressed: () => HomeShell.maybeOf(context)?.openSettings(),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: user == null
          ? Center(child: Text(l.notSignedIn))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: <Widget>[
                Center(
                  child: Column(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 38,
                        backgroundColor: p.brand.withValues(alpha: 0.14),
                        child: Text(
                          user.initials,
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: p.brand,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        user.displayName,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        user.email,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: p.brand.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          l.farmerAccount,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: p.brand,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    _MiniStat(label: l.statSubmitted, value: '${submissions.total}'),
                    const SizedBox(width: 10),
                    _MiniStat(label: l.statReviewed, value: '${submissions.reviewedCount}'),
                  ],
                ),
                const SizedBox(height: 24),
                _SectionTitle(l.accountDetails),
                const SizedBox(height: 10),
                _Panel(
                  children: <Widget>[
                    _InfoRow(
                      icon: Icons.badge_outlined,
                      label: l.fullNameLabel,
                      value: user.fullName.isEmpty ? '—' : user.fullName,
                    ),
                    _InfoRow(
                      icon: Icons.person_outline_rounded,
                      label: l.username,
                      value: user.username,
                    ),
                    _InfoRow(icon: Icons.mail_outline_rounded, label: l.emailLabel, value: user.email),
                  ],
                ),
                const SizedBox(height: 26),
                _SectionTitle(l.appAndConnection),
                const SizedBox(height: 10),
                _Panel(
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(Icons.settings_outlined, size: 20),
                      title: Text(l.navSettings, style: const TextStyle(fontSize: 13.5)),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      dense: true,
                      onTap: () => HomeShell.maybeOf(context)?.openSettings(),
                    ),
                    _InfoRow(icon: Icons.dns_outlined, label: l.server, value: AppConfig.apiBaseUrl),
                    _InfoRow(
                      icon: Icons.info_outline_rounded,
                      label: l.version,
                      value: '${l.appName} ${AppConfig.appVersion}',
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () => context.read<AuthController>().logout(),
                  icon: const Icon(Icons.logout_rounded, size: 20),
                  label: Text(l.signOut),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.danger,
                    side: BorderSide(color: p.danger),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l.profileFootnote,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: p.muted, height: 1.4),
                ),
              ],
            ),
    );
  }
}

/// A rounded box listing rows separated by thin dividers.
class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    // A Material (not a coloured Container) so the rows' ink splashes show.
    return Material(
      color: p.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: p.border),
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: context.palette.ink),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: p.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: TextStyle(fontSize: 11, color: p.muted)),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: p.muted),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(fontSize: 12.5, color: p.ink)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}
