import 'dart:convert';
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
        'enabled': enabled, 'apps': {'com.instagram.android': 'Instagram'},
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
    final button = tester.widget<TextButton>(find.widgetWithText(TextButton, 'End session'));
    await tester.pump(const Duration(seconds: 2));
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
