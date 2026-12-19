import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_palette_sheet.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_tags.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_detail_sheet.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_mode_graphic.dart';
import 'package:notesnav_app/features/quiz/screens/quiz_result_screen.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/app_badge.dart';
import 'package:notesnav_app/ui/widgets/app_segmented_tabs.dart';
import 'package:notesnav_app/features/quiz/quiz_utils.dart';

const quiz = QuizMetadata(id: 'q', title: 'Math practice', subject: 'Math', totalQuestions: 1);
const question = QuizQuestionItem(question: '2+2?', optionA: '3', optionB: '4',
  optionC: '5', optionD: '6', correct: 'B');

void main() {
  testWidgets('overview presents compact metrics and selects illustrated modes', (tester) async {
    String? mode;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showQuizDetailSheet(
        context: context, quiz: quiz, onStartQuiz: (value) => mode = value,
      ), child: const Text('Open overview')),
    ))));
    await tester.tap(find.text('Open overview'));
    await tester.pumpAndSettle();
    expect(find.byType(QuizModeGraphic), findsNWidgets(2));
    expect(find.text('Quiz Overview'), findsNothing);
    expect(find.text(quiz.title), findsOneWidget);
    expect(find.byType(Divider), findsNothing);
    expect(find.text('Marking scheme'), findsOneWidget);
    await tester.ensureVisible(find.text('Fun Mode'));
    await tester.tap(find.text('Fun Mode'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start Fun Quiz'));
    await tester.tap(find.text('Start Fun Quiz'));
    await tester.pumpAndSettle();
    expect(mode, 'fun');
    expect(tester.takeException(), isNull);
  });

  testWidgets('palette returns selected question after sheet closes', (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(onPressed: () => showQuizPaletteSheet(
        context: context, quiz: quiz, questions: List.filled(10, question),
        selected: const {}, currentIndex: 0, isFunMode: false, viewAll: true,
        onViewModeChanged: (_) {}, onJumpToQuestion: (i) => selected = i,
        onProceedToSubmit: () {},
      ), child: const Text('Open')),
    ))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('9'));
    await tester.tap(find.text('9'));
    await tester.pumpAndSettle();
    expect(selected, 8);
    expect(find.text('Question Palette'), findsNothing);
  });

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

  testWidgets('question review swipes without rebuilding score or adding a divider', (tester) async {
    tester.view.physicalSize = const Size(360, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: Scaffold(
      body: QuizResultScreen(attempt: const QuizAttemptRecord(
        quizId: 'q', quizTitle: 'Math practice', subject: 'Math', mode: 'test',
        score: 2, total: 2, correctCount: 1, wrongCount: 1,
        completedAtIso: '', answers: {'0': 1, '1': 0}),
        questions: const [question, question], onRetake: () {}),
    )));
    await tester.pumpAndSettle();
    final pager = find.byKey(const ValueKey('quiz-review-pager'));
    final graphic = find.byKey(const ValueKey('quiz-score-graphic'));
    expect(tester.getRect(pager).left, 0);
    expect(tester.getRect(pager).right, 360);
    expect(find.byKey(const ValueKey('quiz-laurel-garland')), findsOneWidget);
    expect(find.text('Score Summary'), findsOneWidget);
    final tabs = find.byType(AppSegmentedTabs<QuizFilterStatus>);
    final tabWidget = tester.widget<AppSegmentedTabs<QuizFilterStatus>>(tabs);
    expect(tabWidget.fitWidth, isFalse);
    expect(tabWidget.revealSelected, isTrue);
    final topGap = find.byKey(const ValueKey('quiz-review-top-gap'));
    expect(tester.getSize(topGap).height, 6);
    expect(tester.getRect(tabs).top, closeTo(tester.getRect(topGap).bottom, .1));
    for (final label in ['All', 'Correct', 'Incorrect', 'Skipped']) {
      expect(find.descendant(of: tabs, matching: find.text(label)), findsOneWidget);
    }
    final allLabel = find.descendant(of: tabs, matching: find.text('All'));
    final allCount = find.descendant(of: tabs, matching: find.text('2'));
    expect(tester.getCenter(allLabel).dy, closeTo(tester.getCenter(allCount).dy, 1));
    expect(tester.getRect(pager).top - tester.getRect(tabs).bottom, closeTo(6, .1));
    final horizontalTabs = find.descendant(of: tabs, matching: find.byWidgetPredicate(
      (widget) => widget is SingleChildScrollView && widget.scrollDirection == Axis.horizontal));
    expect(horizontalTabs, findsOneWidget);
    await tester.drag(horizontalTabs, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.descendant(of: tabs, matching: find.text('Skipped')).hitTestable(), findsOneWidget);
    await tester.drag(horizontalTabs, const Offset(300, 0));
    await tester.pumpAndSettle();
    // Keep the score mounted and use the visible portion of the review pager.
    final before = tester.widget(graphic);
    final visible = tester.getRect(pager).intersect(const Rect.fromLTWH(0, 0, 360, 1200));
    expect(visible.height, greaterThan(60));
    await tester.dragFrom(Offset(visible.right - 24, visible.center.dy), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<AppSegmentedTabs<QuizFilterStatus>>(
      find.byType(AppSegmentedTabs<QuizFilterStatus>)).selected, QuizFilterStatus.correct);
    for (final next in [QuizFilterStatus.wrong, QuizFilterStatus.unanswered]) {
      final area = tester.getRect(pager).intersect(const Rect.fromLTWH(0, 0, 360, 1200));
      await tester.dragFrom(Offset(area.right - 24, area.center.dy), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<AppSegmentedTabs<QuizFilterStatus>>(tabs).selected, next);
      final label = next == QuizFilterStatus.wrong ? 'Incorrect' : 'Skipped';
      expect(find.descendant(of: tabs, matching: find.text(label)).hitTestable(), findsOneWidget);
    }
    final skipped = find.descendant(of: tabs, matching: find.text('Skipped'));
    expect(tester.getRect(skipped).right, lessThanOrEqualTo(tester.getRect(tabs).right));
    expect(identical(tester.widget(graphic), before), isTrue);
    expect(find.byType(Divider), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('review places the icon-only Ask AI action beside Explanation', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const explained = QuizQuestionItem(question: '2+2?', optionA: '3', optionB: '4',
      optionC: '5', optionD: '6', correct: 'B', explanation: 'Addition.');
    await tester.pumpWidget(MaterialApp(home: const Scaffold(body: QuizResultScreen(
      attempt: QuizAttemptRecord(quizId: 'q', quizTitle: 'Math', subject: 'Math',
        mode: 'test', score: 2, total: 1, correctCount: 1, completedAtIso: '',
        answers: {'0': 1}), questions: [explained]))));
    await tester.pumpAndSettle();
    final heading = find.text('Explanation');
    final button = find.byTooltip('Ask AI');
    expect(heading, findsOneWidget);
    expect(button, findsOneWidget);
    expect(find.text('Ask AI'), findsNothing);
    expect(tester.getCenter(heading).dy, closeTo(tester.getCenter(button).dy, 1));
    expect(tester.getCenter(button).dx, greaterThan(tester.getCenter(heading).dx));
    expect(find.text('Addition.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('result counter animates to the real score without rebuilding summary', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: const Scaffold(
      body: QuizResultScreen(
        attempt: QuizAttemptRecord(quizId: 'q', quizTitle: 'Math practice',
          subject: 'Math', mode: 'test', score: 8, total: 5, correctCount: 4,
          wrongCount: 1, completedAtIso: ''),
        questions: [],
      ),
    )));
    final counter = find.byKey(const ValueKey('quiz-animated-percentage'));
    final marks = find.byKey(const ValueKey('quiz-animated-marks'));
    final summary = find.text('Score Summary');
    expect(tester.widget<Text>(find.text('Math practice')).style?.fontSize, 20);
    final before = tester.widget(summary);
    expect(tester.widget<Text>(counter).data, '0%');
    // Establish the ticker's initial frame before advancing elapsed time.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final mid = int.parse(tester.widget<Text>(counter).data!.replaceAll('%', ''));
    expect(mid, greaterThan(0));
    expect(mid, lessThan(80));
    expect(tester.widget(summary), same(before));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(counter).data, '80%');
    expect(tester.widget<Text>(marks).data, '8 / 10 Marks');
    expect(tester.widget(summary), same(before));
    expect(tester.takeException(), isNull);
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
    expect(tester.getCenter(find.byTooltip('Share Score Card')).dy,
      closeTo(tester.getCenter(find.text('Retake Quiz')).dy, 1));
    expect(tester.getRect(find.byKey(const ValueKey('quiz-score-graphic'))).left, 0);
    expect(tester.getRect(find.byKey(const ValueKey('quiz-score-graphic'))).right, 800);
    expect(tester.takeException(), isNull);
  });
}
