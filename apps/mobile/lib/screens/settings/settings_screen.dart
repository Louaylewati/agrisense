import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../services/notification_service.dart';
import '../../services/settings_controller.dart';

/// Theme and language. Both apply at once and are remembered when the app
/// is closed and reopened.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Language names are written in their own language, so anyone can find theirs.
  static const Map<String, String> _languageNames = <String, String>{
    'en': 'English',
    'fr': 'Français',
    'ar': 'العربية',
  };

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final SettingsController settings = context.watch<SettingsController>();

    return Scaffold(
      appBar: AppBar(title: Text(l.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
        children: <Widget>[
          _SectionTitle(icon: Icons.palette_outlined, text: l.appearance),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              _ThemeOption(
                mode: ThemeMode.light,
                icon: Icons.light_mode_outlined,
                label: l.themeLight,
                selected: settings.themeMode == ThemeMode.light,
              ),
              const SizedBox(width: 10),
              _ThemeOption(
                mode: ThemeMode.dark,
                icon: Icons.dark_mode_outlined,
                label: l.themeDark,
                selected: settings.themeMode == ThemeMode.dark,
              ),
              const SizedBox(width: 10),
              _ThemeOption(
                mode: ThemeMode.system,
                icon: Icons.brightness_auto_outlined,
                label: l.themeSystem,
                selected: settings.themeMode == ThemeMode.system,
              ),
            ],
          ),
          const SizedBox(height: 28),
          _SectionTitle(icon: Icons.translate_rounded, text: l.language),
          const SizedBox(height: 10),
          // A Material (not a coloured Container) so the rows' ink splashes show.
          Material(
            color: p.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: p.border),
            ),
            child: RadioGroup<String>(
              groupValue: settings.locale?.languageCode ?? '',
              onChanged: (String? code) => settings.setLocale(
                code == null || code.isEmpty ? null : Locale(code),
              ),
              child: Column(
                children: <Widget>[
                  RadioListTile<String>(value: '', title: Text(l.languageSystem)),
                  for (final MapEntry<String, String> language in _languageNames.entries) ...<Widget>[
                    const Divider(height: 1, indent: 16, endIndent: 16),
                    RadioListTile<String>(
                      value: language.key,
                      title: Text(language.value),
                      subtitle: language.key == 'ar' ? const Text('RTL') : null,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          _SectionTitle(icon: Icons.notifications_outlined, text: l.notificationsTitle),
          const SizedBox(height: 10),
          ValueListenableBuilder<PushStatus>(
            valueListenable: context.read<NotificationService>().status,
            builder: (BuildContext context, PushStatus status, _) {
              final (IconData icon, Color color, String text) = switch (status) {
                PushStatus.enabled => (Icons.notifications_active_outlined, p.success, l.notificationsOn),
                PushStatus.denied => (Icons.notifications_off_outlined, p.warning, l.notificationsOff),
                PushStatus.unavailable => (Icons.cloud_off_outlined, p.muted, l.notificationsUnavailable),
              };
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(icon, color: color),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(text, style: TextStyle(fontSize: 13, color: p.ink, height: 1.4)),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: p.brand),
        const SizedBox(width: 8),
        Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
      ],
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.mode,
    required this.icon,
    required this.label,
    required this.selected,
  });

  final ThemeMode mode;
  final IconData icon;
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: () => context.read<SettingsController>().setThemeMode(mode),
          // The selected card grows its border and tint smoothly.
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: selected ? p.brand.withValues(alpha: 0.12) : p.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? p.brand : p.border, width: selected ? 2 : 1),
            ),
            child: Column(
              children: <Widget>[
                Icon(icon, color: selected ? p.brand : p.muted),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? p.brand : p.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
