import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the farmer's display preferences live between launches.
abstract class SettingsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SharedPreferencesSettingsStore implements SettingsStore {
  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([Map<String, String>? values]) : values = values ?? <String, String>{};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

/// Theme and language, chosen in Settings (or with the app bar's theme
/// button) and restored when the app reopens.
class SettingsController extends ChangeNotifier {
  SettingsController(this._store);

  final SettingsStore _store;

  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('fr'), Locale('ar')];

  static const String _themeKey = 'agrisense.theme';
  static const String _localeKey = 'agrisense.locale';

  ThemeMode _themeMode = ThemeMode.system;
  Locale? _locale;

  ThemeMode get themeMode => _themeMode;

  /// Null follows the phone's language.
  Locale? get locale => _locale;

  /// The language the app is actually shown in: the chosen one, else the
  /// phone's when supported, else English.
  String get languageCode {
    if (_locale != null) return _locale!.languageCode;
    final String device = PlatformDispatcher.instance.locale.languageCode;
    return supportedLocales.any((Locale l) => l.languageCode == device) ? device : 'en';
  }

  Future<void> load() async {
    try {
      _themeMode = switch (await _store.read(_themeKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      final String? code = await _store.read(_localeKey);
      _locale = supportedLocales.where((Locale l) => l.languageCode == code).firstOrNull;
    } catch (error) {
      debugPrint('Could not read the saved settings: $error');
    }
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _store.write(_themeKey, mode == ThemeMode.system ? null : mode.name);
  }

  /// The app bar button: flips between light and dark, starting from what is
  /// on screen now (which may come from the phone's setting).
  Future<void> toggleTheme(Brightness current) =>
      setThemeMode(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);

  Future<void> setLocale(Locale? locale) async {
    if (locale?.languageCode == _locale?.languageCode) return;
    _locale = locale;
    notifyListeners();
    await _store.write(_localeKey, locale?.languageCode);
  }
}
