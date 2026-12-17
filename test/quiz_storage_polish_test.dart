import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/list_row_style.dart';
import 'package:notesnav_app/features/quiz/widgets/quiz_question_card.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/offline_pdf_service.dart';
import 'package:notesnav_app/ui/theme.dart';
import 'package:notesnav_app/ui/widgets/quiz_attempt_row.dart';
import 'package:notesnav_app/ui/widgets/section_card.dart';
import 'package:path/path.dart' as p;

const q = QuizQuestionItem(question: 'What is 2 + 2?', optionA: 'Three',
  optionB: 'Four', optionC: 'Five', optionD: 'Six', correct: 'B');

void main() {
  testWidgets('both quiz modes share readable mobile typography', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const question = QuizQuestionItem(
      question: 'Which of these statements describes the purpose of an operating system?',
      optionA: 'Manages hardware resources and provides services for applications.',
      optionB: 'Four', optionC: 'Five', optionD: 'Six', correct: 'A',
    );
    for (final fun in [false, true]) {
      await tester.pumpWidget(MaterialApp(
        theme: appTheme(Brightness.dark),
        home: Scaffold(body: SingleChildScrollView(
          child: QuizQuestionCard(question: question, index: 0, total: 1,
            selectedOption: null, isFunMode: fun, revealed: false,
            onSelectOption: (_) {}),
        )),
      ));
      // Inspect the authored Text.rich widget, not Flutter's generated
      // RichText wrapper, whose span nesting can differ by SDK version.
      final questionFinder = find.byWidgetPredicate(
        (widget) => widget is Text &&
            widget.textSpan?.toPlainText().contains(question.question) == true,
      );
      expect(questionFinder, findsOneWidget);
      final questionText = tester.widget<Text>(questionFinder);
      final spans = (questionText.textSpan! as TextSpan).children!;
      final stem = spans.whereType<TextSpan>().singleWhere(
        (span) => span.text == question.question,
      );
      expect(stem.style?.fontSize, 17);
      expect(stem.style?.fontWeight, FontWeight.w600);
      final optionFinder = find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == question.optionA,
      );
      expect(optionFinder, findsOneWidget);
      final option = tester.widget<Text>(optionFinder);
      expect(option.style?.fontSize, 16);
      expect(option.style?.height, 1.375);
      expect(option.maxLines, isNull);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('strict options toggle without moving the next question', (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => Column(
        children: [
          QuizQuestionCard(question: q, index: 0, total: 2,
            selectedOption: selected, isFunMode: false, revealed: false,
            onSelectOption: (value) => setState(() => selected = value)),
          const Text('Next question'),
        ],
      ),
    ))));
    final option = tester.getTopLeft(find.text('Four'));
    final next = tester.getTopLeft(find.text('Next question'));
    expect(find.text('Clear selection'), findsNothing);
    expect(tester.getTopLeft(find.text('Next question')).dy -
      tester.getBottomLeft(find.text('Six')).dy, lessThan(36));
    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(tester.getTopLeft(find.text('Four')), option);
    expect(tester.getTopLeft(find.text('Next question')), next);
    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(selected, 0);
    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('Clear selection'), findsNothing);
    expect(tester.getTopLeft(find.text('Next question')), next);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fun mode still locks an answered question', (tester) async {
    var taps = 0;
    int? selected;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => QuizQuestionCard(
        question: q, index: 0, total: 1,
        selectedOption: selected, isFunMode: true, revealed: true,
        onSelectOption: (value) => setState(() {
          taps++;
          selected = value;
        }),
      ),
    ))));
    await tester.tap(find.text('Four'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Four'));
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attempt row spans the card and arrow aligns with title', (tester) async {
    const title = 'A longer technical English quiz title for revision';
    await tester.pumpWidget(MaterialApp(theme: appTheme(Brightness.dark), home: Scaffold(body: Center(
      child: SizedBox(width: 320, child: SectionCard(
        fullWidthRows: true, icon: Icons.history, title: 'Recent Attempts',
        children: [SectionCardRows(children: [QuizAttemptRow(
          attempt: const QuizAttemptRecord(quizId: 'a', quizTitle: title, subject: 'English',
            mode: 'test', score: 0, total: 10, completedAtIso: '2026-12-15T08:20:00'),
          onTap: () {},
        )])],
      )),
    ))));
    expect(tester.widget<Text>(find.text(title)).style, materialListTitleStyle(tester.element(find.text(title))));
    final row = find.byType(QuizAttemptRow);
    final card = find.byType(Card);
    expect(tester.getRect(row).left, closeTo(tester.getRect(card).left, 0.1));
    expect(tester.getRect(row).right, closeTo(tester.getRect(card).right, 0.1));
    expect(tester.getRect(row).bottom, closeTo(tester.getRect(card).bottom, 0.1));
    expect(tester.getCenter(find.byIcon(Icons.chevron_right)).dy,
      closeTo(tester.getCenter(find.text(title)).dy, 0.1));
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    final details = find.textContaining('0/10 (0%)');
    expect(tester.widget<Text>(details).maxLines, 1);
    expect(tester.takeException(), isNull);
  });

  test('storage totals and clearing are scoped to current account', () async {
    final root = await Directory.systemTemp.createTemp('storage-test-');
    addTearDown(() => root.delete(recursive: true));
    final a = OfflinePdfService(userId: 'a', documents: () async => root, temporary: () async => root);
    final b = OfflinePdfService(userId: 'b', documents: () async => root, temporary: () async => root);
    final folder = Directory(p.join(root.path, 'offline_notes', a.scope))..createSync(recursive: true);
    final other = Directory(p.join(root.path, 'offline_notes', b.scope))..createSync(recursive: true);
    File(p.join(folder.path, 'free.pdf')).writeAsBytesSync(List.filled(100, 1));
    File(p.join(folder.path, 'paid.npdf')).writeAsBytesSync(List.filled(200, 1));
    File(p.join(folder.path, 'index.json')).writeAsStringSync('[]');
    final otherFile = File(p.join(other.path, 'other.pdf'))..writeAsBytesSync([1]);
    final temporary = await a.temporaryDirectory();
    final cached = File(p.join(temporary.path, 'cached.pdf'))..writeAsBytesSync([2]);
    expect(await a.storageUsage(), (count: 2, bytes: 300));
    expect(await b.storageUsage(), (count: 1, bytes: 1));
    OfflinePdfService.downloadProgress.value = {'active': null};
    try {
      await expectLater(a.clearOfflineNotes(), throwsA(anything));
      expect(await a.storageUsage(), (count: 2, bytes: 300));
    } finally {
      OfflinePdfService.downloadProgress.value = const {};
    }
    await a.clearOfflineNotes();
    expect(await a.storageUsage(), (count: 0, bytes: 0));
    expect(await a.listOfflineNotes(), isEmpty);
    expect(otherFile.existsSync(), true);
    expect(cached.existsSync(), true);
  });
}
