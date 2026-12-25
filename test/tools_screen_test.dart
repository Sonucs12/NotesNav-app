import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:notesnav_app/features/chat_capture/chat_to_pdf_screen.dart';
import 'package:notesnav_app/features/focus/focus_session.dart';
import 'package:notesnav_app/ui/screens/tools_screen.dart';
import 'package:notesnav_app/ui/widgets/profile_shortcuts.dart';
import 'package:notesnav_app/ui/widgets/tool_illustration.dart';

void main() {
  testWidgets('Profile opens tools, tools reuse navigation, Android opens chat importer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    var studio = 0, search = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      SingleChildScrollView(child: ProfileShortcuts(offlineCount: 0, onOpenQuickSearch: () {},
        onOpenQuizzes: () {}, onOpenOffline: () {}, onOpenMyNotes: () {},
        onOpenTools: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
          ToolsScreen(onOpenPdfStudio: () => studio++, onOpenWebSearch: () => search++))),
      )),
    ))));
    await tester.ensureVisible(find.text('Tools'));
    await tester.tap(find.text('Tools'));
    await tester.pumpAndSettle();
    expect(find.byType(ToolIllustration), findsAtLeastNWidgets(4));
    await tester.tap(find.text('PDF Studio'));
    await tester.tap(find.text('Web Search'));
    expect(studio, 1);
    expect(search, 1);
    expect(find.text('Workspace'), findsNothing);
    await tester.scrollUntilVisible(find.text('Chat to PDF'), 150,
      scrollable: find.byType(Scrollable));
    await tester.pumpAndSettle();
    expect(find.text('Chat to PDF').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Chat to PDF'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatToPdfScreen), findsOneWidget);
    expect(find.text('ChatGPT shared link'), findsOneWidget);
    expect(find.text('Preview & import chat'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(5));
    final users = find.widgetWithText(SwitchListTile, 'Hide my messages & boxes');
    expect(tester.widget<SwitchListTile>(users).value, isFalse);
    await tester.ensureVisible(users);
    await tester.tap(users);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(users).value, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('chat_capture.users'), isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Tools'), findsOneWidget);
    final messenger = tester.binding.defaultBinaryMessenger;
    const usage = MethodChannel('notesnav/usage');
    messenger.setMockMethodCallHandler(usage, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(usage, null));
    messenger.setMockMethodCallHandler(FocusSession.channel, (call) async => {
      'enabled': false, 'apps': {'com.instagram.android': 'Instagram'},
      'selected': <String>[], 'duration': 25, 'dailyMinutes': 25,
      'schedule': -1, 'end': 0, 'pause': 0, 'next': 0, 'attempts': 0,
    });
    addTearDown(() => messenger.setMockMethodCallHandler(FocusSession.channel, null));
    await tester.scrollUntilVisible(find.text('Focus Mode'), 150,
      scrollable: find.byType(Scrollable));
    await tester.pumpAndSettle();
    expect(find.text('Focus Mode').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Focus Mode'));
    await tester.pumpAndSettle();
    expect(find.text('Focus Mode'), findsOneWidget);
    expect(find.text('Review access'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Non-Android retains the browser extension guide', (tester) async {
    await tester.pumpWidget(MaterialApp(home: ToolsScreen(
      onOpenPdfStudio: () {}, onOpenWebSearch: () {})));
    await tester.scrollUntilVisible(find.text('Chat to PDF'), 150,
      scrollable: find.byType(Scrollable));
    await tester.tap(find.text('Chat to PDF'));
    await tester.pumpAndSettle();
    expect(find.byType(ExtensionGuideScreen), findsOneWidget);
    expect(find.text('Turn chats into study notes'), findsOneWidget);
    expect(find.text('Chrome on computer'), findsOneWidget);
    expect(find.text('Firefox on Android'), findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.iOS}));
}
