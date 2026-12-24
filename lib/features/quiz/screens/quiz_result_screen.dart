import 'dart:math' as math;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
import '../../../ui/widgets/app_swipe_tab_pager.dart';
import '../../../ui/widgets/smooth_scroll.dart';
import '../../../ui/widgets/ui_spacing.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/page_body.dart';
import '../../../ui/widgets/section_card.dart';
import '../quiz_utils.dart';
import '../models/versioned_quiz.dart';
import '../widgets/quiz_tags.dart';
import '../widgets/quiz_ask_ai_button.dart';

class QuizResultScreen extends StatefulWidget {
  const QuizResultScreen({
    super.key,
    required this.attempt,
    required this.questions,
    this.quiz,
    this.onRetake,
    this.archivedWithoutSnapshot = false,
  });

  final QuizAttemptRecord attempt;
  final List<QuizQuestionItem> questions;
  final QuizMetadata? quiz;
  final VoidCallback? onRetake;
  final bool archivedWithoutSnapshot;

  @override
  State<QuizResultScreen> createState() => _QuizResultScreenState();
}

class _QuizResultScreenState extends State<QuizResultScreen> {
  static const _filters = [QuizFilterStatus.all, QuizFilterStatus.correct,
    QuizFilterStatus.wrong, QuizFilterStatus.unanswered];
  final _filter = ValueNotifier(QuizFilterStatus.all);
  final _pages = PageController();
  late Map<QuizFilterStatus, List<_ReviewItem>> _reviews;
  late List<QuizQuestionItem> _reviewQuestions;

  @override
  void initState() {
    super.initState();
    _indexReview();
  }

