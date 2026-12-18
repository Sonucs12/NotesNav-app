import 'package:flutter/material.dart';

import '../../models/note_models.dart';

const int quizMarksPerQuestion = 2;
const int quizUrgentSeconds = 120;

enum QuizFilterStatus { all, correct, wrong, unanswered }

class QuizAward {
  const QuizAward({
    required this.title,
    required this.badge,
    required this.description,
    required this.color,
  });

  final String title;
  final String badge;
  final String description;
  final Color color;
}

QuizAward getQuizAward(int percentage) {
  if (percentage >= 90) {
    return const QuizAward(
      title: 'Quiz Master! 🏆',
      badge: 'Mastery Award',
      description: 'Outstanding precision! You mastered nearly every question.',
      color: Color(0xFFF59E0B),
    );
  }
  if (percentage >= 75) {
    return const QuizAward(
      title: 'Scholar Star! ⭐',
      badge: 'Honor Award',
      description: 'Excellent performance! Solid conceptual understanding.',
      color: Color(0xFF10B981),
    );
  }
  if (percentage >= 50) {
    return const QuizAward(
      title: 'Good Effort! 🎯',
      badge: 'Achiever Award',
      description: 'Well done! Review the missed questions to push for top rank.',
      color: Color(0xFF3B82F6),
    );
  }
  return const QuizAward(
    title: 'Keep Practicing! 🚀',
    badge: 'Explorer Award',
    description: 'Great start! Review the explanations below and try another attempt.',
    color: Color(0xFFF43F5E),
  );
}

class QuizAnswerSummary {
  const QuizAnswerSummary({
    required this.correctCount,
    required this.wrongCount,
    required this.unansweredCount,
    required this.score,
    required this.totalMarks,
    required this.percentage,
    required this.accuracy,
  });

  final int correctCount;
  final int wrongCount;
  final int unansweredCount;
  final int score;
  final int totalMarks;
  final int percentage;
  final int accuracy;
}

QuizAnswerSummary summarizeQuizAnswers(
  List<QuizQuestionItem> questions,
  Map<int, int> selected, {
  int marksPerQuestion = quizMarksPerQuestion,
}) {
  var correct = 0;
  var wrong = 0;
  for (var i = 0; i < questions.length; i++) {
    final pick = selected[i];
    if (pick == null) continue;
    if (pick == questions[i].correctIndex) {
      correct++;
    } else {
      wrong++;
    }
  }
  final total = questions.length;
  final unanswered = (total - correct - wrong).clamp(0, total);
  final score = correct * marksPerQuestion;
  final totalMarks = total * marksPerQuestion;
  final pct = totalMarks > 0 ? ((score / totalMarks) * 100).round() : 0;
  final attempted = correct + wrong;
  final accuracy = attempted > 0 ? ((correct / attempted) * 100).round() : 0;

  return QuizAnswerSummary(
    correctCount: correct,
    wrongCount: wrong,
    unansweredCount: unanswered,
    score: score,
    totalMarks: totalMarks,
    percentage: pct,
    accuracy: accuracy,
  );
}

/// Round up partial seconds so the clock never displays zero before expiry.
int quizRemainingSeconds(DateTime deadline, DateTime now) {
  final remaining = deadline.difference(now).inMicroseconds;
  if (remaining <= 0) return 0;
  return (remaining + Duration.microsecondsPerSecond - 1) ~/ Duration.microsecondsPerSecond;
}

String formatQuizClock(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  final m = (clamped ~/ 60).toString().padLeft(2, '0');
  final s = (clamped % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String formatQuizDurationSpent(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  final m = clamped ~/ 60;
  final s = clamped % 60;
  return m > 0 ? '${m}m ${s}s' : '${s}s';
}

String _norm(String? s) => s?.trim().toLowerCase() ?? '';

String _extractNumber(String? s) {
  final m = RegExp(r'\d+').firstMatch(s ?? '');
  return m?.group(0) ?? _norm(s);
}

bool isQuizSemesterMatch(String? quizSem, String? profSem) {
  final q = _norm(quizSem);
  final p = _norm(profSem);
  if (q.isEmpty || p.isEmpty) return false;
  if (q == p) return true;
  final qNum = _extractNumber(quizSem);
  return qNum.isNotEmpty && qNum == _extractNumber(profSem);
}

bool isQuizBranchMatch(String? quizBranch, String? profBranch) {
  final qb = _norm(quizBranch);
  if (qb.isEmpty) return true;
  if (qb.contains('common') || qb.contains('all')) return true;
  final pb = _norm(profBranch);
  if (pb.isEmpty) return false;
  return qb.contains(pb) || pb.contains(qb);
}

bool matchesQuizProfile(QuizMetadata quiz, UserProfileData profile) {
  final hasSem = profile.semester.trim().isNotEmpty;
  final hasBranch = profile.branch.trim().isNotEmpty;
  if (!hasSem && !hasBranch) return true;
  final semOk = !hasSem || isQuizSemesterMatch(quiz.semester, profile.semester);
  final brOk = !hasBranch || isQuizBranchMatch(quiz.branch, profile.branch);
  return semOk && brOk;
}

Map<String, QuizAttemptRecord> bestAttemptByQuizId(
  List<QuizAttemptRecord> attempts,
) {
  final best = <String, QuizAttemptRecord>{};
  for (final att in attempts) {
    final prev = best[att.quizId];
    if (prev == null || att.resolvedPercentage > prev.resolvedPercentage) {
      best[att.quizId] = att;
    }
  }
  return best;
}

String formatAttemptDate(String iso) {
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return 'Recently';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $hour12:$min $ampm';
}
