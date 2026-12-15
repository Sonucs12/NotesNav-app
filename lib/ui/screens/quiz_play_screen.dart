import 'dart:async';

import 'package:flutter/material.dart';
import '../../features/quiz/quiz_vibration.dart';

import '../../features/quiz/quiz_utils.dart';
import '../../features/quiz/screens/quiz_result_screen.dart';
import '../../features/quiz/widgets/quiz_palette_sheet.dart';
import '../../features/quiz/widgets/quiz_question_card.dart';
import '../../features/quiz/widgets/quiz_sprinkles.dart';
import '../../features/quiz/widgets/quiz_submit_sheet.dart';
import '../../models/note_models.dart';
import '../../services/notes_repository.dart';
import '../../services/quiz_attempt_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';
import '../widgets/page_body.dart';
import '../widgets/skeleton.dart';
import '../widgets/ui_spacing.dart';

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
  List<GlobalKey> _questionKeys = const [];
  bool _loading = true;
  bool _viewAll = true;
  int _current = 0;
  final Map<int, int> _selected = {};
  final Map<int, bool> _revealed = {};
  final List<Timer> _revealTimers = [];
  int _sprinkleBurst = 0;
  QuizAttemptRecord? _submittedAttempt;
  int _secondsLeft = 0;
  DateTime _startedAt = DateTime.now();
  Timer? _timer;

  bool get _isFun => widget.mode == 'fun';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final t in _revealTimers) {
      t.cancel();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repo.getQuizQuestions(widget.quiz.id);
      if (!mounted) return;
      _startAttempt(list);
      widget.repo.incrementQuizPlayCount(widget.quiz.id);
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showMessage(context, 'Could not load quiz questions. Try again.',
            error: true);
      }
    }
  }

  void _startAttempt(List<QuizQuestionItem> list) {
    _timer?.cancel();
    for (final t in _revealTimers) {
      t.cancel();
    }
    _revealTimers.clear();

    final durationMins =
        widget.quiz.durationMinutes > 0 ? widget.quiz.durationMinutes : 15;
    setState(() {
      _questions = list;
      _questionKeys = List.generate(list.length, (_) => GlobalKey());
      _loading = false;
      _current = 0;
      _selected.clear();
      _revealed.clear();
      _submittedAttempt = null;
      _startedAt = DateTime.now();
      _secondsLeft = durationMins * 60;
    });

    if (list.isNotEmpty) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _submittedAttempt != null) return;
        if (_secondsLeft <= 1) {
          _finishQuiz(isAutoSubmit: true);
        } else {
          setState(() => _secondsLeft--);
        }
      });
    }
  }

  void _selectOption(int qIndex, int optIndex) {
    if (_submittedAttempt != null) return;
    if (_isFun) {
      if (_selected.containsKey(qIndex)) return;
      final isCorrect = optIndex == _questions[qIndex].correctIndex;
      if (isCorrect) {
        unawaited(QuizVibration.correct());
        _sprinkleBurst++;
      } else {
        unawaited(QuizVibration.wrong());
        final t = Timer(const Duration(seconds: 1), () {
          if (mounted) setState(() => _revealed[qIndex] = true);
        });
        _revealTimers.add(t);
      }
    }
    setState(() {
      _selected[qIndex] = optIndex;
      _current = qIndex;
    });
  }

  void _clearOption(int qIndex) {
    if (_isFun || _submittedAttempt != null) return;
    setState(() => _selected.remove(qIndex));
  }

  Future<void> _confirmAndSubmit() async {
    if (_submittedAttempt != null) return;
    final ok = await showQuizSubmitSheet(
      context: context,
      totalQuestions: _questions.length,
      answeredCount: _selected.length,
    );
    if (ok && mounted) {
      await _finishQuiz();
    }
  }

  Future<void> _finishQuiz({bool isAutoSubmit = false}) async {
    if (_submittedAttempt != null) return;
    _timer?.cancel();

    final summary = summarizeQuizAnswers(_questions, _selected);
    final elapsed = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 36000);
    final answersMap = <String, int>{
      for (final e in _selected.entries) '${e.key}': e.value,
    };

    final record = QuizAttemptRecord(
      quizId: widget.quiz.id,
      quizTitle: widget.quiz.title,
      subject: widget.quiz.subject,
      mode: widget.mode,
      score: summary.score,
      total: _questions.length,
      completedAtIso: DateTime.now().toIso8601String(),
      semester: widget.quiz.semester,
      branch: widget.quiz.branch,
      university: widget.quiz.university,
      marksPerQuestion: quizMarksPerQuestion,
      totalMarks: summary.totalMarks,
      percentage: summary.percentage,
      correctCount: summary.correctCount,
      wrongCount: summary.wrongCount,
      unansweredCount: summary.unansweredCount,
      timeSpentSeconds: elapsed,
      answers: answersMap,
    );

    setState(() => _submittedAttempt = record);
    if (isAutoSubmit && mounted) {
      showMessage(context, 'Time is up! Quiz submitted automatically.');
    }

    try {
      await widget.attempts.saveAttempt(record);
      if (mounted) widget.onCompleted();
    } catch (e) {
      if (mounted) {
        showError(context, e, fallback: 'Could not save your quiz result.');
      }
    }
  }

  void _jumpToQuestion(int index) {
    setState(() => _current = index);
    if (_viewAll && index >= 0 && index < _questionKeys.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _questionKeys[index].currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  void _openPalette() {
    showQuizPaletteSheet(
      context: context,
      quiz: widget.quiz,
      questions: _questions,
      selected: _selected,
      currentIndex: _current,
      isFunMode: _isFun,
      viewAll: _viewAll,
      onViewModeChanged: (all) => setState(() => _viewAll = all),
      onJumpToQuestion: _jumpToQuestion,
      onProceedToSubmit: _confirmAndSubmit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final urgent = _secondsLeft < quizUrgentSeconds;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text(
          widget.quiz.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
      body: Stack(
        children: [
          _loading
              ? const PageBody(
                  title: 'Loading Quiz',
                  children: [
                    SkeletonBox(height: 8, radius: 8),
                    SkeletonSectionList(count: 4),
                  ],
                )
              : _questions.isEmpty
                  ? const EmptyState(
                      Icons.quiz_outlined,
                      'No questions found in this quiz.',
                    )
                  : _submittedAttempt != null
                      ? QuizResultScreen(
                          attempt: _submittedAttempt!,
                          questions: _questions,
                          quiz: widget.quiz,
                          onRetake: () => _startAttempt(_questions),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 6,
                                children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: urgent
                    ? const Color(0xFFF43F5E).withValues(alpha: 0.14)
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color:
                      urgent ? const Color(0xFFF43F5E) : colors.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(
                    Icons.schedule,
                    size: 13,
                    color: urgent ? const Color(0xFFF43F5E) : colors.primary,
                  ),
                  Text(
                    formatQuizClock(_secondsLeft),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: urgent
                              ? const Color(0xFFF43F5E)
                              : colors.onSurface,
                        ),
                  ),
                ],
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: _openPalette,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(
                  '${_selected.length}/${_questions.length} Done',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                ),
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: _confirmAndSubmit,
              icon: const Icon(Icons.send_outlined, size: 14),
              label: const Text('Submit'),
            ),
                                ],
                              ),
                            ),
                            Expanded(child: _buildPlayerBody(context)),
                          ],
                        ),
          Positioned.fill(child: QuizSprinklesOverlay(burstKey: _sprinkleBurst)),
        ],
      ),
    );
  }

  Widget _buildPlayerBody(BuildContext context) {
    return _viewAll
        ? _buildAllQuestions(context)
        : _buildSingleQuestion(context);
  }

  Widget _buildAllQuestions(BuildContext context) {
    return ListView.separated(
      padding: UiSpacing.page.copyWith(top: 18, bottom: 32),
      itemCount: _questions.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 24),
      itemBuilder: (_, index) {
        if (index == _questions.length) {
          return FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            onPressed: _confirmAndSubmit,
            icon: const Icon(Icons.send_outlined),
            label: const Text('Submit Quiz'),
          );
        }
        return KeyedSubtree(
          key: _questionKeys[index],
          child: QuizQuestionCard(
            question: _questions[index],
            subject: widget.quiz.subject,
            quizTitle: widget.quiz.title,
            index: index,
            total: _questions.length,
            selectedOption: _selected[index],
            isFunMode: _isFun,
            revealed: _revealed[index] == true,
            onSelectOption: (opt) => _selectOption(index, opt),
            onClearOption: () => _clearOption(index),
          ),
        );
      },
    );
  }

  Widget _buildSingleQuestion(BuildContext context) {
    final q = _questions[_current];
    return SingleChildScrollView(
      padding: UiSpacing.page.copyWith(top: 18, bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          QuizQuestionCard(
            question: q,
            subject: widget.quiz.subject,
            quizTitle: widget.quiz.title,
            index: _current,
            total: _questions.length,
            selectedOption: _selected[_current],
            isFunMode: _isFun,
            revealed: _revealed[_current] == true,
            showHint: true,
            onSelectOption: (opt) => _selectOption(_current, opt),
            onClearOption: () => _clearOption(_current),
          ),
          Row(
            spacing: 12,
            children: [
              if (_current > 0)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _current--),
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Previous'),
                  ),
                ),
              Expanded(
                child: FilledButton(
                  onPressed: _current < _questions.length - 1
                      ? () => setState(() => _current++)
                      : _confirmAndSubmit,
                  child: Text(
                    _current < _questions.length - 1
                        ? 'Next'
                        : 'Finish Quiz',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