  @override
  void didUpdateWidget(covariant QuizResultScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.attempt, widget.attempt) ||
        !identical(oldWidget.questions, widget.questions) ||
        oldWidget.archivedWithoutSnapshot != widget.archivedWithoutSnapshot) {
      _indexReview();
    }
  }

  void _indexReview() {
    _reviews = {for (final filter in _filters) filter: <_ReviewItem>[]};
    final attempt = widget.attempt;
    _reviewQuestions = attempt.hasVersionedReview ? attempt.questionSnapshot
        : attempt.quizVersion.isNotEmpty || widget.archivedWithoutSnapshot
            ? const [] : widget.questions;
    final keys = quizQuestionKeys(_reviewQuestions);
    for (var i = 0; i < _reviewQuestions.length; i++) {
      final q = _reviewQuestions[i];
      final pick = widget.attempt.quizVersion.isNotEmpty
          ? widget.attempt.questionAnswers[keys[i]] : widget.attempt.answers['$i'];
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
      _ScorePresentation(attempt: att, questionCount: _reviewQuestions.isEmpty ? att.total : _reviewQuestions.length,
        subject: subject, semester: semester, branch: branch, award: award),
      _inset(Padding(
        padding: const EdgeInsets.only(top: UiSpacing.pageGap),
        child: FilledButton.icon(onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, size: 18), label: const Text('Back to Quizzes')),
      )),
      if (widget.archivedWithoutSnapshot || (att.quizVersion.isNotEmpty && _reviewQuestions.isEmpty))
        _inset(const Padding(padding: EdgeInsets.only(top: 16, bottom: 16),
          child: Text('Your score is preserved, but this older attempt has no question snapshot. A detailed review might be inaccurate after quiz edits.'),
        )),
      if (_reviewQuestions.isNotEmpty)
        _inset(Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 6),
          child: SizedBox(width: double.infinity, child: Text('Detailed Question Review',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        )),
    ]);

    if (_reviewQuestions.isEmpty) {
      return SmoothScroll(builder: (_, controller) => SingleChildScrollView(
        controller: controller, child: header,
      ));
    }
    // Only the tab bar listens to selection. Review pages are built lazily,
    // and the full-width score graphic is outside the tab update subtree.
    return NestedScrollView(
      headerSliverBuilder: (_, __) => [SliverToBoxAdapter(child: header)],
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(key: ValueKey('quiz-review-top-gap'), height: UiSpacing.courseResultsGap),
        _inset(ValueListenableBuilder<QuizFilterStatus>(
          valueListenable: _filter,
          builder: (context, selected, _) => AppSegmentedTabs<QuizFilterStatus>(
            selected: selected,
            revealSelected: true,
            onChanged: (value) => animateAppTabPage(context, _pages, _filters.indexOf(value)),
            items: [
              AppTabItem(value: QuizFilterStatus.all, label: 'All', count: _reviews[QuizFilterStatus.all]!.length),
              AppTabItem(value: QuizFilterStatus.correct, label: 'Correct', count: _reviews[QuizFilterStatus.correct]!.length,
                activeColor: const Color(0xFF059669)),
              AppTabItem(value: QuizFilterStatus.wrong, label: 'Incorrect', count: _reviews[QuizFilterStatus.wrong]!.length,
                activeColor: const Color(0xFFE11D48)),
              AppTabItem(value: QuizFilterStatus.unanswered, label: 'Skipped', count: _reviews[QuizFilterStatus.unanswered]!.length),
            ],
          ),
        )),
        const SizedBox(height: UiSpacing.courseResultsGap),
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

    final achievementTitle = award.title.split('!').first + '!';
    final description = att.resolvedPercentage >= 90
        ? 'Outstanding precision. Keep it up!'
        : att.resolvedPercentage >= 75
            ? 'Excellent performance. Keep improving!'
            : att.resolvedPercentage >= 50
                ? 'Review the missed questions and aim higher.'
                : 'Review your mistakes and try again.';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RepaintBoundary(child: DecoratedBox(
        key: const ValueKey('quiz-score-graphic'),
        decoration: BoxDecoration(gradient: RadialGradient(
          center: const Alignment(0, -.20), radius: 1.05,
          colors: [award.color.withValues(alpha: .20), colors.surface.withValues(alpha: 0)],
        )),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
          child: Column(children: [
            _AchievementGraphic(percentage: att.resolvedPercentage,
              score: att.score, totalMarks: att.resolvedTotalMarks, color: award.color),
            Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(spacing: 6, children: [
                Text(achievementTitle, textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(color: award.color)),
                Text(description, textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant, height: 1.3)),
              ])),
          ]),
        )),
      )),
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 4, children: [
            Text(att.quizTitle, textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
            if (metadata.isNotEmpty) Text(metadata, textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
          ]),
        ),
      )),
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SectionCard(icon: Icons.bar_chart_outlined, title: 'Score Summary',
            trailing: Text('$total questions', style: theme.textTheme.bodySmall),
            children: [
              if (total > 0)
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(height: 8,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (correct > 0) Expanded(flex: correct, child: const ColoredBox(color: green)),
                    if (wrong > 0) Expanded(flex: wrong, child: const ColoredBox(color: red)),
                    if (skipped > 0) Expanded(flex: skipped, child: ColoredBox(color: colors.outlineVariant)),
                    if (correct + wrong + skipped == 0) Expanded(child: ColoredBox(color: colors.outlineVariant)),
                  ]))),
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [
                Expanded(child: _ResultMetric(icon: Icons.check_circle_outline, label: 'Correct', value: '$correct', color: green, stackedIcon: true)),
                Expanded(child: _ResultMetric(icon: Icons.cancel_outlined, label: 'Incorrect', value: '$wrong', color: red, stackedIcon: true)),
                Expanded(child: _ResultMetric(icon: Icons.help_outline, label: 'Skipped', value: '$skipped', color: colors.onSurfaceVariant, stackedIcon: true)),
              ])),
              DecoratedBox(decoration: BoxDecoration(
                color: colors.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                  child: Row(children: [
                    if (att.timeSpentSeconds > 0)
                      Expanded(child: _ResultMetric(icon: Icons.schedule, label: 'Time taken',
                        value: formatQuizDurationSpent(att.timeSpentSeconds), color: colors.onSurface)),
                    Expanded(child: _ResultMetric(icon: Icons.track_changes, label: 'Accuracy',
                      value: '$accuracy%', color: colors.onSurface)),
                  ]))),
            ],
          ),
        ),
      )),
    ]);
  }
}

class _ResultMetric extends StatelessWidget {
  const _ResultMetric({required this.label, required this.value, required this.color,
    this.icon, this.stackedIcon = false});
  final String label, value;
  final Color color;
  final IconData? icon;
  final bool stackedIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(spacing: 4, children: [
      if (stackedIcon && icon != null) Icon(icon, size: 22, color: color),
      Row(mainAxisAlignment: MainAxisAlignment.center, spacing: 5, children: [
        if (!stackedIcon && icon != null) Icon(icon, size: 18, color: color),
        Flexible(child: Text(value, style: theme.textTheme.titleLarge?.copyWith(
          color: color, fontWeight: FontWeight.w700), textAlign: TextAlign.center)),
      ]),
      Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        textAlign: TextAlign.center),
    ]);
  }
}

