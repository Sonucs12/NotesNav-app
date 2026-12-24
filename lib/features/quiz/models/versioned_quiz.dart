import 'dart:convert';
import 'package:crypto/crypto.dart';

import '../../../models/note_models.dart';

/// Extends the existing quiz model without changing shared note/payment models.
/// Server IDs survive cache round-trips; older catalogs use content fingerprints.
class IdentifiedQuizQuestion extends QuizQuestionItem {
  IdentifiedQuizQuestion(this.questionId, QuizQuestionItem question)
      : super(question: question.question, optionA: question.optionA,
          optionB: question.optionB, optionC: question.optionC, optionD: question.optionD,
          correct: question.correct, explanation: question.explanation);

  final String questionId;

  @override
  Map<String, dynamic> toJson() => {...super.toJson(), 'id': questionId};
}

QuizQuestionItem parseQuizQuestion(Map<String, dynamic> data) {
  final question = QuizQuestionItem.fromMap(data);
  final id = data['id'] ?? data['questionId'];
  return id is String && id.trim().isNotEmpty
      ? IdentifiedQuizQuestion(id.trim(), question) : question;
}

QuizQuestionItem _snapshotQuestion(Map<String, dynamic> data) {
  // Snapshots are lossless; don't normalize the actual text or options.
  final question = QuizQuestionItem(question: data['question'] as String,
    optionA: data['optionA'] as String, optionB: data['optionB'] as String,
    optionC: data['optionC'] as String, optionD: data['optionD'] as String,
    correct: data['correct'] as String, explanation: data['explanation'] as String? ?? '');
  final id = data['id'];
  return id is String && id.isNotEmpty ? IdentifiedQuizQuestion(id, question) : question;
}

String _stableId(QuizQuestionItem question) {
  if (question is IdentifiedQuizQuestion) return 'id:${question.questionId}';
  return 'content:${sha256.convert(utf8.encode(jsonEncode([
    question.question, ...question.options, question.correct, question.explanation,
  ])))}';
}

/// Distinct duplicate questions cannot overwrite one another.
List<String> quizQuestionKeys(List<QuizQuestionItem> questions) {
  final counts = <String, int>{};
  return [for (final question in questions) _questionKey(question, counts)];
}

String _questionKey(QuizQuestionItem question, Map<String, int> counts) {
  final id = _stableId(question);
  final occurrence = counts.update(id, (n) => n + 1, ifAbsent: () => 0);
  return jsonEncode([id, occurrence]);
}

/// Ordered content fingerprint: edits and reordering create a new version.
String quizQuestionVersion(List<QuizQuestionItem> questions) =>
    sha256.convert(utf8.encode(jsonEncode(questions.map((q) => q.toJson()).toList()))).toString();

/// A submitted attempt is its own immutable question set. Existing callers
/// continue to consume QuizAttemptRecord's score and summary fields.
class VersionedQuizAttempt extends QuizAttemptRecord {
  VersionedQuizAttempt({
    required super.quizId, required super.quizTitle, required super.subject,
    required super.mode, required super.score, required super.total,
    required super.completedAtIso, super.semester, super.branch, super.university,
    super.marksPerQuestion, super.totalMarks, super.percentage, super.correctCount,
    super.wrongCount, super.unansweredCount, super.timeSpentSeconds,
    required this.version, required Map<String, int> selectedAnswers,
    required List<QuizQuestionItem> questions,
  }) : selectedAnswers = Map.unmodifiable(selectedAnswers),
       questions = List.unmodifiable(questions);

  final String version;
  final Map<String, int> selectedAnswers;
  final List<QuizQuestionItem> questions;

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'quizVersion': version,
    'questionAnswers': selectedAnswers,
    'questionSnapshot': questions.map((q) => q.toJson()).toList(),
  };
}

/// One codec for both v2 historical rows and versioned rows.
QuizAttemptRecord decodeQuizAttempt(Map<String, dynamic> json) {
  final base = QuizAttemptRecord.fromJson(json);
  final version = json['quizVersion'];
  if (version is! String || version.isEmpty) return base;
  final rawQuestions = json['questionSnapshot'];
  final rawAnswers = json['questionAnswers'];
  final questions = <QuizQuestionItem>[];
  if (rawQuestions is List) {
    try {
      for (final row in rawQuestions) {
        questions.add(_snapshotQuestion(Map<String, dynamic>.from(row as Map)));
      }
    } catch (_) {
      // Retain the score even when its optional snapshot is incomplete.
      questions.clear();
    }
  }
  final answers = <String, int>{};
  if (rawAnswers is Map) {
    for (final entry in rawAnswers.entries) {
      final value = entry.value;
      if (entry.key is String && value is int && value >= 0 && value <= 3) {
        answers[entry.key as String] = value;
      }
    }
  }
  return VersionedQuizAttempt(quizId: base.quizId, quizTitle: base.quizTitle,
    subject: base.subject, mode: base.mode, score: base.score, total: base.total,
    completedAtIso: base.completedAtIso, semester: base.semester, branch: base.branch,
    university: base.university, marksPerQuestion: base.marksPerQuestion,
    totalMarks: base.totalMarks, percentage: base.percentage, correctCount: base.correctCount,
    wrongCount: base.wrongCount, unansweredCount: base.unansweredCount,
    timeSpentSeconds: base.timeSpentSeconds, version: version,
    selectedAnswers: answers, questions: questions);
}

extension QuizAttemptVersion on QuizAttemptRecord {
  String get quizVersion {
    final attempt = this;
    return attempt is VersionedQuizAttempt ? attempt.version : '';
  }

  Map<String, int> get questionAnswers {
    final attempt = this;
    return attempt is VersionedQuizAttempt ? attempt.selectedAnswers : const {};
  }

  List<QuizQuestionItem> get questionSnapshot {
    final attempt = this;
    return attempt is VersionedQuizAttempt ? attempt.questions : const [];
  }

  bool get hasVersionedReview => quizVersion.isNotEmpty &&
      questionSnapshot.length == total &&
      quizQuestionVersion(questionSnapshot) == quizVersion;
}
