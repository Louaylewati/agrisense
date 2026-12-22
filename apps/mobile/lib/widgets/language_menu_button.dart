import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/settings_controller.dart';

/// Quick language switch for screens shown before sign-in.
class LanguageMenuButton extends StatelessWidget {
  const LanguageMenuButton({super.key, this.color});

  final Color? color;

  static const Map<String, String> _names = <String, String>{
    'en': 'English',
    'fr': 'Français',
    'ar': 'العربية',
  };

  @override
  Widget build(BuildContext context) {
    final SettingsController settings = context.watch<SettingsController>();
    return PopupMenuButton<String>(
      tooltip: AppLocalizations.of(context).language,
      icon: Icon(Icons.translate_rounded, color: color),
      initialValue: settings.languageCode,
      onSelected: (String code) => settings.setLocale(Locale(code)),
      itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
        for (final MapEntry<String, String> entry in _names.entries)
          CheckedPopupMenuItem<String>(
            value: entry.key,
            checked: settings.languageCode == entry.key,
            child: Text(entry.value),
          ),
      ],
    );
  }
}
