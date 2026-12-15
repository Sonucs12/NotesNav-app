import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({this.theme = 'system', this.mobileDataForUpdates = false});

  final String theme;
  final bool mobileDataForUpdates;

  AppSettings copyWith({String? theme, bool? mobileDataForUpdates}) => AppSettings(
    theme: theme ?? this.theme,
    mobileDataForUpdates: mobileDataForUpdates ?? this.mobileDataForUpdates,
  );
}

class SettingsController extends ValueNotifier<AppSettings> {
  SettingsController() : super(const AppSettings());

  static const _themeKey = 'notesnav_theme';
  static const _updateDataKey = 'notesnav_update_mobile_data';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value = value.copyWith(
      theme: prefs.getString(_themeKey),
      mobileDataForUpdates: prefs.getBool(_updateDataKey),
    );
  }

  Future<void> setTheme(String theme) async {
    if (value.theme == theme) return;
    value = value.copyWith(theme: theme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme);
  }

  Future<void> setMobileDataForUpdates(bool allowed) async {
    if (value.mobileDataForUpdates == allowed) return;
    value = value.copyWith(mobileDataForUpdates: allowed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_updateDataKey, allowed);
  }
}
