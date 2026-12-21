import 'dart:convert';
import 'package:notesnav_app/features/focus/focus_icon.dart';
import 'package:notesnav_app/features/focus/focus_tree.dart';
import 'package:notesnav_app/ui/widgets/app_bottom_sheet.dart';
import 'package:notesnav_app/ui/widgets/settings_detail_row.dart';
import 'package:flutter/material.dart';
import 'package:notesnav_app/features/focus/focus_controls.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/focus_screen.dart';
import 'package:notesnav_app/features/focus/focus_session.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String> calls;
  late bool enabled;

  setUp(() {
    enabled = true;
    calls = [];
    var end = 0, pause = 0;
    var selected = <String>[];
    var minutes = 25;
    var commitment = false, notifications = true;
    const icons = MethodChannel('notesnav/focus_icons');
    messenger.setMockMethodCallHandler(icons, (call) async => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='));
    addTearDown(() => messenger.setMockMethodCallHandler(icons, null));
    const usage = MethodChannel('notesnav/usage');
    messenger.setMockMethodCallHandler(usage, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(usage, null));
    messenger.setMockMethodCallHandler(FocusSession.channel, (call) async {
      calls.add(call.method);
      final now = DateTime.now().millisecondsSinceEpoch;
      if (call.method == 'notifications') notifications = (call.arguments as Map)['on'] as bool;
      if (call.method == 'commitment') commitment = (call.arguments as Map)['on'] as bool;
      if (call.method == 'start') {
        final args = call.arguments as Map;
        selected = List<String>.from(args['selected'] as List);
        minutes = args['duration'] as int;
        end = now + minutes * 60000;
      }
      if (call.method == 'break') pause = now + 300000;
      if (call.method == 'resume') pause = 0;
      if (call.method == 'end') end = 0;
      return {
        'secure': true, 'notifications': notifications, 'commitment': commitment,
        'locked': commitment && end > now, 'enabled': enabled, 'apps': {'com.instagram.android': 'Instagram'},
        'selected': selected, 'duration': minutes, 'dailyMinutes': 25,
        'schedule': -1, 'end': end, 'pause': pause, 'next': 0, 'attempts': 0,
      };
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(FocusSession.channel, null));

  testWidgets('access disclosure can be declined without opening settings', (tester) async {
    enabled = false;
    await tester.pumpWidget(const MaterialApp(home: StudyFocusScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review access'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(calls, ['status']);
    expect(tester.widget<FilledButton>(find.ancestor(of: find.text('Start focus'),
      matching: find.byWidgetPredicate((w) => w is FilledButton))).onPressed, isNull);
  });

  testWidgets('commitment requires confirmation and hides shortcut actions', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StudyFocusScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Instagram'));
    await tester.tap(find.byTooltip('Focus settings'));
    await tester.pumpAndSettle();
    expect(find.byType(AppSheetMenu), findsOneWidget);
    expect(find.byType(SheetHeading), findsOneWidget);
    final sheet = find.byType(AppSheetMenu);
    expect(find.descendant(of: sheet, matching: find.byType(SettingsDetailRow)), findsNWidgets(2));
    expect(find.descendant(of: sheet, matching: find.byType(SettingsSwitch)), findsNWidgets(2));
    final strict = find.descendant(of: sheet, matching: find.text('Strict focus mode'));
    await tester.tap(find.text('Countdown notification'));
    await tester.pumpAndSettle();
    await tester.tap(strict);
    await tester.pumpAndSettle();
    expect(calls, containsAllInOrder(['notifications', 'commitment']));
    Navigator.pop(tester.element(strict));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start strict focus'));
    await tester.tap(find.text('Start strict focus'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('start')));
    await tester.tap(find.text('I’m ready'));
    await tester.pumpAndSettle();
    expect(calls.last, 'start');
    expect(find.text('End session'), findsNothing);
    expect(find.text('5 min break'), findsNothing);
    expect(find.text('My grove · 0'), findsOneWidget);
    await tester.tap(find.byTooltip('Focus settings'));
    await tester.pumpAndSettle();
    expect(find.text('Emergency exit'), findsOneWidget);
    await tester.tap(find.text('Emergency exit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep focusing'));
    await tester.pumpAndSettle();
    expect(calls, isNot(contains('exit')));
    expect(find.text('End session'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('timer exposes commitment before starting', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StudyFocusScreen()));
    await tester.pumpAndSettle();
    final toggle = find.descendant(of: find.widgetWithText(SettingsDetailRow, 'Strict focus mode'),
      matching: find.byType(Switch));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(calls.last, 'commitment');
    expect(find.text('Start strict focus'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dial shows hours and stops at five hours', (tester) async {
    final minutes = ValueNotifier(65);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DurationDial(minutes: minutes))));
    expect(find.text('1h 5min'), findsOneWidget);
    minutes.value = 299;
    await tester.pump();
    await tester.tap(find.byTooltip('Add one minute'));
    await tester.pumpAndSettle();
    expect(find.text('5h'), findsOneWidget);
    expect(minutes.value, 300);
    await tester.pumpWidget(const SizedBox());
    minutes.dispose();
  });

  testWidgets('vertical finger motion on the arc adjusts time instead of scrolling', (tester) async {
    final minutes = ValueNotifier(25);
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      controller: scroll, child: Column(children: [
        DurationDial(minutes: minutes), const SizedBox(height: 1000),
      ]),
    ))));
    final center = tester.getCenter(find.byKey(const ValueKey('duration-ring')));
    final finger = await tester.startGesture(center + const Offset(-94, 34));
    await finger.moveTo(center + const Offset(-100, 0));
    await tester.pump();
    await finger.moveTo(center + const Offset(-86, -50));
    await tester.pump();
    expect(minutes.value, inInclusiveRange(82, 86));
    expect(scroll.offset, 0);
    await finger.moveTo(center + const Offset(-100, 0));
    await finger.up();
    await tester.pumpAndSettle();
    expect(minutes.value, 51);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
    minutes.dispose();
  });

  testWidgets('selected apps stay on one horizontally scrollable line', (tester) async {
    const apps = {'a': 'WhatsApp', 'b': 'Snapchat', 'c': 'Instagram'};
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SizedBox(width: 190,
      child: FocusedApps(apps: apps, selected: apps.keys.toSet())))));
    await tester.pumpAndSettle();
    final row = find.byType(SingleChildScrollView);
    expect(tester.widget<SingleChildScrollView>(row).scrollDirection, Axis.horizontal);
    final first = tester.getCenter(find.text('WhatsApp'));
    final last = tester.getCenter(find.text('Instagram'));
    expect(last.dy, first.dy);
    await tester.drag(row, const Offset(-125, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Instagram')).dx, lessThan(last.dx));
  });

  testWidgets('local edits and timer ticks do not poll Android or rebuild the controls', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StudyFocusScreen()));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final dial = tester.widget<DurationDial>(find.byType(DurationDial));
    expect(tester.widget<ListView>(find.byType(ListView)).scrollDirection, Axis.horizontal);
    await tap('Instagram');
    expect(tester.widget<DurationDial>(find.byType(DurationDial)), same(dial));
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(find.byTooltip('Add one minute'));
    await tester.pumpAndSettle();
    expect(dial.minutes.value, 26);
    await tap('45 min');
    expect(calls, ['status']);
    await tap('Start focus');
    final applied = find.byType(FocusedApps);
    final apps = tester.widget<FocusedApps>(applied);
    expect(find.byType(FocusProgressRing), findsOneWidget);
    expect(tester.widget<FocusIcon>(find.descendant(of: applied, matching: find.byType(FocusIcon))).id,
      'com.instagram.android');
    final label = tester.widget<Text>(find.descendant(of: applied, matching: find.text('Instagram')));
    expect(label.style?.fontWeight, FontWeight.w600);
    expect(label.textAlign, TextAlign.center);
    final tree = tester.widget<FocusTree>(find.byType(FocusTree).first);
    final button = tester.widget<TextButton>(find.widgetWithText(TextButton, 'End session'));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<FocusedApps>(applied), same(apps));
    expect(tester.widget<FocusTree>(find.byType(FocusTree).first), same(tree));
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'End session')), same(button));
    expect(calls, ['status', 'start']);
    await tap('5 min break');
    await tap('Resume now');
    await tap('End session');
    expect(find.text('Start focus'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
    expect(tester.widget<DurationDial>(find.byType(DurationDial)).minutes.value, 45);
  });
}
