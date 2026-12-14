import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../quiz_utils.dart';
import 'quiz_tags.dart';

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
                QuizTagsRow(
                  subject: quiz.subject,
                  semester: quiz.semester,
                  branch: quiz.branch,
                  difficulty: quiz.difficulty,
                  playCount: quiz.playCount,
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      quiz.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (quiz.description.isNotEmpty)
                      Text(
                        quiz.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                  ],
                ),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.35,
                  children: [
                    _MetricBox(
                      icon: Icons.help_outline,
                      iconColor: const Color(0xFF3B82F6),
                      label: 'Questions',
                      value: '$questionCount Qs',
                    ),
                    _MetricBox(
                      icon: Icons.emoji_events_outlined,
                      iconColor: const Color(0xFFF59E0B),
                      label: 'Total Marks',
                      value: '$totalMarks Marks',
                      sub: '($quizMarksPerQuestion/Q)',
                    ),
                    _MetricBox(
                      icon: Icons.schedule,
                      iconColor: const Color(0xFF10B981),
                      label: 'Duration',
                      value: '$duration Minutes',
                    ),
                    const _MetricBox(
                      icon: Icons.verified_user_outlined,
                      iconColor: Color(0xFFA855F7),
                      label: 'Marking',
                      value: '+$quizMarksPerQuestion Marks / Correct',
                      valueColor: Color(0xFF10B981),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1)
                        .withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(12),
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
                            Icons.auto_awesome,
                            size: 16,
                            color: Color(0xFF6366F1),
                          ),
                          Text(
                            'Marking Scheme & Rules',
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
                        'Every correct answer awards +$quizMarksPerQuestion Marks. There is no negative marking for incorrect or unanswered questions. Test auto-submits when the timer ends.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Select Mode',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Choose your experience',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: _ModeCard(
                            emoji: '🥲',
                            title: 'Strict Mode',
                            subtitle:
                                'Real exam condition. Answers revealed at the end.',
                            selected: selectedMode == 'test',
                            accent: colors.primary,
                            onTap: () =>
                                setModalState(() => selectedMode = 'test'),
                          ),
                        ),
                        Expanded(
                          child: _ModeCard(
                            emoji: '😃',
                            title: 'Fun Mode',
                            subtitle:
                                'Instant answer & feedback on every question!',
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
                  onPressed: () {
                    Navigator.pop(ctx);
                    onStartQuiz(selectedMode);
                  },
                  icon: const Icon(Icons.arrow_forward),
                  label: Text(
                    selectedMode == 'fun'
                        ? 'Start Fun Mode'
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
  const _MetricBox({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.sub,
    this.valueColor,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? sub;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          Row(
            spacing: 5,
            children: [
              Icon(icon, size: 14, color: iconColor),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: valueColor ?? colors.onSurface,
                  ),
                ),
                if (sub != null)
                  TextSpan(
                    text: ' $sub',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.10)
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? accent : colors.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              children: [
                Text(emoji, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (selected)
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
