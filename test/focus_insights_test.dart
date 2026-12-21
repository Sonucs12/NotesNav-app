import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/focus/focus_insights.dart';
import 'package:notesnav_app/features/focus/focus_controls.dart';
import 'package:notesnav_app/features/focus/focus_session.dart';

void main() {
  const channel = MethodChannel('notesnav/usage');
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Widget view({List<String> blocked = const []}) => MaterialApp(home: Scaffold(body: SingleChildScrollView(
    child: FocusInsights(session: FocusSession({
      'enabled': true, 'apps': {'ig': 'Instagram', 'yt': 'YouTube'}, 'selected': ['yt'],
      'blockedApps': blocked, 'duration': 25, 'dailyMinutes': 25,
      'schedule': -1, 'end': 0, 'pause': 0, 'next': 0, 'attempts': 2, 'studyMs': 3000000,
    })),
  )));

  test('duration labels handle brief usage and hours', () {
    expect(usageTime(0), '0 min');
    expect(usageTime(59999), '<1 min');
    expect(usageTime(60000), '1 min');
    expect(usageTime(3660000), '1h 1m');
  });

  testWidgets('study time works without usage access', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    await tester.pumpWidget(view());
    await tester.pumpAndSettle();
    expect(find.text('Study time · 50 min'), findsOneWidget);
    expect(find.byTooltip('Refresh usage'), findsNothing);
    expect(tester.widget<Text>(find.text('Blocked today · 2')).textAlign, TextAlign.center);
    expect(find.text('Enable usage access'), findsOneWidget);
    expect(find.byType(FocusedApps), findsNothing);
    expect(find.text('Screen time'), findsNothing);
  });

  testWidgets('only actual blocks get a pill with today’s usage from the existing report', (tester) async {
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (_) async {
      requests++;
      return [
        {'id': 'ig', 'name': 'Instagram', 'ms': 720000},
        {'id': 'yt', 'name': 'YouTube', 'ms': 300000},
      ];
    });
    await tester.pumpWidget(view(blocked: ['ig', 'ig']));
    await tester.pumpAndSettle();
    final pills = find.byType(FocusedApps);
    expect(tester.widget<FocusedApps>(pills).selected, {'ig'});
    expect(find.descendant(of: pills, matching: find.text('Instagram · 12 min')), findsOneWidget);
    expect(find.descendant(of: pills, matching: find.textContaining('YouTube')), findsNothing);
    expect(requests, 1);
  });

  testWidgets('usage totals exclude study timer and expanding uses cached data', (tester) async {
    int calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls++;
      return [
        {'name': 'Instagram', 'ms': 3600000},
        for (var i = 1; i <= 6; i++) {'name': 'App $i', 'ms': 120000},
      ];
    });
    await tester.pumpWidget(view());
    await tester.pumpAndSettle();
    expect(find.text('1h 12m'), findsOneWidget);
    expect(find.text('Other apps'), findsOneWidget);
    expect(find.text('4 min'), findsOneWidget);
    await tester.ensureVisible(find.text('Show all 7 apps'));
    await tester.tap(find.text('Show all 7 apps'));
    await tester.pumpAndSettle();
    expect(find.text('App 6'), findsOneWidget);
    expect(calls, 1);
  });
}
