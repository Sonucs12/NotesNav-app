import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
import '../../../ui/widgets/app_swipe_tab_pager.dart';
import '../../../ui/widgets/smooth_scroll.dart';
import '../../../ui/widgets/ui_spacing.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/page_body.dart';
import '../quiz_utils.dart';
import '../widgets/quiz_tags.dart';
import '../widgets/quiz_ask_ai_button.dart';

class QuizResultScreen extends StatefulWidget {
  const QuizResultScreen({
    super.key,
    required this.attempt,
    required this.questions,
    this.quiz,
    this.onRetake,
  });

  final QuizAttemptRecord attempt;
  final List<QuizQuestionItem> questions;
  final QuizMetadata? quiz;
  final VoidCallback? onRetake;

  @override
  State<QuizResultScreen> createState() => _QuizResultScreenState();
}

class _QuizResultScreenState extends State<QuizResultScreen> {
  static const _filters = [QuizFilterStatus.all, QuizFilterStatus.correct,
    QuizFilterStatus.wrong, QuizFilterStatus.unanswered];
  final _filter = ValueNotifier(QuizFilterStatus.all);
  final _pages = PageController();
  late Map<QuizFilterStatus, List<_ReviewItem>> _reviews;

  @override
  void initState() {
    super.initState();
    _indexReview();
  }

  @override
  void didUpdateWidget(covariant QuizResultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.attempt, widget.attempt) ||
        !identical(oldWidget.questions, widget.questions)) {
      _indexReview();
    }
  }

  void _indexReview() {
    _reviews = {for (final filter in _filters) filter: <_ReviewItem>[]};
    for (var i = 0; i < widget.questions.length; i++) {
      final q = widget.questions[i];
      final pick = widget.attempt.answers['$i'];
      final status = pick == null ? QuizFilterStatus.unanswered
          : pick == q.correctIndex ? QuizFilterStatus.correct : QuizFilterStatus.wrong;
      final item = _ReviewItem(question: q, index: i, pickedIndex: pick, status: status);
      _reviews[QuizFilterStatus.all]!.add(item);
      _reviews[status]!.add(item);
    }
  }

  @override
  void dispose() {
    _filter.dispose();
    _pages.dispose();
    super.dispose();
  }

  Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640), child: child,
    )),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final att = widget.attempt;
    final subject = att.subject.isNotEmpty ? att.subject : widget.quiz?.subject ?? '';
    final semester = att.semester.isNotEmpty ? att.semester : widget.quiz?.semester ?? '';
    final branch = att.branch.isNotEmpty ? att.branch : widget.quiz?.branch ?? '';
    final award = getQuizAward(att.resolvedPercentage);

    Future<void> shareScoreCard() async {
      final text = 'I scored ${att.score}/${att.resolvedTotalMarks} Marks (${att.resolvedPercentage}%) in ${att.quizTitle}'
          '${subject.isNotEmpty ? ' ($subject)' : ''} on NotesNav! — ${award.title}';
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) showMessage(context, 'Score card copied to clipboard!');
    }

    final header = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _inset(Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 12),
        child: PageBodyHeading(title: 'Quiz Results',
          trailing: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
            if (widget.onRetake != null)
              OutlinedButton(
                style: OutlinedButton.styleFrom(backgroundColor: colors.surfaceContainerHigh,
                  padding: const EdgeInsets.symmetric(horizontal: 12)),
                onPressed: widget.onRetake, child: const Text('Retake Quiz'),
              ),
            IconButton(tooltip: 'Share Score Card', onPressed: shareScoreCard,
              icon: const Icon(Icons.share_outlined)),
          ]),
        ),
      )),
      _ScorePresentation(attempt: att, questionCount: widget.questions.length,
        subject: subject, semester: semester, branch: branch, award: award),
      _inset(Padding(
        padding: const EdgeInsets.only(top: UiSpacing.pageGap),
        child: FilledButton.icon(onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, size: 18), label: const Text('Back to Quizzes')),
      )),
      if (widget.questions.isNotEmpty)
        _inset(Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 6),
          child: SizedBox(width: double.infinity, child: Text('Detailed Question Review',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        )),
    ]);

    if (widget.questions.isEmpty) {
      return SmoothScroll(builder: (_, controller) => SingleChildScrollView(
        controller: controller, child: header,
      ));
    }
    // Only the tab bar listens to selection. Review pages are built lazily,
    // and the full-width score graphic is outside the tab update subtree.
    return NestedScrollView(
      headerSliverBuilder: (_, __) => [SliverToBoxAdapter(child: header)],
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _inset(ValueListenableBuilder<QuizFilterStatus>(
          valueListenable: _filter,
          builder: (context, selected, _) => AppSegmentedTabs<QuizFilterStatus>(
            selected: selected,
            onChanged: (value) => animateAppTabPage(context, _pages, _filters.indexOf(value)),
            items: [
              AppTabItem(value: QuizFilterStatus.all, label: 'All (${_reviews[QuizFilterStatus.all]!.length})'),
              AppTabItem(value: QuizFilterStatus.correct, label: 'Correct (${_reviews[QuizFilterStatus.correct]!.length})',
                activeColor: const Color(0xFF059669)),
              AppTabItem(value: QuizFilterStatus.wrong, label: 'Incorrect (${_reviews[QuizFilterStatus.wrong]!.length})',
                activeColor: const Color(0xFFE11D48)),
              AppTabItem(value: QuizFilterStatus.unanswered, label: 'Skipped (${_reviews[QuizFilterStatus.unanswered]!.length})'),
            ],
          ),
        )),
        Expanded(child: AppSwipeTabPager(
          pageKey: const ValueKey('quiz-review-pager'),
          controller: _pages, itemCount: _filters.length, fadePages: false,
          onPageChanged: (index) => _filter.value = _filters[index],
          itemBuilder: (context, index) {
            final items = _reviews[_filters[index]]!;
            return ListView.separated(
              key: PageStorageKey('quiz-review-${_filters[index].name}'),
              primary: true,
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: items.isEmpty ? 1 : items.length,
              separatorBuilder: (_, __) => const SizedBox(height: UiSpacing.cardGap),
              itemBuilder: (_, i) => _inset(SizedBox(width: double.infinity,
                child: items.isEmpty
                    ? const Padding(padding: EdgeInsets.all(16), child: Text('No questions in this category.',
                        textAlign: TextAlign.center))
                    : _ReviewQuestionCard(item: items[i], marksPerQuestion: att.marksPerQuestion,
                        subject: subject, quizTitle: att.quizTitle),
              )),
            );
          },
        )),
      ]),
    );
  }
}

