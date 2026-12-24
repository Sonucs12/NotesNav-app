import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:notesnav_app/ui/screens/tools_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/platform/platform_capabilities.dart';

void main() {
  test('native Android features are not advertised on iOS or desktop', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in [TargetPlatform.iOS, TargetPlatform.linux, TargetPlatform.windows, TargetPlatform.macOS]) {
      debugDefaultTargetPlatformOverride = platform;
      final capabilities = PlatformCapabilities.current;
      expect(capabilities.pdfStudio, isFalse);
      expect(capabilities.focusMode, isFalse);
      expect(capabilities.deviceFiles, isFalse);
      expect(capabilities.nativeNotifications, isFalse);
      expect(capabilities.apkUpdates, isFalse);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(PlatformCapabilities.current.pdfStudio, isTrue);
    expect(PlatformCapabilities.current.focusMode, isTrue);
  });

  testWidgets('unsupported native tool is explained rather than opened', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var studioCalls = 0;
    await tester.pumpWidget(MaterialApp(home: ToolsScreen(
      onOpenPdfStudio: () => studioCalls++, onOpenWebSearch: () {},
      onOpenWorkspace: () {},
    )));
    expect(find.text('Android only'), findsWidgets);
    await tester.tap(find.text('PDF Studio'));
    await tester.pump();
    expect(studioCalls, 0);
    expect(find.text(PlatformCapabilities.studioUnavailable), findsOneWidget);
  });
}
