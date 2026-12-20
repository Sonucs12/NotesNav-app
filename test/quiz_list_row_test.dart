import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/ui/widgets/list_row_style.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/widgets/quiz_list_row.dart';
import 'package:notesnav_app/ui/widgets/note_tile.dart';

void main() {
  testWidgets('PDF titles use a slightly smaller higher contrast variant of quiz titles', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        themeAnimationDuration: Duration.zero,
        home: Scaffold(body: Column(children: [
          QuizListRow(
            quiz: const QuizMetadata(id: 'q', title: 'CN 2024 PYQs MCQ',
              totalQuestions: 10, durationMinutes: 10),
            onTap: () {},
          ),
          CompactNoteRow(
            leading: const Icon(Icons.picture_as_pdf),
            title: 'Computer Networks Unit 1',
            trailing: const Icon(Icons.download),
            onTap: () {},
          ),
        ])),
      ));
      await tester.pumpAndSettle();
      final quizStyle = tester.widget<Text>(find.text('CN 2024 PYQs MCQ')).style;
      final pdfStyle = tester.widget<Text>(find.text('Computer Networks Unit 1')).style;
      final context = tester.element(find.text('Computer Networks Unit 1'));
      expect(quizStyle, materialListTitleStyle(context));
      expect(pdfStyle, pdfListTitleStyle(context));
      expect(pdfStyle?.fontSize, 15);
      expect(pdfStyle?.color, Theme.of(context).colorScheme.onSurface);
      expect(pdfStyle?.fontWeight, quizStyle?.fontWeight);
      expect(pdfStyle?.height, quizStyle?.height);
      expect(pdfStyle?.letterSpacing, 0);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('compact quiz row shows only title and subject and opens quiz', (tester) async {
    var opened = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Center(
      child: SizedBox(width: 280, child: QuizListRow(
        quiz: const QuizMetadata(id: 'q', title: 'Artificial Intelligence Unit 1',
          subject: 'Artificial Intelligence', totalQuestions: 20, durationMinutes: 15),
        onTap: () => opened = true,
      )),
    ))));
    expect(find.byIcon(Icons.menu_book_outlined), findsOneWidget);
    expect(find.text('Artificial Intelligence Unit 1'), findsOneWidget);
    expect(find.text('Artificial Intelligence'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Artificial Intelligence Unit 1')).style?.fontWeight, FontWeight.w400);
    expect(tester.widget<Text>(find.text('Artificial Intelligence Unit 1')).style?.height, listRowTitleHeight);
    expect(tester.widget<Text>(find.text('Artificial Intelligence Unit 1')).style?.fontFamily, 'sans-serif-medium');
    expect(find.text('20 questions • 15 min • Medium'), findsNothing);
    expect(find.byType(Text), findsNWidgets(2));
    await tester.tap(find.text('Artificial Intelligence Unit 1'));
    expect(opened, isTrue);
    expect(tester.takeException(), isNull);
  });
}
