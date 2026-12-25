import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/services/study_reminders.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = StudyReminders.channel;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('cold launches consume each reminder target once', () async {
    for (final target in ReminderTarget.values) {
      final opened = <ReminderTarget>[];
      final reminders = StudyReminders(opened.add);
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'start');
        return target.name;
      });
      await reminders.attach();
      await reminders.attach();
      expect(opened, [target]);
      reminders.dispose();
    }
  });

  test('warm notifications route known destinations and ignore invalid ones', () async {
    final opened = <ReminderTarget>[];
    final reminders = StudyReminders(opened.add);
    final destinations = ['quick', 'global', 'focus', 'unknown'];
    messenger.setMockMethodCallHandler(channel, (call) async =>
      call.method == 'consume' ? destinations.removeAt(0) : null);
    await reminders.attach();
    for (var i = 0; i < 4; i++) {
      await messenger.handlePlatformMessage(channel.name,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('available')), (_) {});
    }
    expect(opened, [ReminderTarget.quick, ReminderTarget.global, ReminderTarget.focus]);
    reminders.dispose();
  });

  testWidgets('reminders can be disabled independently', (tester) async {
    var enabled = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'set') enabled = call.arguments as bool;
      return {'enabled': enabled, 'allowed': true};
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) =>
      StudyReminders.settingsRow()))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });
  testWidgets('loading never displays a false switch and opening settings is read-only', (tester) async {
    final status = Completer<Map<String, bool>>();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return status.future;
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StudyReminders.settingsRow())));
    await tester.pump();
    expect(find.byType(Switch), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    status.complete({'enabled': true, 'allowed': true});
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(calls, ['status']);
  });

  testWidgets('disabled choice survives closing and reopening settings', (tester) async {
    var enabled = true;
    var writes = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'set') {
        enabled = call.arguments as bool;
        writes++;
        return enabled;
      }
      return {'enabled': enabled, 'allowed': true};
    });
    Widget settings() => MaterialApp(home: Scaffold(body: StudyReminders.settingsRow()));
    await tester.pumpWidget(settings());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(enabled, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(settings());
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(writes, 1);
  });
}
