import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/notes_repository.dart';
import 'package:notesnav_app/services/quiz_attempt_service.dart';
import 'package:notesnav_app/ui/screens/quiz_play_screen.dart';

class _Repo implements NotesRepository {
  @override
  Future<List<QuizQuestionItem>> getQuizQuestions(String quizId, {bool refresh = false}) async =>
    List.generate(30, (i) => QuizQuestionItem(
      question: 'Unique question ${i + 1}: ${List.filled(i % 4 + 1, 'variable length content').join(' ')}',
      optionA: 'Option A', optionB: 'Option B', optionC: 'Option C',
      optionD: 'Option D', correct: 'A',
    ));
  @override
  Future<void> incrementQuizPlayCount(String quizId) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('palette scrolls to a distant lazy question and back', (tester) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: QuizPlayScreen(
      quiz: const QuizMetadata(id: 'q', title: 'Navigation test', totalQuestions: 30),
      mode: 'test', repo: _Repo(), attempts: QuizAttemptService(), onCompleted: () {},
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unique question 25:', findRichText: true), findsNothing);
    await tester.tap(find.text('0/30 Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('25'));
    await tester.tap(find.text('25'));
    await tester.pumpAndSettle();
    final target = find.textContaining('Unique question 25:', findRichText: true);
    expect(target.hitTestable(), findsOneWidget);
    await tester.tap(find.text('0/30 Done'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('2'));
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unique question 2:', findRichText: true).hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
