import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/controllers/settings_controller.dart';
import 'package:notesnav_app/controllers/update_controller.dart';
import 'package:notesnav_app/services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late File apk;
  late SettingsController settings;
  late UpdateController updates;
  late int downloads, installs;
  late bool permission, online, cached, lookupFails, pending;
  late UpdateInfo? latest;
  late int lookups;
  late int? downloadedBuild;
  final info = UpdateInfo(99, Uri.https('github.com', '/test'), 4, null);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('notesnav-update');
    apk = await File('${dir.path}/NotesNav.apk').writeAsString('test');
    settings = SettingsController();
    downloads = installs = 0;
    permission = cached = lookupFails = pending = false;
    latest = info;
    lookups = 0;
    downloadedBuild = null;
    online = true;
    updates = UpdateController(settings,
      onlineCheck: () async => online,
      updatesEnabled: true,
      updateLookup: () async {
        lookups++;
        if (lookupFails) throw const SocketException('raw network error');
        return latest;
      },
      cacheLookup: (_) async => cached ? apk : null,
      resumer: (_, progress) async {
        if (!pending) return null;
        progress(const DownloadProgress(receivedBytes: 2, totalBytes: 4, progress: .5));
        return apk;
      },
      downloader: (release, progress) async {
        downloadedBuild = release.build;
        downloads++;
        return apk;
      },
      apkInstaller: (_) async {
        installs++;
        return permission;
      },
    )..update = info;
  });
  tearDown(() async {
    updates.dispose();
    settings.dispose();
    await dir.delete(recursive: true);
  });
  test('Update now refreshes the release before downloading', () async {
    latest = UpdateInfo(100, Uri.https('github.com', '/new'), 4, null);
    await updates.install();
    expect(lookups, 1);
    expect(downloadedBuild, 100);
  });
  test('failed refresh never downloads the stale release and emits one friendly notice', () async {
    lookupFails = true;
    await updates.install();
    expect(downloads, 0);
    expect(updates.message, isNull);
    expect(updates.takeNotice(), contains('internet connection'));
    expect(updates.takeNotice(), isNull);
  });
  test('already current does not download', () async {
    latest = null;
    await updates.install();
    expect(downloads, 0);
    expect(updates.status, UpdateStatus.current);
  });
  test('startup and manual update checks use the same release lookup', () async {
    await updates.check(quiet: true);
    expect(lookups, 1);
    latest = UpdateInfo(100, Uri.https('github.com', '/new'), 4, null);
    await updates.check();
    expect(lookups, 2);
    expect(updates.update?.build, 100);
  });
  test('quiet startup check suppresses error notices', () async {
    lookupFails = true;
    await updates.check(quiet: true);
    expect(updates.takeNotice(), isNull);
  });
  test('permission retry reuses downloaded APK without fake progress', () async {
    await updates.install();
    expect(updates.status, UpdateStatus.permissionRequired);
    expect(updates.hasDownloadedUpdate, isTrue);
    expect(settings.value.autoDownloadUpdates, isFalse);
    permission = true;
    final states = <UpdateStatus>[];
    updates.addListener(() => states.add(updates.status));
    await updates.install();
    expect(downloads, 1);
    expect(installs, 2);
    expect(states, isNot(contains(UpdateStatus.downloading)));
    expect(updates.status, UpdateStatus.readyToInstall);
  });
  test('auto download is opt-in and ignores legacy mobile data preference', () async {
    SharedPreferences.setMockInitialValues({'notesnav_update_mobile_data': true});
    await settings.load();
    expect(settings.value.autoDownloadUpdates, isFalse);
    await settings.setAutoDownloadUpdates(true);
    final restored = SettingsController();
    await restored.load();
    expect(restored.value.autoDownloadUpdates, isTrue);
    restored.dispose();
  });
  test('launch downloads once when enabled without opening installer', () async {
    await settings.setAutoDownloadUpdates(true);
    await updates.check(quiet: true);
    expect(lookups, 1);
    expect(downloads, 1);
    expect(installs, 0);
    expect(updates.status, UpdateStatus.readyToInstall);
    await updates.check(quiet: true);
    expect(downloads, 1);
    await updates.install();
    expect(downloads, 1);
    expect(installs, 1);
  });
  test('launch with auto download disabled only checks', () async {
    await updates.check(quiet: true);
    expect(downloads, 0);
    expect(updates.status, UpdateStatus.available);
  });
  test('offline launch and manual check do not request release', () async {
    online = false;
    await settings.setAutoDownloadUpdates(true);
    await updates.check(quiet: true);
    expect(lookups, 0);
    expect(downloads, 0);
    expect(updates.takeNotice(), isNull);
    await updates.check();
    expect(lookups, 0);
    expect(updates.takeNotice(), 'No internet connection.');
  });
  test('verified cache skips download', () async {
    cached = true;
    await updates.install();
    expect(downloads, 0);
    expect(installs, 1);
  });
  test('background download finishes without opening installer', () async {
    await updates.install(downloadOnly: true);
    expect(downloads, 1);
    expect(installs, 0);
    expect(updates.status, UpdateStatus.readyToInstall);
    permission = true;
    await updates.install();
    expect(downloads, 1);
    expect(installs, 1);
  });
  test('startup resumes existing native download without starting another download or install', () async {
    pending = true;
    final states = <UpdateStatus>[];
    updates.addListener(() => states.add(updates.status));
    await updates.check(quiet: true);
    expect(states, contains(UpdateStatus.downloading));
    expect(updates.hasDownloadedUpdate, isTrue);
    expect(updates.status, UpdateStatus.readyToInstall);
    expect(downloads, 0);
    expect(installs, 0);
  });
  test('install recovers a pending download without downloading again', () async {
    pending = true;
    await updates.install(downloadOnly: true);
    expect(updates.hasDownloadedUpdate, isTrue);
    expect(downloads, 0);
    expect(installs, 0);
  });
}
