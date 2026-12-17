import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/account_scope.dart';
import '../models/note_models.dart';

/// Each service is bound to one immutable account, including the guest.
class QuizAttemptService {
  QuizAttemptService({this.userId});
  final String? userId;
  String get scope => accountStorageScope(userId);
  String get _key => 'notesnav_quiz_attempts_v2:$scope';
  static const _max = 50;
  static final _pending = <String, Future<void>>{};

  // The old v1 key contains records with unknown owners. Never read, delete
  // or migrate those records into any account automatically.
  Future<List<QuizAttemptRecord>> getAttempts() async {
    await _pending[_key];
    final prefs = await SharedPreferences.getInstance();
    return _read(prefs);
  }

  List<QuizAttemptRecord> _read(SharedPreferences prefs) {
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>()
          .map(QuizAttemptRecord.fromJson).toList();
    } catch (_) { return const []; }
  }

  // Serialize writes for the same scope, even across different instances.
  Future<void> _write(Future<void> Function() action) {
    final prior = _pending[_key] ?? Future<void>.value();
    final task = prior.then((_) => action());
    final settled = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    _pending[_key] = settled;
    unawaited(settled.then((_) {
      if (identical(_pending[_key], settled)) _pending.remove(_key);
    }));
    return task;
  }

  Future<void> saveAttempt(QuizAttemptRecord attempt) => _write(() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = _read(prefs).toList()..insert(0, attempt);
    final saved = await prefs.setString(_key,
      jsonEncode(existing.take(_max).map((e) => e.toJson()).toList()));
    if (!saved) throw StateError('Could not save quiz history.');
  });

  Future<void> clearAttempts() => _write(() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.remove(_key)) throw StateError('Could not clear quiz history.');
  });
}
