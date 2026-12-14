import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/quiz_attempt_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';

class QuizPlayScreen extends StatefulWidget {
  const QuizPlayScreen({
    super.key,
    required this.quiz,
    required this.mode,
    required this.repo,
    required this.attempts,
    required this.onCompleted,
  });

  final QuizMetadata quiz;
  final String mode; // 'test' | 'fun'
  final NotesRepository repo;
  final QuizAttemptService attempts;
  final VoidCallback onCompleted;

  @override
  State<QuizPlayScreen> createState() => _QuizPlayScreenState();
}

class _QuizPlayScreenState extends State<QuizPlayScreen> {
  List<QuizQuestionItem> _questions = const [];
  bool _loading = true;
  int _current = 0;
  final Map<int, int> _selected = {};
  bool _submitted = false;
  int _secondsLeft = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repo.getQuizQuestions(widget.quiz.id);
      if (!mounted) return;
      setState(() {
        _questions = list;
        _loading = false;
        _secondsLeft = widget.quiz.durationMinutes * 60;
      });
      widget.repo.incrementQuizPlayCount(widget.quiz.id);
      if (widget.mode == 'test' && list.isNotEmpty) {
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted || _submitted) return;
          if (_secondsLeft <= 1) {
            _finishQuiz();
          } else {
            setState(() => _secondsLeft--);
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showMessage(context, 'Could not load quiz questions. Try again.', error: true);
      }
    }
  }

  Future<void> _finishQuiz() async {
    if (_submitted) return;
    _timer?.cancel();
    var score = 0;
    for (var i = 0; i < _questions.length; i++) {
      if (_selected[i] == _questions[i].correctIndex) score++;
    }
    setState(() => _submitted = true);
    try {
      await widget.attempts.saveAttempt(
      QuizAttemptRecord(
        quizId: widget.quiz.id,
        quizTitle: widget.quiz.title,
        subject: widget.quiz.subject,
        mode: widget.mode,
        score: score,
        total: _questions.length,
        completedAtIso: DateTime.now().toIso8601String(),
      ),
    );
      if (mounted) widget.onCompleted();
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not save your quiz result.');
    }
  }

  String _formatClock(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.quiz.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.mode == 'test' && !_submitted && _questions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: Chip(
                  avatar: const Icon(Icons.timer_outlined, size: 16),
                  label: Text(_formatClock(_secondsLeft)),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const PageBody(
              title: 'Loading Quiz',
              subtitle: 'Preparing questions...',
              children: [
                SkeletonBox(height: 8, radius: 8),
                SkeletonSectionList(count: 4),
              ],
            )
          : _questions.isEmpty
              ? const EmptyState(Icons.quiz_outlined, 'No questions found in this quiz.')
              : _submitted
                  ? _buildResult(colors)
                  : _buildQuestion(colors),
    );
  }

  Widget _buildQuestion(ColorScheme colors) {
    final q = _questions[_current];
    final chosen = _selected[_current];
    final isFun = widget.mode == 'fun';
    final showFeedback = isFun && chosen != null;

    return PageBody(
      title: 'Question ${_current + 1} of ${_questions.length}',
      subtitle: widget.quiz.subject.isNotEmpty ? widget.quiz.subject : 'Quiz',
      children: [
        LinearProgressIndicator(
          value: (_current + 1) / _questions.length,
          borderRadius: BorderRadius.circular(8),
        ),
        SectionCard(
          icon: Icons.help_outline,
          title: q.question,
          children: [
            ...List.generate(q.options.length, (i) {
              final opt = q.options[i];
              final isSelected = chosen == i;
              final isCorrect = i == q.correctIndex;
              Color? tileColor;
              if (showFeedback) {
                if (isCorrect) tileColor = colors.primaryContainer;
                else if (isSelected) tileColor = colors.errorContainer;
              } else if (isSelected) {
                tileColor = colors.secondaryContainer;
              }

              return Card(
                color: tileColor ?? colors.surfaceContainerHighest,
                child: ListTile(
                  leading: CircleAvatar(
                    radius: 14,
                    child: Text(String.fromCharCode(65 + i)),
                  ),
                  title: Text(opt),
                  onTap: () {
                    if (showFeedback) return;
                    setState(() => _selected[_current] = i);
                  },
                ),
              );
            }),
            if (showFeedback && q.explanation.isNotEmpty)
              Card(
                color: colors.surfaceContainerLowest,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('Explanation: ${q.explanation}'),
                ),
              ),
          ],
        ),
        Row(
          spacing: 12,
          children: [
            if (_current > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: () => setState(() => _current--),
                  child: const Text('Previous'),
                ),
              ),
            Expanded(
              child: FilledButton(
                onPressed: _current < _questions.length - 1
                    ? () => setState(() => _current++)
                    : _finishQuiz,
                child: Text(
                  _current < _questions.length - 1 ? 'Next' : 'Finish Quiz',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildResult(ColorScheme colors) {
    var score = 0;
    for (var i = 0; i < _questions.length; i++) {
      if (_selected[i] == _questions[i].correctIndex) score++;
    }
    final pct = ((score / _questions.length) * 100).round();

    return PageBody(
      title: 'Quiz Completed',
      subtitle: widget.quiz.title,
      children: [
        SectionCard(
          icon: Icons.emoji_events_outlined,
          title: 'Your Score: $score / ${_questions.length} ($pct%)',
          children: [
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Quizzes'),
            ),
          ],
        ),
      ],
    );
  }
}
