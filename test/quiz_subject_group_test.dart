import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/features/quiz/quiz_utils.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/ui/widgets/quiz_list_row.dart';

QuizMetadata q(String id, String subject) =>
    QuizMetadata(id: id, title: 'Quiz $id', subject: subject);

void main() {
  test('groups quizzes by subject, merges spelling variants, Other goes last', () {
    final groups = groupQuizzesBySubject([
      q('1', 'Computer Networks'), q('2', 'Computer Network'), q('3', 'Computer Network'),
      q('4', 'COA'), q('5', ''), q('6', 'DAA'), q('7', ' coa '),
    ]);
    expect(groups.map((g) => g.name), ['COA', 'Computer Network', 'DAA', 'Other']);
    expect(groups.map((g) => g.quizzes.length), [2, 3, 1, 1]);
  });

  test('empty list gives no groups', () => expect(groupQuizzesBySubject(const []), isEmpty));

  testWidgets('subject row uses the quiz row style and shows the quiz count', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      QuizListRow.subject(name: 'COA', count: 4, onTap: () => tapped = true),
      QuizListRow.subject(name: 'DAA', count: 1, onTap: () {}),
    ]))));
    expect(find.text('4 quizzes'), findsOneWidget);
    expect(find.text('1 quiz'), findsOneWidget);
    await tester.tap(find.text('COA'));
    expect(tapped, isTrue);
  });
}
