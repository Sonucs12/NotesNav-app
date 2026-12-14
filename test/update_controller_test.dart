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
  late int downloads, prompts, installs;
  late bool permission, metered, cached;
  late List<bool> allowed;
  final info = UpdateInfo(99, Uri.https('github.com', '/test'), 4, null);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('notesnav-update');
    apk = await File('${dir.path}/NotesNav.apk').writeAsString('test');
    settings = SettingsController();
    downloads = prompts = installs = 0;
    permission = cached = false;
    metered = true;
    allowed = [];
    updates = UpdateController(settings,
      isMetered: () async => metered,
      cacheLookup: (_) async => cached ? apk : null,
      downloader: (_, progress, {required mobileData}) async {
        downloads++;
        allowed.add(mobileData);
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
  Future<UpdateDataConsent> once(UpdateInfo _) async {
    prompts++;
    return UpdateDataConsent.once;
  }
  test('cancel does not download', () async {
    await updates.install(confirmMobileData: (_) async => UpdateDataConsent.cancel);
    expect(downloads, 0);
    expect(updates.status, UpdateStatus.available);
  });
  test('permission retry reuses downloaded APK without fake progress', () async {
    await updates.install(confirmMobileData: once);
    expect(updates.status, UpdateStatus.permissionRequired);
    expect(updates.hasDownloadedUpdate, isTrue);
    expect(settings.value.mobileDataForUpdates, isFalse);
    permission = true;
    final states = <UpdateStatus>[];
    updates.addListener(() => states.add(updates.status));
    await updates.install(confirmMobileData: once);
    expect(downloads, 1);
    expect(prompts, 1);
    expect(installs, 2);
    expect(states, isNot(contains(UpdateStatus.downloading)));
    expect(updates.status, UpdateStatus.readyToInstall);
  });
  test('always allow persists and passes network permission', () async {
    await updates.install(confirmMobileData: (_) async => UpdateDataConsent.always);
    expect(allowed, [true]);
    final restored = SettingsController();
    await restored.load();
    expect(restored.value.mobileDataForUpdates, isTrue);
    restored.dispose();
  });
  test('verified cache skips data consent', () async {
    cached = true;
    await updates.install(confirmMobileData: once);
    expect(downloads, 0);
    expect(prompts, 0);
    expect(installs, 1);
  });
  test('unmetered download does not prompt', () async {
    metered = false;
    await updates.install(confirmMobileData: once);
    expect(prompts, 0);
    expect(allowed, [false]);
  });
}