/// Edge-to-edge score art. No enclosing card or side margin. Theme-aware
/// gradient and soft glow are painted once, independently of review swipes.
class _ScorePresentation extends StatelessWidget {
  const _ScorePresentation({required this.attempt, required this.questionCount,
    required this.subject, required this.semester, required this.branch, required this.award});
  final QuizAttemptRecord attempt;
  final int questionCount;
  final String subject, semester, branch;
  final QuizAward award;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final att = attempt;
    final total = att.total > 0 ? att.total : questionCount;
    final correct = att.resolvedCorrectCount;
    final wrong = att.wrongCount;
    final skipped = att.unansweredCount > 0 || questionCount == 0 ? att.unansweredCount
        : (total - correct - wrong).clamp(0, total);
    final attempted = correct + wrong;
    final accuracy = attempted > 0 ? (correct / attempted * 100).round() : 0;
    const green = Color(0xFF10B981);
    const red = Color(0xFFF43F5E);
    final metadata = [subject, semester, branch].where((s) => s.trim().isNotEmpty).join(' · ');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RepaintBoundary(child: DecoratedBox(
        key: const ValueKey('quiz-score-graphic'),
        decoration: BoxDecoration(gradient: RadialGradient(
          center: const Alignment(0, -.15), radius: 1.2,
          colors: [award.color.withValues(alpha: .18), colors.surface.withValues(alpha: 0)],
        )),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
          child: Column(spacing: 12, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(spacing: 3, children: [
                Text(att.quizTitle, textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                if (metadata.isNotEmpty) Text(metadata, textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ])),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Expanded(child: Center(child: _ScoreRing(percentage: att.resolvedPercentage,
                score: att.score, totalMarks: att.resolvedTotalMarks, color: award.color))),
              Expanded(child: Padding(padding: const EdgeInsets.only(right: 12),
                child: Column(spacing: 6, children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(shape: BoxShape.circle,
                      color: award.color.withValues(alpha: .10),
                      boxShadow: [BoxShadow(color: award.color.withValues(alpha: .16), blurRadius: 26)]),
                    child: Icon(Icons.emoji_events_outlined, color: award.color, size: 42)),
                  Text(award.title, textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: award.color)),
                  Text(award.description, textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.25)),
                ]),
              )),
            ]),
            const SizedBox(height: 4),
          ]),
        )),
      )),
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(spacing: 12, children: [
            if (total > 0)
              ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: 7,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (correct > 0) Expanded(flex: correct, child: const ColoredBox(color: green)),
                  if (wrong > 0) Expanded(flex: wrong, child: const ColoredBox(color: red)),
                  if (skipped > 0) Expanded(flex: skipped, child: ColoredBox(color: colors.outlineVariant)),
                  if (correct + wrong + skipped == 0) Expanded(child: ColoredBox(color: colors.outlineVariant)),
                ]))),
            Row(children: [
              Expanded(child: _ResultMetric(label: 'Correct', value: '$correct', color: green)),
              Expanded(child: _ResultMetric(label: 'Incorrect', value: '$wrong', color: red)),
              Expanded(child: _ResultMetric(label: 'Skipped', value: '$skipped', color: colors.onSurfaceVariant)),
            ]),
            Row(children: [
              if (att.timeSpentSeconds > 0)
                Expanded(child: _ResultMetric(icon: Icons.schedule, label: 'Time taken',
                  value: formatQuizDurationSpent(att.timeSpentSeconds), color: colors.onSurface)),
              Expanded(child: _ResultMetric(icon: Icons.track_changes, label: 'Accuracy',
                value: '$accuracy%', color: colors.onSurface)),
            ]),
          ]),
        ),
      )),
    ]);
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({required this.label, required this.value, required this.color, this.icon});
  final String label, value;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(spacing: 2, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min,
        spacing: 5, children: [
          if (icon != null) Icon(icon, size: 18, color: color),
          Flexible(child: Text(value, style: theme.textTheme.titleLarge?.copyWith(
            color: color, fontWeight: FontWeight.w700), textAlign: TextAlign.center)),
        ]),
      Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        textAlign: TextAlign.center),
    ]);
  }
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({
    required this.percentage,
    required this.score,
    required this.totalMarks,
    required this.color,
  });

  final int percentage;
  final int score;
  final int totalMarks;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = percentage.clamp(0, 100) / 100.0;
    return SizedBox(
      width: 144,
      height: 144,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: pct),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, value, child) => CustomPaint(
          painter: _RingPainter(
            progress: value,
            color: color,
            trackColor: color.withValues(alpha: 0.16),
          ),
          child: child,
        ),
        child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$percentage%',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
                Text(
                  '$score / $totalMarks Marks',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 11.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        arcPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}

