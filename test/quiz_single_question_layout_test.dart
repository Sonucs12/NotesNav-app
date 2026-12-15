import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_single_question_layout.dart';
import 'package:notesnav_app/ui/theme.dart';

void main() {
  testWidgets('single-question navigation remains fixed above the bottom safe area',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var index = 0;
    var finished = false;
    await tester.pumpWidget(MaterialApp(
      theme: appTheme(Brightness.dark),
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            padding: EdgeInsets.only(bottom: 28),
            viewPadding: EdgeInsets.only(bottom: 28),
          ),
          child: StatefulBuilder(
            builder: (context, setState) => QuizSingleQuestionLayout(
              index: index,
              total: 3,
              question: Column(
                children: [
                  Text('Question ${index + 1}'),
                  if (index == 1)
                    const SizedBox(height: 1000, child: Text('Long explanation')),
                ],
              ),
              onPrevious: () => setState(() => index--),
              onNext: () => setState(() => index++),
              onFinish: () => finished = true,
            ),
          ),
        ),
      ),
    ));
    final initial = tester.getRect(find.widgetWithText(FilledButton, 'Next'));
    expect(initial.bottom, lessThanOrEqualTo(640 - 28));
    expect(initial.bottom, greaterThan(570));
    expect(find.text('Previous'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    final next = find.widgetWithText(FilledButton, 'Next');
    expect(tester.getRect(next).bottom, closeTo(initial.bottom, 0.1));
    expect(tester.getCenter(find.widgetWithText(OutlinedButton, 'Previous')).dy,
        closeTo(tester.getCenter(next).dy, 0.1));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(tester.getRect(next).bottom, closeTo(initial.bottom, 0.1));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, greaterThan(0));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Question 3'), findsOneWidget);
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, 0);
    expect(tester.getRect(find.widgetWithText(FilledButton, 'Finish Quiz')).bottom,
        closeTo(initial.bottom, 0.1));
    await tester.tap(find.text('Finish Quiz'));
    expect(finished, isTrue);
    await tester.tap(find.text('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('Question 2'), findsOneWidget);
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, 0);
    expect(tester.takeException(), isNull);
  });
}
