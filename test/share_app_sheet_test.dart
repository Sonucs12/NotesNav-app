import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/app_share.dart';
import 'package:notesnav_app/ui/widgets/share_app_sheet.dart';

void main() {
  testWidgets('share sheet opens the native picker after selecting link or APK',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(AppShare.channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(AppShare.channel, null));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showShareAppSheet(context),
        child: const Text('Share app'),
      ),
    ))));
    for (final entry in [
      ('Share download link', 'shareLink'),
      ('Share APK file', 'shareApk'),
    ]) {
      await tester.tap(find.text('Share app'));
      await tester.pumpAndSettle();
      expect(find.text('Share download link'), findsOneWidget);
      expect(find.text('Share APK file'), findsOneWidget);
      expect(find.text('Share your installed app without internet.'), findsNothing);
      expect(tester.widget<Text>(find.text('Share APK file')).style?.fontWeight, FontWeight.w500);
      await tester.tap(find.text(entry.$1));
      await tester.pumpAndSettle();
      expect(calls.last, entry.$2);
      expect(find.text('Share download link'), findsNothing);
    }
    expect(calls, ['shareLink', 'shareApk']);
    expect(AppShare.downloadLink, 'https://notesnav.vercel.app/download-app?auto=1');
    expect(tester.takeException(), isNull);
  });
}