class _ReviewItem {
  const _ReviewItem({
    required this.question,
    required this.index,
    required this.pickedIndex,
    required this.status,
  });

  final QuizQuestionItem question;
  final int index;
  final int? pickedIndex;
  final QuizFilterStatus status;
}

class _ReviewQuestionCard extends StatelessWidget {
  const _ReviewQuestionCard({
    required this.item,
    required this.marksPerQuestion,
    required this.subject,
    required this.quizTitle,
  });

  final String subject;
  final String quizTitle;
  final _ReviewItem item;
  final int marksPerQuestion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final q = item.question;

    const emerald = Color(0xFF10B981);
    const rose = Color(0xFFF43F5E);

    final badgeText = switch (item.status) {
      QuizFilterStatus.correct => '+$marksPerQuestion Marks',
      QuizFilterStatus.wrong => '0 Marks',
      _ => '0 Marks (Unanswered)',
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              children: [
                Text(
                  'Q. ${item.index + 1}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                QuizTagChip(
                  label: badgeText,
                  icon: item.status == QuizFilterStatus.correct
                      ? Icons.check
                      : item.status == QuizFilterStatus.wrong
                          ? Icons.close
                          : null,
                ),
                const Spacer(),
              ],
            ),
            Text(
              q.question,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            for (var i = 0; i < q.options.length; i++) ...[
              Builder(
                builder: (_) {
                  final isCorrect = i == q.correctIndex;
                  final isWrongPick =
                      i == item.pickedIndex && item.status == QuizFilterStatus.wrong;
                  final tone = isCorrect
                      ? emerald
                      : isWrongPick
                          ? rose
                          : colors.outlineVariant;
                  final bg = (isCorrect || isWrongPick)
                      ? tone.withValues(alpha: isDark ? 0.16 : 0.10)
                      : colors.surfaceContainerLow;

                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tone),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: (isCorrect || isWrongPick)
                                ? tone
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Center(
                            child: Text(
                              String.fromCharCode(65 + i),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: (isCorrect || isWrongPick)
                                    ? Colors.white
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            q.options[i],
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurface,
                              height: 1.35,
                            ),
                          ),
                        ),
                        if (isCorrect)
                          const Icon(Icons.check, size: 18, color: emerald),
                        if (isWrongPick)
                          const Icon(Icons.close, size: 18, color: rose),
                      ],
                    ),
                  );
                },
              ),
            ],
            if (q.explanation.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1)
                      .withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF6366F1)
                        .withValues(alpha: isDark ? 0.4 : 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        const Icon(
                          Icons.lightbulb_outline,
                          size: 16,
                          color: Color(0xFFF59E0B),
                        ),
                        Text(
                          'Explanation',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFFA5B4FC)
                                : const Color(0xFF4338CA),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      q.explanation,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            Align(alignment: Alignment.centerLeft, child: QuizAskAiButton(
              question: q, subject: subject, quizTitle: quizTitle)),
          ],
        ),
      ),
    );
  }
}
