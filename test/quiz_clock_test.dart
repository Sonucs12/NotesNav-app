import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_clock.dart';
import 'package:notesnav_app/features/quiz/quiz_utils.dart';

void main() {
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
