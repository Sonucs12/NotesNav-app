import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({this.theme = 'system'});

  final String theme;

  AppSettings copyWith({String? theme}) => AppSettings(theme: theme ?? this.theme);
}

class SettingsController extends ValueNotifier<AppSettings> {
  SettingsController() : super(const AppSettings());

  static const _themeKey = 'notesnav_theme';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final savedTheme = prefs.getString(_themeKey);
    if (savedTheme != null) {
      value = value.copyWith(theme: savedTheme);
    }
  }

  Future<void> setTheme(String theme) async {
    value = value.copyWith(theme: theme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme);
  }
}
