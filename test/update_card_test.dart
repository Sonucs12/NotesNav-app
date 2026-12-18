import 'package:flutter/material.dart';
import 'package:notesnav_app/ui/widgets/app_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/controllers/settings_controller.dart';
import 'package:notesnav_app/controllers/update_controller.dart';
import 'package:notesnav_app/services/update_service.dart';
import 'package:notesnav_app/ui/widgets/update_card.dart';
import 'package:notesnav_app/ui/widgets/app_progress.dart';

void main() {
  testWidgets('update card keeps a compact status and no auto download switch', (tester) async {
    final settings = SettingsController();
    final updates = UpdateController(settings, updatesEnabled: true);
    addTearDown(updates.dispose);
    addTearDown(settings.dispose);
    Future<void> show() => tester.pumpWidget(MaterialApp(home: Scaffold(
      body: UpdateCard(updates: updates),
    )));
    updates.status = UpdateStatus.current;
    await show();
    expect(find.text('App is latest version'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Check for updates'), findsOneWidget);
    updates.update = UpdateInfo(170, Uri.parse('https://github.com/test/releases/a.apk'), 4096, null);
    updates.status = UpdateStatus.available;
    await show();
    expect(find.text('App update available'), findsOneWidget);
    expect(find.text('Build 170 available · ${appBuild > 0 ? "Build $appBuild installed" : "Local build"}'), findsOneWidget);
    expect(find.byIcon(Icons.system_update_rounded), findsOneWidget);
    expect(find.text('Download update'), findsOneWidget);
    expect(find.byIcon(AppIcons.download), findsOneWidget);
    expect(find.byIcon(AppIcons.progressDownload), findsNothing);
    updates.status = UpdateStatus.downloading;
    updates.progress = .5;
    updates.downloadProgress = const DownloadProgress(receivedBytes: 2048, totalBytes: 4096, progress: .5);
    await show();
    expect(find.text('Downloading update…'), findsOneWidget);
    expect(find.byType(AppLinearProgress), findsOneWidget);
    expect(find.textContaining('50%'), findsOneWidget);
    expect(find.textContaining('leave this screen'), findsNothing);
    expect(find.textContaining('Installed:'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
