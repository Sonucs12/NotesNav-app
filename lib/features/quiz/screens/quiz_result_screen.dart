import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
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
  QuizFilterStatus _filter = QuizFilterStatus.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final att = widget.attempt;
    final questions = widget.questions;
    final marks = att.marksPerQuestion;
    final totalQuestions =
        att.total > 0 ? att.total : questions.length;
    final correctCount = att.resolvedCorrectCount;
    final wrongCount = att.wrongCount;
    final unansweredCount = att.unansweredCount > 0 || questions.isEmpty
        ? att.unansweredCount
        : (totalQuestions - correctCount - wrongCount).clamp(0, totalQuestions);
    final totalMarks = att.resolvedTotalMarks;
    final pct = att.resolvedPercentage;
    final attemptedCount = correctCount + wrongCount;
    final accuracy =
        attemptedCount > 0 ? ((correctCount / attemptedCount) * 100).round() : 0;
    final award = getQuizAward(pct);

    final reviewItems = <_ReviewItem>[];
    var countAll = 0;
    var countCorrect = 0;
    var countWrong = 0;
    var countUnanswered = 0;

    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final pick = att.answers['$i'];
      final status = pick == null
          ? QuizFilterStatus.unanswered
          : pick == q.correctIndex
              ? QuizFilterStatus.correct
              : QuizFilterStatus.wrong;
      countAll++;
      switch (status) {
        case QuizFilterStatus.correct:
          countCorrect++;
        case QuizFilterStatus.wrong:
          countWrong++;
        case QuizFilterStatus.unanswered:
          countUnanswered++;
        case QuizFilterStatus.all:
          break;
      }
      if (_filter == QuizFilterStatus.all || _filter == status) {
        reviewItems.add(
          _ReviewItem(
            question: q,
            index: i,
            pickedIndex: pick,
            status: status,
          ),
        );
      }
    }

    final subject = att.subject.isNotEmpty
        ? att.subject
        : (widget.quiz?.subject ?? '');
    final semester = att.semester.isNotEmpty
        ? att.semester
        : (widget.quiz?.semester ?? '');
    final branch = att.branch.isNotEmpty
        ? att.branch
        : (widget.quiz?.branch ?? '');

    Future<void> shareScoreCard() async {
      final text =
          'I scored ${att.score}/$totalMarks Marks ($pct%) in ${att.quizTitle}'
          '${subject.isNotEmpty ? ' ($subject)' : ''} on NotesNav! — ${award.title}';
      await Clipboard.setData(ClipboardData(text: text));
      if (context.mounted) {
        showMessage(context, 'Score card copied to clipboard!');
      }
    }

    return PageBody(
      title: 'Quiz Results',
      children: [
        if (widget.onRetake != null)
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: widget.onRetake,
              icon: const Icon(Icons.refresh, size: 17),
              label: const Text('Retake Quiz'),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                award.color.withValues(alpha: 0.14),
                colors.surfaceContainerLow,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            spacing: 12,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                onPressed: shareScoreCard,
                icon: const Icon(Icons.share_outlined,
                    size: 16, color: Color(0xFF6366F1)),
                label: const Text('Share Score Card'),
              ),
              _ScoreRing(
                percentage: pct,
                score: att.score,
                totalMarks: totalMarks,
                color: award.color,
              ),
              Text(
                '$marks MARKS / CORRECT',
                style: theme.textTheme.labelSmall?.copyWith(
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  QuizTagChip(
                    label: award.badge,
                    color: award.color,
                    icon: Icons.workspace_premium_outlined,
                  ),
                  if (subject.isNotEmpty)
                    QuizTagChip(
                      label: subject,
                      color: const Color(0xFF6366F1),
                      icon: Icons.menu_book_outlined,
                    ),
                  if (semester.isNotEmpty)
                    QuizTagChip(
                      label: semester,
                      color: const Color(0xFF8B5CF6),
                      icon: Icons.layers_outlined,
                    ),
                  if (branch.isNotEmpty)
                    QuizTagChip(
                      label: branch,
                      color: const Color(0xFF0EA5E9),
                      icon: Icons.school_outlined,
                    ),
                ],
              ),
              Text(
                att.quizTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                award.title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: award.color,
                ),
              ),
              Text(
                award.description,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.2,
                children: [
                  _ResultStatBox(
                    icon: Icons.check_circle_outline,
                    label: 'Correct',
                    value: '$correctCount / $totalQuestions',
                    sub: '+${correctCount * marks} Marks',
                    color: const Color(0xFF10B981),
                  ),
                  _ResultStatBox(
                    icon: Icons.cancel_outlined,
                    label: 'Incorrect',
                    value: '$wrongCount / $totalQuestions',
                    sub: '0 Marks',
                    color: const Color(0xFFF43F5E),
                  ),
                  _ResultStatBox(
                    icon: Icons.help_outline,
                    label: 'Skipped',
                    value: '$unansweredCount',
                    sub: 'Unanswered',
                    color: colors.onSurfaceVariant,
                  ),
                  _ResultStatBox(
                    icon: Icons.schedule,
                    label: 'Time & Accuracy',
                    value: att.timeSpentSeconds > 0
                        ? formatQuizDurationSpent(att.timeSpentSeconds)
                        : '$accuracy%',
                    sub: att.timeSpentSeconds > 0
                        ? 'Accuracy $accuracy%'
                        : 'Accuracy',
                    color: colors.primary,
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('Back to Quizzes'),
                ),
              ),
            ],
          ),
        ),
        if (questions.isNotEmpty) ...[
          Text(
            'Detailed Question Review',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          AppSegmentedTabs<QuizFilterStatus>(
            selected: _filter,
            onChanged: (v) => setState(() => _filter = v),
            items: [
              AppTabItem(
                value: QuizFilterStatus.all,
                label: 'All ($countAll)',
              ),
              AppTabItem(
                value: QuizFilterStatus.correct,
                label: 'Correct ($countCorrect)',
                activeColor: const Color(0xFF059669),
              ),
              AppTabItem(
                value: QuizFilterStatus.wrong,
                label: 'Incorrect ($countWrong)',
                activeColor: const Color(0xFFE11D48),
              ),
              AppTabItem(
                value: QuizFilterStatus.unanswered,
                label: 'Skipped ($countUnanswered)',
              ),
            ],
          ),
          for (final item in reviewItems)
            _ReviewQuestionCard(item: item, marksPerQuestion: marks,
              subject: att.subject, quizTitle: att.quizTitle),
        ],
      ],
    );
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
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (_, value, __) => CustomPaint(
          painter: _RingPainter(
            progress: value,
            color: color,
            trackColor: color.withValues(alpha: 0.16),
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

class _ResultStatBox extends StatelessWidget {
  const _ResultStatBox({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 2,
        children: [
          Row(
            spacing: 4,
            children: [
              Icon(icon, size: 14, color: color),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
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

    final badgeColor = switch (item.status) {
      QuizFilterStatus.correct => emerald,
      QuizFilterStatus.wrong => rose,
      _ => colors.onSurfaceVariant,
    };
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
                  color: badgeColor,
                  icon: item.status == QuizFilterStatus.correct
                      ? Icons.check
                      : item.status == QuizFilterStatus.wrong
                          ? Icons.close
                          : null,
                ),
                const Spacer(),
                Text(
                  '$marksPerQuestion Marks',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const Divider(height: 1),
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
