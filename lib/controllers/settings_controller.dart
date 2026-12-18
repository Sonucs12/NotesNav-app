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
  SettingsController() : super(const AppSettings()) {
    addListener(_syncFields);
  }

  final _theme = ValueNotifier<String>('system');
  final _autoDownload = ValueNotifier<bool>(false);

  /// Narrow subscriptions: a download preference must not rebuild MaterialApp.
  ValueListenable<String> get theme => _theme;
  ValueListenable<bool> get autoDownloadUpdates => _autoDownload;

  void _syncFields() {
    _theme.value = value.theme;
    _autoDownload.value = value.autoDownloadUpdates;
  }

  @override
  void dispose() {
    removeListener(_syncFields);
    _theme.dispose();
    _autoDownload.dispose();
    super.dispose();
  }

  static const _themeKey = 'notesnav_theme';
  static const _autoDownloadKey = 'notesnav_auto_download_updates';

  Future<void>? _loading;
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    value = value.copyWith(
      theme: prefs.getString(_themeKey),
      autoDownloadUpdates: prefs.getBool(_autoDownloadKey),
    );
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
