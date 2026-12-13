import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/note_models.dart';

class QuizAttemptService {
  static const _key = 'notesnav_quiz_attempts_v1';
  static const _max = 50;

  Future<List<QuizAttemptRecord>> getAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(QuizAttemptRecord.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveAttempt(QuizAttemptRecord attempt) async {
    final existing = (await getAttempts()).toList();
    existing.insert(0, attempt);
    final trimmed = existing.take(_max).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
