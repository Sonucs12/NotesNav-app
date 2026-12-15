import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_palette_sheet.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_tags.dart';
import 'package:notesnav_app/features/quiz/screens/quiz_result_screen.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_badge.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';

const quiz = QuizMetadata(id: 'q', title: 'Math practice', subject: 'Math', totalQuestions: 1);
const question = QuizQuestionItem(question: '2+2?', optionA: '3', optionB: '4',
  optionC: '5', optionD: '6', correct: 'B');

void main() {
  testWidgets('palette closes when view mode changes and reopens with the current mode', (tester) async {
    var all = true;
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showQuizPaletteSheet(
          context: context, quiz: quiz, questions: const [question],
          selected: const {}, currentIndex: 0, isFunMode: false,
          viewAll: all, onViewModeChanged: (value) => all = value,
          onJumpToQuestion: (_) {}, onProceedToSubmit: () {},
        ), child: const Text('Open palette'),
      ),
    ))));
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedTabs<bool>>(find.byType(AppSegmentedTabs<bool>)).selected, true);
    await tester.tap(find.text('One by one'));
    await tester.pumpAndSettle();
    expect(all, false);
    expect(find.byType(AppSegmentedTabs<bool>), findsNothing);
    expect(find.text('Open palette'), findsOneWidget);
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedTabs<bool>>(find.byType(AppSegmentedTabs<bool>)).selected, false);
    await tester.tap(find.text('All questions'));
    await tester.pumpAndSettle();
    expect(all, true);
    expect(find.byType(AppSegmentedTabs<bool>), findsNothing);
    await tester.tap(find.text('Open palette'));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedTabs<bool>>(find.byType(AppSegmentedTabs<bool>)).selected, true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('quiz metadata shares an opaque theme badge', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: const Scaffold(
      body: QuizTagsRow(subject: 'Math', semester: '3rd Semester',
        branch: 'CSE', difficulty: 'medium', playCount: 1),
    )));
    expect(find.byType(AppBadge), findsNWidgets(5));
    expect(find.text('1 play'), findsOneWidget);
    final badges = find.byType(AppBadge);
    for (var i = 0; i < 5; i++) {
      final container = tester.widget<Container>(find.descendant(
        of: badges.at(i), matching: find.byType(Container)).first);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, Theme.of(tester.element(badges.at(i))).colorScheme.surfaceContainerHighest);
      expect(decoration.color!.a, 1);
    }
  });

  testWidgets('result heading and text-only retake action share a row', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: Scaffold(
      body: QuizResultScreen(
        attempt: const QuizAttemptRecord(quizId: 'q', quizTitle: 'Math practice',
          subject: 'Math', mode: 'test', score: 0, total: 1, completedAtIso: ''),
        questions: const [], onRetake: () {},
      ),
    )));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('Quiz Results')).dy,
      closeTo(tester.getCenter(find.text('Retake Quiz')).dy, 1));
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
