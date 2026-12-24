import 'dart:async';

import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import '../../features/quiz/quiz_vibration.dart';

import '../../features/quiz/quiz_utils.dart';
import '../../features/quiz/models/versioned_quiz.dart';
import '../../features/quiz/screens/quiz_result_screen.dart';
import '../../features/quiz/widgets/quiz_palette_sheet.dart';
import '../../features/quiz/widgets/quiz_clock.dart';
import '../../features/quiz/widgets/quiz_question_card.dart';
import '../../features/quiz/widgets/quiz_single_question_layout.dart';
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

class _QuizPlayScreenState extends State<QuizPlayScreen> with WidgetsBindingObserver {
  List<QuizQuestionItem> _questions = const [];
  final _questionScroll = ItemScrollController();
  final _questionPositions = ItemPositionsListener.create();
  int _attemptGeneration = 0;
  bool _loading = true;
  bool _viewAll = true;
  final _currentIndex = ValueNotifier<int>(0);
  int get _current => _currentIndex.value;
  set _current(int value) => _currentIndex.value = value;
  final Map<int, int> _selected = {};
  final _answerStates = <int, ValueNotifier<({int? selected, bool revealed})>>{};
  final _answeredCount = ValueNotifier<int>(0);
  final List<Timer> _revealTimers = [];
  final _sprinkleBurst = ValueNotifier<int>(0);

  ValueNotifier<({int? selected, bool revealed})> _answerState(int index) =>
      _answerStates.putIfAbsent(index, () => ValueNotifier((selected: _selected[index], revealed: false)));
  QuizAttemptRecord? _submittedAttempt;
  final _secondsLeft = ValueNotifier<int>(0);
  DateTime _startedAt = DateTime.now();
  DateTime? _deadline;
  Timer? _timer;

