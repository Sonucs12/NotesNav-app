import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings {
  const AppSettings({this.theme = 'system', this.autoDownloadUpdates = false});

  final String theme;
  final bool autoDownloadUpdates;

  AppSettings copyWith({String? theme, bool? autoDownloadUpdates}) => AppSettings(
    theme: theme ?? this.theme,
    autoDownloadUpdates: autoDownloadUpdates ?? this.autoDownloadUpdates,
  );
}

class SettingsController extends ValueNotifier<AppSettings> {
  SettingsController() : super(const AppSettings());

  static const _themeKey = 'notesnav_theme';
  static const _autoDownloadKey = 'notesnav_auto_download_updates';
  static const _homeTabKey = 'notesnav_last_home_tab';
  int lastHomeTab = 0;

  Future<void>? _loading;
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    lastHomeTab = prefs.getInt(_homeTabKey) ?? 0;
    value = value.copyWith(
      theme: prefs.getString(_themeKey),
      autoDownloadUpdates: prefs.getBool(_autoDownloadKey),
    );
  }

  Future<void> setLastHomeTab(int index) async {
    await load();
    lastHomeTab = index;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_homeTabKey, index);
  }

  Future<void> setTheme(String theme) async {
    await load();
    if (value.theme == theme) return;
    value = value.copyWith(theme: theme);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme);
  }

  Future<void> setAutoDownloadUpdates(bool allowed) async {
    await load();
    if (value.autoDownloadUpdates == allowed) return;
    value = value.copyWith(autoDownloadUpdates: allowed);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoDownloadKey, allowed);
  }
}