/// One bounded entrance timeline. Only the ring painter, changing integer
/// counter and composited trophy/garland layers respond to animation ticks.
class _AchievementGraphic extends StatefulWidget {
  const _AchievementGraphic({required this.percentage, required this.score,
    required this.totalMarks, required this.color});
  final int percentage, score, totalMarks;
  final Color color;

  @override
  State<_AchievementGraphic> createState() => _AchievementGraphicState();
}

class _AchievementGraphicState extends State<_AchievementGraphic>
    with SingleTickerProviderStateMixin {
  late final _timeline = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1400))..addListener(_updateCounter);
  late final _fill = _timeline.drive(CurveTween(
    curve: const Interval(.12, .88, curve: Curves.easeOutCubic)));
  late final _trophyScale = _timeline.drive(CurveTween(
    curve: const Interval(0, .36, curve: Curves.easeOutBack)))
      .drive(Tween<double>(begin: .65, end: 1));
  late final _trophyOpacity = _timeline.drive(CurveTween(
    curve: const Interval(0, .20, curve: Curves.easeOut)));
  late final _garland = _timeline.drive(CurveTween(
    curve: const Interval(.08, .52, curve: Curves.easeOutCubic)));
  late final _garlandScale = _garland.drive(Tween<double>(begin: .90, end: 1));
  final _counter = ValueNotifier<(int, int)>((0, 0));
  bool _started = false;

  void _updateCounter() {
    final progress = _fill.value;
    _counter.value = ((widget.percentage * progress).round(),
      (widget.score * progress).round());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _started = true;
      _timeline.stop();
      _timeline.value = 1;
      _updateCounter();
    } else if (!_started) {
      _started = true;
      _timeline.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _AchievementGraphic oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A normal parent or theme rebuild must not replay the entrance.
    if (oldWidget.percentage != widget.percentage || oldWidget.score != widget.score) {
      _updateCounter();
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    _counter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = math.min(340.0, constraints.maxWidth);
      return SizedBox(width: width, height: 240, child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(child: FadeTransition(opacity: _garland,
            child: ScaleTransition(scale: _garlandScale,
              child: RepaintBoundary(child: CustomPaint(
                key: const ValueKey('quiz-laurel-garland'),
                painter: _LaurelPainter(widget.color),
              )),
            ),
          )),
          Positioned(top: 12, child: FadeTransition(opacity: _trophyOpacity,
            child: ScaleTransition(scale: _trophyScale,
              child: Icon(Icons.emoji_events_outlined, color: widget.color, size: 36)))),
          Positioned(top: 58, child: _ScoreRing(percentage: widget.percentage,
            score: widget.score, totalMarks: widget.totalMarks, color: widget.color,
            fill: _fill, counter: _counter)),
          if (widget.percentage >= 75)
            Positioned.fill(child: IgnorePointer(child: RepaintBoundary(
              child: CustomPaint(painter: _VictorySparklePainter(_timeline, widget.color)),
            ))),
        ],
      ));
    });
  }
}

/// Small, finite victory accents; no particle simulation or recurring timer.
class _VictorySparklePainter extends CustomPainter {
  _VictorySparklePainter(this.timeline, this.color) : super(repaint: timeline);
  final Animation<double> timeline;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final t = ((timeline.value - .70) / .30).clamp(0.0, 1.0).toDouble();
    if (t <= 0 || t >= 1) return;
    final paint = Paint()..color = color.withValues(alpha: math.sin(t * math.pi) * .85);
    final scale = math.min(size.width / 340, 1.0);
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + math.pi / 8;
      final radius = (88 + 28 * t) * scale;
      final center = Offset(size.width / 2 + math.cos(angle) * radius,
        124 + math.sin(angle) * radius);
      final length = (3 + 3 * math.sin(t * math.pi)) * scale;
      final star = Path()..moveTo(center.dx, center.dy - length)
        ..lineTo(center.dx + length * .28, center.dy - length * .28)
        ..lineTo(center.dx + length, center.dy)
        ..lineTo(center.dx + length * .28, center.dy + length * .28)
        ..lineTo(center.dx, center.dy + length)
        ..lineTo(center.dx - length * .28, center.dy + length * .28)
        ..lineTo(center.dx - length, center.dy)
        ..lineTo(center.dx - length * .28, center.dy - length * .28)..close();
      canvas.drawPath(star, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VictorySparklePainter oldDelegate) =>
      oldDelegate.timeline != timeline || oldDelegate.color != color;
}

