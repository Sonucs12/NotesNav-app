import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/utils/account_scope.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/quiz_attempt_service.dart';
import 'package:notesnav_app/services/quiz_attempt_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

QuizAttemptRecord record(String title) => QuizAttemptRecord(
  quizId: title, quizTitle: title, subject: 'CSE', mode: 'test',
  score: 2, total: 1, completedAtIso: '2026-12-17T12:00:00');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('guest and account histories are isolated; legacy history stays unassigned', () async {
    final legacy = jsonEncode([record('Legacy').toJson()]);
    SharedPreferences.setMockInitialValues({'notesnav_quiz_attempts_v1': legacy});
    final guest = QuizAttemptService(store: PreferencesQuizAttemptStore());
    final a = QuizAttemptService(userId: 'account-a', store: PreferencesQuizAttemptStore());
    final b = QuizAttemptService(userId: 'account-b', store: PreferencesQuizAttemptStore());
    expect(guest.scope, 'guest');
    expect(a.scope, accountStorageScope('account-a'));
    expect(a.scope, isNot(b.scope));
    expect(a.scope, isNot(guest.scope));
    expect(await guest.getAttempts(), isEmpty);
    expect(await a.getAttempts(), isEmpty);
    await guest.saveAttempt(record('Guest'));
    await a.saveAttempt(record('A'));
    await b.saveAttempt(record('B'));
    expect((await QuizAttemptService(store: PreferencesQuizAttemptStore()).getAttempts()).single.quizTitle, 'Guest');
    expect((await QuizAttemptService(userId: 'account-a', store: PreferencesQuizAttemptStore()).getAttempts()).single.quizTitle, 'A');
    expect((await b.getAttempts()).single.quizTitle, 'B');
    await a.clearAttempts();
    expect(await a.getAttempts(), isEmpty);
    expect((await guest.getAttempts()).single.quizTitle, 'Guest');
    expect((await b.getAttempts()).single.quizTitle, 'B');
    expect((await SharedPreferences.getInstance()).getString('notesnav_quiz_attempts_v1'), legacy);
  });

  test('concurrent writes to the same scope retain both attempts', () async {
    SharedPreferences.setMockInitialValues({});
    final a = QuizAttemptService(userId: 'a', store: PreferencesQuizAttemptStore());
    await Future.wait([
      a.saveAttempt(record('First')),
      QuizAttemptService(userId: 'a', store: PreferencesQuizAttemptStore()).saveAttempt(record('Second')),
    ]);
    expect((await a.getAttempts()).map((r) => r.quizTitle), ['Second', 'First']);
    expect(await QuizAttemptService(store: PreferencesQuizAttemptStore()).getAttempts(), isEmpty);
  });
}
