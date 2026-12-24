import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notesnav_app/core/utils/account_scope.dart';
import 'package:notesnav_app/models/note_models.dart';
import 'package:notesnav_app/services/quiz_attempt_service.dart';
import 'package:notesnav_app/services/quiz_attempt_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

QuizAttemptRecord record(String title) => QuizAttemptRecord(
  quizId: 'q', quizTitle: title, subject: 'CSE', mode: 'test', score: 1,
  total: 1, completedAtIso: '2026-12-17T12:00:00',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late FileQuizAttemptStore store;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('notesnav_quiz_history_');
    store = FileQuizAttemptStore(directoryProvider: () async => directory);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async => directory.delete(recursive: true));

  test('migrates only scoped legacy attempts once, newest first', () async {
    final scope = accountStorageScope('a');
    final key = 'notesnav_quiz_attempts_v2:$scope';
    final unrelated = 'notesnav_quiz_attempts_v1';
    SharedPreferences.setMockInitialValues({
      key: jsonEncode([record('new').toJson(), record('old').toJson()]),
      unrelated: jsonEncode([record('unknown owner').toJson()]),
    });
    final a = QuizAttemptService(userId: 'a', store: store);
    expect((await a.getAttempts()).map((r) => r.quizTitle), ['new', 'old']);
    expect(await QuizAttemptService(userId: 'b', store: store).getAttempts(), isEmpty);
    expect(await QuizAttemptService(store: store).getAttempts(), isEmpty);
    await a.saveAttempt(record('fresh'));
    expect((await QuizAttemptService(userId: 'a', store: store).getAttempts()).map((r) => r.quizTitle),
      ['fresh', 'new', 'old']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(unrelated), isNotNull);
    expect(prefs.getString(key), isNull);
    await a.clearAttempts();
    expect(await a.getAttempts(), isEmpty);
  });

  test('retains more than 50 attempts and serializes across instances', () async {
    final a = QuizAttemptService(userId: 'a', store: store);
    await Future.wait([
      for (var i = 0; i < 55; i++)
        QuizAttemptService(userId: 'a', store: store).saveAttempt(record('attempt $i')),
    ]);
    final copy = QuizAttemptService(userId: 'a',
      store: FileQuizAttemptStore(directoryProvider: () async => directory));
    final attempts = await copy.getAttempts();
    expect(attempts.length, 55);
    expect(attempts.first.quizTitle, 'attempt 54');
    expect(attempts.last.quizTitle, 'attempt 0');
    await QuizAttemptService(userId: 'b', store: store).saveAttempt(record('B'));
    await a.clearAttempts();
    expect(await a.getAttempts(), isEmpty);
    expect((await QuizAttemptService(userId: 'b', store: store).getAttempts()).single.quizTitle, 'B');
  });

  test('a partial journal append does not erase valid history', () async {
    final a = QuizAttemptService(userId: 'a', store: store);
    await a.saveAttempt(record('before'));
    final journal = File('${directory.path}/quiz_attempts_v3/${a.scope}.jsonl');
    await journal.writeAsString('{"quizId":"partial', mode: FileMode.append);
    await a.saveAttempt(record('after'));
    expect((await a.getAttempts()).map((r) => r.quizTitle), ['after', 'before']);
  });
}
