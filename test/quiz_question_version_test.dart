import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/features/quiz/models/versioned_quiz.dart';

QuizQuestionItem question(String text, {String id = '', String correct = 'A'}) {
  final q = QuizQuestionItem(question: text, optionA: 'One', optionB: 'Two',
    optionC: 'Three', optionD: 'Four', correct: correct);
  return id.isEmpty ? q : IdentifiedQuizQuestion(id, q);
}

void main() {
  test('keys are independent of position, including legacy content IDs', () {
    final first = question('First', id: 'server-1');
    final second = question('Second');
    final keys = quizQuestionKeys([first, second]);
    expect(quizQuestionKeys([second, first]), keys.reversed.toList());
    expect(quizQuestionKeys([second, second]).toSet().length, 2);
    expect(quizQuestionVersion([first, second]), isNot(quizQuestionVersion([second, first])));
    expect(quizQuestionVersion([first]), isNot(quizQuestionVersion([question('First', id: 'server-1', correct: 'B')])));
  });

  test('submitted content and selected answer remain exact after catalog changes', () {
    final original = [question('First', id: 'one'), question('Second')];
    final selected = {quizQuestionKeys(original)[0]: 0, quizQuestionKeys(original)[1]: 1};
    final attempt = VersionedQuizAttempt(quizId: 'q', quizTitle: 'Quiz', subject: 'CSE',
      mode: 'test', score: 1, total: 2, completedAtIso: '2026-12-17',
      version: quizQuestionVersion(original), selectedAnswers: selected, questions: original);
    final saved = decodeQuizAttempt(jsonDecode(jsonEncode(attempt.toJson())) as Map<String, dynamic>);
    expect(saved.hasVersionedReview, isTrue);
    expect(saved.questionSnapshot.map((q) => q.question), ['First', 'Second']);
    expect(saved.questionAnswers, selected);
    final edited = [question('Second'), question('First edited', id: 'one', correct: 'D')];
    expect(saved.quizVersion, isNot(quizQuestionVersion(edited)));
    expect(saved.questionSnapshot.first.correct, 'A');
  });

  test('old index-only attempts preserve scores but cannot prove question version', () {
    final old = decodeQuizAttempt({
      'quizId': 'q', 'score': 2, 'total': 3, 'answers': {'0': 1},
    });
    expect(old.hasVersionedReview, isFalse);
    expect(old.answers, {'0': 1});
    expect(old.score, 2);
  });
}