  bool get _isFun => widget.mode == 'fun';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _secondsLeft.dispose();
    _currentIndex.dispose();
    _answeredCount.dispose();
    _sprinkleBurst.dispose();
    for (final state in _answerStates.values) { state.dispose(); }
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
      _attemptGeneration++;
      _loading = false;
      _current = 0;
      _selected.clear();
      _answeredCount.value = 0;
      _sprinkleBurst.value = 0;
      for (final state in _answerStates.values) {
        state.value = (selected: null, revealed: false);
      }
      _submittedAttempt = null;
      _startedAt = DateTime.now();
      _deadline = _startedAt.add(Duration(minutes: durationMins));
      _secondsLeft.value = durationMins * 60;
    });

    if (list.isNotEmpty) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _syncCountdown());
    }
  }

  // Use the actual deadline, not the number of timer callbacks delivered.
  // Delayed frames and time spent in the background must not extend a quiz.
  void _syncCountdown() {
    final deadline = _deadline;
    if (!mounted || _submittedAttempt != null || _questions.isEmpty || deadline == null) return;
    final remaining = quizRemainingSeconds(deadline, DateTime.now());
    if (_secondsLeft.value != remaining) _secondsLeft.value = remaining;
    if (remaining == 0) {
      _timer?.cancel();
      unawaited(_finishQuiz(isAutoSubmit: true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncCountdown();
  }

  void _selectOption(int qIndex, int? optIndex) {
    if (_submittedAttempt != null || qIndex < 0 || qIndex >= _questions.length) return;
    final state = _answerState(qIndex);
    if (optIndex == null) {
      if (!_isFun && _selected.remove(qIndex) != null) {
        _current = qIndex;
        state.value = (selected: null, revealed: false);
        _answeredCount.value = _selected.length;
      }
      return;
    }
    if (_isFun && _selected.containsKey(qIndex)) return;
    if (_selected[qIndex] == optIndex) return;
    _selected[qIndex] = optIndex;
    _current = qIndex;
    state.value = (selected: optIndex, revealed: false);
    _answeredCount.value = _selected.length;
    if (!_isFun) return;
    final isCorrect = optIndex == _questions[qIndex].correctIndex;
    unawaited(QuizVibration.answer(isCorrect: isCorrect));
    if (isCorrect) {
      _sprinkleBurst.value++;
    } else {
      final generation = _attemptGeneration;
      late final Timer timer;
      timer = Timer(const Duration(seconds: 1), () {
        _revealTimers.remove(timer);
        if (mounted && _submittedAttempt == null && generation == _attemptGeneration) {
          state.value = (selected: optIndex, revealed: true);
        }
      });
      _revealTimers.add(timer);
    }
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
    for (final timer in _revealTimers) { timer.cancel(); }
    _revealTimers.clear();

    final summary = summarizeQuizAnswers(_questions, _selected);
    final elapsed = DateTime.now().difference(_startedAt).inSeconds.clamp(1, 36000);
    final questionKeys = quizQuestionKeys(_questions);
    final answersMap = <String, int>{
      for (final e in _selected.entries) questionKeys[e.key]: e.value,
    };

    final record = VersionedQuizAttempt(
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
      version: quizQuestionVersion(_questions),
      selectedAnswers: answersMap,
      questions: _questions,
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
    if (!mounted || _submittedAttempt != null || index < 0 || index >= _questions.length) return;
    _current = index;
    if (!_viewAll) return;
    final generation = _attemptGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_viewAll || _submittedAttempt != null ||
          generation != _attemptGeneration || !_questionScroll.isAttached) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _questionScroll.jumpTo(index: index);
      } else {
        unawaited(_questionScroll.scrollTo(index: index,
          duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic));
      }
    });
  }

  void _changeViewMode(bool all) {
    if (!mounted || _submittedAttempt != null || all == _viewAll) return;
    if (_viewAll) {
      final visible = _questionPositions.itemPositions.value
          .where((p) => p.index < _questions.length &&
            p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
          .toList()..sort((a,b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
      if (visible.isNotEmpty) _current = visible.first.index;
    }
    setState(() => _viewAll = all);
  }

  void _openPalette() {
    if (_submittedAttempt != null) return;
    if (_viewAll) {
      final visible = _questionPositions.itemPositions.value
          .where((p) => p.index < _questions.length && p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
          .toList()..sort((a,b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
      if (visible.isNotEmpty) _current = visible.first.index;
    }
    showQuizPaletteSheet(
      context: context,
      quiz: widget.quiz,
      questions: _questions,
      selected: _selected,
      currentIndex: _current,
      isFunMode: _isFun,
      viewAll: _viewAll,
      onViewModeChanged: _changeViewMode,
      onJumpToQuestion: _jumpToQuestion,
      onProceedToSubmit: _confirmAndSubmit,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.quiz.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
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
            QuizClock(secondsLeft: _secondsLeft),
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
                child: ValueListenableBuilder<int>(
                  valueListenable: _answeredCount,
                  builder: (_, count, __) => Text(
                    '$count/${_questions.length} Done',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurface,
                        ),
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
          if (_isFun && _submittedAttempt == null)
            Positioned.fill(child: ValueListenableBuilder<int>(
              valueListenable: _sprinkleBurst,
              builder: (_, burst, __) => QuizSprinklesOverlay(burstKey: burst),
            )),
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
    return ScrollablePositionedList.separated(
      key: ValueKey(_attemptGeneration),
      itemScrollController: _questionScroll,
      itemPositionsListener: _questionPositions,
      initialScrollIndex: _current,
      padding: UiSpacing.page.copyWith(top: 18, bottom: 32),
      itemCount: _questions.length + 1,
      separatorBuilder: (_, __) => SizedBox(height: _isFun ? 24 : 18),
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
        return _buildQuestionCard(index);
      },
    );
  }

  Widget _buildSingleQuestion(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _currentIndex,
      builder: (_, index, __) => QuizSingleQuestionLayout(
        index: index,
        total: _questions.length,
        onPrevious: () { if (_current > 0) _current--; },
        onNext: () { if (_current < _questions.length - 1) _current++; },
        onFinish: _confirmAndSubmit,
        question: _buildQuestionCard(index, showHint: true),
      ),
    );
  }

  Widget _buildQuestionCard(int index, {bool showHint = false}) {
    return RepaintBoundary(
      child: ValueListenableBuilder<({int? selected, bool revealed})>(
        valueListenable: _answerState(index),
        builder: (_, state, __) => QuizQuestionCard(
          question: _questions[index],
          subject: widget.quiz.subject,
          quizTitle: widget.quiz.title,
          index: index,
          total: _questions.length,
          selectedOption: state.selected,
          isFunMode: _isFun,
          revealed: state.revealed,
          showHint: showHint,
          onSelectOption: (opt) => _selectOption(index, opt),
        ),
      ),
    );
  }
}
