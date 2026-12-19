import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/quiz_ask_ai.dart';
import 'package:notesnav_app/features/quiz/quiz_vibration.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_question_card.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_sprinkles.dart';
import 'package:notesnav_app/models/note_models.dart';

const q = QuizQuestionItem(question: 'What is 2 + 2?', optionA: '3',
  optionB: '4', optionC: '5', optionD: '6', correct: 'B', explanation: 'Addition.');

void main() {
  test('Ask AI prompt includes question, correct option, explanation and quiz context', () {
    final prompt = QuizAskAi.prompt(q, subject: 'Math', quizTitle: 'Practice');
    expect(prompt, contains('Subject: Math'));
    expect(prompt, contains('Quiz: Practice'));
    expect(prompt, contains('Correct Answer: Option B) 4'));
    expect(prompt, contains('Provided Explanation:\nAddition.'));
    expect(prompt, contains('A) 3\nB) 4\nC) 5\nD) 6'));
    final uri = QuizAskAi.chatUri(prompt);
    expect(uri.host, 'chatgpt.com');
    expect(uri.queryParameters['q'], prompt);
  });

  testWidgets('Ask AI only appears when fun mode reveals an answer', (tester) async {
    Future<void> render(bool fun, int? selected, bool revealed) => tester.pumpWidget(
      MaterialApp(home: Scaffold(body: SingleChildScrollView(child: QuizQuestionCard(
        question: q, index: 0, total: 1, selectedOption: selected,
        isFunMode: fun, revealed: revealed, onSelectOption: (_) {},
      )))),
    );
    await render(false, 1, true);
    expect(find.byTooltip('Ask AI'), findsNothing);
    await render(true, null, false);
    expect(find.byTooltip('Ask AI'), findsNothing);
    await render(true, 0, false);
    expect(find.byTooltip('Ask AI'), findsNothing);
    await render(true, 0, true);
    expect(find.byTooltip('Ask AI'), findsOneWidget);
    final wrongBanner = find.ancestor(of: find.text('Wrong answer'),
      matching: find.byWidgetPredicate((widget) => widget is Container &&
        widget.decoration is BoxDecoration && (widget.decoration as BoxDecoration).border != null)).first;
    final border = (tester.widget<Container>(wrongBanner).decoration as BoxDecoration).border! as Border;
    expect(border.top.width, .8);
    await render(true, 1, false);
    expect(find.byTooltip('Ask AI'), findsOneWidget);
    expect(find.text('Ask AI'), findsOneWidget);
    expect(find.byIcon(Icons.auto_awesome), findsOneWidget);
    expect(tester.getTopLeft(find.text('Addition.')).dy -
      tester.getBottomLeft(find.byTooltip('Ask AI')).dy, closeTo(2, 1));
    expect(tester.getCenter(find.text('Explanation')).dy,
      closeTo(tester.getCenter(find.byTooltip('Ask AI')).dy, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sprinkles use web quantity and duration', (tester) async {
    const overlay = QuizSprinklesOverlay(burstKey: 0);
    expect(overlay.quantity, 130);
    expect(overlay.duration, const Duration(seconds: 5));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox.expand(child: overlay))));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox.expand(
      child: QuizSprinklesOverlay(burstKey: 1)))));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CustomPaint), findsWidgets);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android quiz feedback calls the native patterns', (tester) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('notesnav/quiz_vibration');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await QuizVibration.correct();
    await QuizVibration.wrong();
    expect(calls.map((call) => call.method), ['correct', 'wrong']);
    expect(calls[0].arguments, [40]);
    expect(calls[1].arguments, [35, 40, 35]);
  }, variant: TargetPlatformVariant({TargetPlatform.android}));
}
