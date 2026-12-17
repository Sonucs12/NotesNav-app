import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../quiz_utils.dart';
import 'quiz_tags.dart';
import 'quiz_mode_graphic.dart';

Future<void> showQuizDetailSheet({
  required BuildContext context,
  required QuizMetadata quiz,
  QuizAttemptRecord? bestAttempt,
  required void Function(String mode) onStartQuiz,
}) {
  var selectedMode = 'test'; // 'test' (Strict) | 'fun' (Fun)
  final questionCount = quiz.totalQuestions;
  final totalMarks = questionCount * quizMarksPerQuestion;
  final duration = quiz.durationMinutes > 0 ? quiz.durationMinutes : 15;

  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final theme = Theme.of(ctx);
        final colors = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;

        return SingleChildScrollView(
        primary: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                const SheetHeading(
                  title: 'Quiz Overview',
                  icon: Icons.quiz_outlined,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(quiz.title, style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700)),
                    QuizTagsRow(subject: quiz.subject, semester: quiz.semester,
                      branch: quiz.branch),
                    Row(spacing: 6, children: [
                      if (quiz.difficulty.trim().isNotEmpty)
                        Text(quiz.difficulty[0].toUpperCase() + quiz.difficulty.substring(1),
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                      if (quiz.difficulty.trim().isNotEmpty && quiz.playCount > 0)
                        Text('·', style: TextStyle(color: colors.onSurfaceVariant)),
                      if (quiz.playCount > 0) ...[
                        Icon(Icons.play_circle_outline, size: 14, color: colors.onSurfaceVariant),
                        Text('${quiz.playCount} ${quiz.playCount == 1 ? 'play' : 'plays'}',
                          style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                      ],
                    ]),
                  ],
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                  Expanded(child: _MetricBox(icon: Icons.help_outline,
                    iconColor: const Color(0xFF3B82F6), label: 'Questions', value: '$questionCount')),
                  Expanded(child: _MetricBox(icon: Icons.emoji_events_outlined,
                    iconColor: const Color(0xFFF59E0B), label: 'Marks', value: '$totalMarks')),
                  Expanded(child: _MetricBox(icon: Icons.schedule,
                    iconColor: const Color(0xFF10B981), label: 'Duration', value: '$duration min')),
                ]),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: isDark ? .14 : .07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF6366F1)
                      .withValues(alpha: isDark ? .4 : .25)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                    Row(spacing: 6, children: [
                      Icon(Icons.verified_user_outlined, size: 17,
                        color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA)),
                      Text('Marking scheme', style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA))),
                    ]),
                    Row(children: [
                      Expanded(child: _ScoreCell(value: '+$quizMarksPerQuestion',
                        label: 'Correct', color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857))),
                      Expanded(child: _ScoreCell(value: '0', label: 'Incorrect',
                        color: isDark ? const Color(0xFFFB7185) : const Color(0xFFBE123C))),
                      Expanded(child: _ScoreCell(value: '0', label: 'Skipped', color: colors.onSurface)),
                    ]),
                    Divider(height: 1, color: colors.outlineVariant),
                    Row(spacing: 6, children: [
                      Icon(Icons.timer_outlined, size: 15, color: colors.onSurfaceVariant),
                      Expanded(child: Text('Auto-submits when time ends',
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant))),
                    ]),
                  ]),
                ),
                if (bestAttempt != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981)
                          .withValues(alpha: isDark ? 0.14 : 0.09),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF10B981)
                            .withValues(alpha: isDark ? 0.45 : 0.3),
                      ),
                    ),
                    child: Row(
                      spacing: 8,
                      children: [
                        const Icon(
                          Icons.check_circle_outline,
                          size: 18,
                          color: Color(0xFF10B981),
                        ),
                        Expanded(
                          child: Text(
                            'Your Best Performance',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF10B981),
                            ),
                          ),
                        ),
                        Text(
                          '${bestAttempt.score}/${bestAttempt.resolvedTotalMarks} (${bestAttempt.resolvedPercentage}%)',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Text('Select Mode', style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700)),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: _ModeCard(
                            isFun: false,
                            title: 'Strict Mode',
                            selected: selectedMode == 'test',
                            accent: colors.primary,
                            onTap: () =>
                                setModalState(() => selectedMode = 'test'),
                          ),
                        ),
                        Expanded(
                          child: _ModeCard(
                            isFun: true,
                            title: 'Fun Mode',
                            selected: selectedMode == 'fun',
                            accent: const Color(0xFFF59E0B),
                            onTap: () =>
                                setModalState(() => selectedMode = 'fun'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                FilledButton.icon(
                  style: selectedMode == 'fun' ? FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF6C55F), foregroundColor: const Color(0xFF34270D),
                  ) : null,
                  onPressed: () {
                    Navigator.pop(ctx);
                    onStartQuiz(selectedMode);
                  },
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(
                    selectedMode == 'fun'
                        ? 'Start Fun Quiz'
                        : bestAttempt != null
                            ? 'Retake Strict Quiz'
                            : 'Start Strict Quiz',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _MetricBox extends StatelessWidget {
  const _MetricBox({required this.icon, required this.iconColor,
    required this.label, required this.value});
  final IconData icon;
  final Color iconColor;
  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: .45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .6)),
      ),
      child: Column(spacing: 3, children: [
        Icon(icon, size: 20, color: iconColor),
        Text(value, textAlign: TextAlign.center, style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700)),
        Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant)),
      ]),
    );
  }
}

class _ScoreCell extends StatelessWidget {
  const _ScoreCell({required this.value, required this.label, required this.color});
  final String value, label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(spacing: 2, children: [
      Text(value, style: theme.textTheme.titleMedium?.copyWith(
        color: color, fontWeight: FontWeight.w700)),
      Text(label, textAlign: TextAlign.center, style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant)),
    ]);
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.isFun, required this.title,
    required this.selected, required this.accent, required this.onTap});
  final bool isFun, selected;
  final String title;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(button: true, selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero : const Duration(milliseconds: 180),
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          decoration: BoxDecoration(
            color: selected ? accent.withValues(alpha: .12) : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? accent : colors.outlineVariant,
              width: selected ? 1.5 : 1),
          ),
          child: Column(spacing: 4, children: [
            Align(alignment: Alignment.centerRight,
              child: Icon(selected ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 16, color: selected ? accent : colors.outline)),
            QuizModeGraphic(isFun: isFun, accent: accent),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700)),
            Text(isFun ? 'Learn while playing' : 'Real exam experience',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            Text(isFun ? 'Instant answer feedback' : 'Results after submission',
              textAlign: TextAlign.center, style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}
