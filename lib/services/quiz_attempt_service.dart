import 'dart:async';

import '../core/utils/account_scope.dart';
import '../models/note_models.dart';
import 'quiz_attempt_store.dart';

/// Account-safe facade. Reads, migrations and writes for a scope are serialized
/// even across different service instances.
class QuizAttemptService {
  QuizAttemptService({this.userId, QuizAttemptStore? store})
      : _store = store ?? FileQuizAttemptStore();

  final String? userId;
  final QuizAttemptStore _store;
  String get scope => accountStorageScope(userId);
  static final _pending = <String, Future<void>>{};

  Future<T> _serial<T>(Future<T> Function() action) {
    final key = scope;
    final prior = _pending[key] ?? Future<void>.value();
    final task = prior.then((_) => action());
    final settled = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _pending[key] = settled;
    unawaited(settled.then((_) {
      if (identical(_pending[key], settled)) _pending.remove(key);
    }));
    return task;
  }

  Future<List<QuizAttemptRecord>> getAttempts() =>
      _serial(() => _store.read(scope));

  Future<void> saveAttempt(QuizAttemptRecord attempt) =>
      _serial(() => _store.append(scope, attempt));

  Future<void> clearAttempts() =>
      _serial(() => _store.clear(scope));
}
