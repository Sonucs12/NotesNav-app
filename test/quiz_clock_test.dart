import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_clock.dart';
import 'package:notesnav_app/features/quiz/quiz_utils.dart';

void main() {
  test('deadline countdown catches up after delayed ticks and background time', () {
    final start = DateTime.utc(2026, 12, 18, 12);
    final deadline = start.add(const Duration(minutes: 2));
    expect(quizRemainingSeconds(deadline, start), 120);
    expect(quizRemainingSeconds(deadline, start.add(const Duration(milliseconds: 3100))), 117);
    expect(quizRemainingSeconds(deadline, deadline.subtract(const Duration(milliseconds: 1))), 1);
    expect(quizRemainingSeconds(deadline, deadline), 0);
    expect(quizRemainingSeconds(deadline, deadline.add(const Duration(minutes: 5))), 0);
  });

  testWidgets('clock chrome changes only at urgent threshold and digits repaint independently', (tester) async {
    final seconds = ValueNotifier<int>(121);
    addTearDown(seconds.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: QuizClock(secondsLeft: seconds))));
    final chrome = find.byKey(const ValueKey('quiz-clock-chrome'));
    final before = tester.widget<Container>(chrome);
    final icon = tester.widget<Icon>(find.byIcon(Icons.schedule));
    seconds.value = 120;
    await tester.pump();
    expect(identical(tester.widget(chrome), before), isTrue);
    expect(identical(tester.widget(find.byIcon(Icons.schedule)), icon), isTrue);
    expect(find.text('02:00'), findsOneWidget);
    seconds.value = 119;
    await tester.pump();
    final urgent = tester.widget<Container>(chrome);
    expect(identical(urgent, before), isFalse);
    expect(tester.widget<Icon>(find.byIcon(Icons.schedule)).color, const Color(0xFFF43F5E));
    seconds.value = 118;
    await tester.pump();
    expect(identical(tester.widget(chrome), urgent), isTrue);
    expect(find.text('01:58'), findsOneWidget);
    expect(find.ancestor(of: find.text('01:58'), matching: find.byType(RepaintBoundary)), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('clock updates without rebuilding its parent', (tester) async {
    final seconds = ValueNotifier<int>(65);
    addTearDown(seconds.dispose);
    var builds = 0;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      builds++;
      return Scaffold(body: QuizClock(secondsLeft: seconds));
    })));
    final initial = builds;
    seconds.value = 64;
    await tester.pump();
    expect(builds, initial);
    expect(find.text(formatQuizClock(64)), findsOneWidget);
  });
}
