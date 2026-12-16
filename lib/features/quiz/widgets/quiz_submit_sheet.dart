import 'package:flutter/material.dart';

import '../../../ui/widgets/app_bottom_sheet.dart';
import '../quiz_utils.dart';

Future<bool> showQuizSubmitSheet({
  required BuildContext context,
  required int totalQuestions,
  required int answeredCount,
}) async {
  final unansweredCount = (totalQuestions - answeredCount).clamp(0, totalQuestions);
  final totalMarks = totalQuestions * quizMarksPerQuestion;

  final confirmed = await showAppBottomSheet<bool>(
    context: context,
    initialHeight: 390,
    builder: (ctx) {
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
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981)
                        .withValues(alpha: isDark ? 0.18 : 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.send_outlined,
                    size: 22,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
              Text(
                'Ready to Submit Quiz?',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Please review your test status before finalizing your submission.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    _SubmitStat(
                      label: 'Total Qs',
                      value: '$totalQuestions',
                      color: colors.onSurface,
                    ),
                    _SubmitStat(
                      label: 'Answered',
                      value: '$answeredCount',
                      color: const Color(0xFF10B981),
                    ),
                    _SubmitStat(
                      label: 'Unattempted',
                      value: '$unansweredCount',
                      color: const Color(0xFFF43F5E),
                    ),
                  ],
                ),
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
                child: Text(
                  '⭐ Total Marks Possible: $totalMarks Marks ($quizMarksPerQuestion Marks / Correct Question)',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFFA5B4FC)
                        : const Color(0xFF4338CA),
                  ),
                ),
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Keep Practicing'),
                    ),
                  ),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Yes, Submit Test'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  return confirmed == true;
}

class _SubmitStat extends StatelessWidget {
  const _SubmitStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        spacing: 2,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