class _LaurelPainter extends CustomPainter {
  const _LaurelPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Scale the symmetric artwork around its centre, preserving leaf geometry.
    final scale = math.min(size.width / 340, 1.0);
    canvas.save();
    canvas.translate((size.width - 340 * scale) / 2, (size.height - 240 * scale) / 2);
    canvas.scale(scale);
    final stem = Paint()..color = color.withValues(alpha: .62)
      ..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round;
    final leaf = Paint()..style = PaintingStyle.fill;
    for (var side = 0; side < 2; side++) {
      canvas.save();
      if (side == 1) { canvas.translate(340, 0); canvas.scale(-1, 1); }
      final branch = Path()..moveTo(158, 213)
        ..cubicTo(75, 204, 54, 137, 92, 65);
      canvas.drawPath(branch, stem);
      const leaves = <(double, double, double)>[
        (89, 74, .55), (77, 96, .26), (73, 120, -.08),
        (79, 145, -.42), (93, 168, -.68), (116, 188, -.98), (141, 204, -1.24),
      ];
      for (final (x, y, angle) in leaves) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        leaf.color = color.withValues(alpha: .78);
        final outer = Path()..moveTo(0, 3)..cubicTo(-15, 1, -20, -10, -12, -24)
          ..cubicTo(-1, -18, 4, -7, 0, 3)..close();
        canvas.drawPath(outer, leaf);
        leaf.color = color.withValues(alpha: .46);
        final inner = Path()..moveTo(1, 3)..cubicTo(16, 2, 20, -10, 14, -23)
          ..cubicTo(3, -18, -3, -7, 1, 3)..close();
        canvas.drawPath(inner, leaf);
        canvas.restore();
      }
      leaf.color = color.withValues(alpha: .55);
      for (final point in const [Offset(50, 52), Offset(51, 174), Offset(113, 35)]) {
        canvas.drawCircle(point, 2, leaf);
      }
      canvas.restore();
    }
    leaf.color = color.withValues(alpha: .68);
    canvas.drawOval(const Rect.fromLTWH(161, 215, 18, 5), leaf);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LaurelPainter oldDelegate) => oldDelegate.color != color;
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.percentage, required this.score,
    required this.totalMarks, required this.color, required this.fill,
    required this.counter});
  final int percentage, score, totalMarks;
  final Color color;
  final Animation<double> fill;
  final ValueNotifier<(int, int)> counter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RepaintBoundary(child: SizedBox(width: 152, height: 152,
      child: Stack(alignment: Alignment.center, children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(
          painter: _RingPainter(fill: fill, target: percentage.clamp(0, 100) / 100.0,
            color: color, trackColor: color.withValues(alpha: .16)),
        ))),
        // Rebuild just two numbers, and only when their integer values change.
        // Fixed ring dimensions keep the result layout stable.
        Semantics(label: '$percentage percent, $score of $totalMarks marks',
          excludeSemantics: true,
          child: ValueListenableBuilder<(int, int)>(valueListenable: counter,
            builder: (_, value, __) => Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${value.$1}%', key: const ValueKey('quiz-animated-percentage'),
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w900, color: color,
                  fontFeatures: const [FontFeature.tabularFigures()])),
              Text('${value.$2} / $totalMarks Marks', key: const ValueKey('quiz-animated-marks'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          )),
      ]),
    ));
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fill, required this.target,
    required this.color, required this.trackColor}) : super(repaint: fill);
  final Animation<double> fill;
  final double target;
  final Color color, trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 11.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final track = Paint()..color = trackColor..style = PaintingStyle.stroke..strokeWidth = stroke;
    final arc = Paint()..color = color..style = PaintingStyle.stroke
      ..strokeWidth = stroke..strokeCap = StrokeCap.round;
    final progress = target * fill.value;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (progress > 0) {
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.target != target ||
      oldDelegate.color != color || oldDelegate.trackColor != trackColor;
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
                  spacing: 2,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        const Icon(
                          Icons.lightbulb_outline,
                          size: 16,
                          color: Color(0xFFF59E0B),
                        ),
                        Expanded(child: Text(
                          'Explanation',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFFA5B4FC)
                                : const Color(0xFF4338CA),
                          ),
                        )),
                        QuizAskAiButton(question: q, subject: subject, quizTitle: quizTitle),
                      ],
                    ),
                    if (q.explanation.isNotEmpty) Text(
                      q.explanation,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
