import 'package:flutter/material.dart';

import '../../features/quiz/quiz_utils.dart';
import '../../models/note_models.dart';
import 'ui_spacing.dart';

/// Full-bleed rectangular hover. The arrow belongs to the title row only.
class QuizAttemptRow extends StatelessWidget {
  const QuizAttemptRow({super.key, required this.attempt, required this.onTap});
  final QuizAttemptRecord attempt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = '${formatAttemptDate(attempt.completedAtIso)} · '
        '${attempt.resolvedCorrectCount}/${attempt.total} (${attempt.resolvedPercentage}%)';
    return InkWell(
      borderRadius: BorderRadius.zero,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowInner + UiSpacing.rowOuter, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(child: Text(attempt.quizTitle,
                  maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500, color: colors.onSurface,
                  ),
                )),
                Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant),
              ],
            ),
            FittedBox(
              alignment: Alignment.centerLeft,
              fit: BoxFit.scaleDown,
              child: Text(details, maxLines: 1, softWrap: false,
                semanticsLabel: '${formatAttemptDate(attempt.completedAtIso)}, ${attempt.resolvedCorrectCount} of ${attempt.total} correct, ${attempt.resolvedPercentage} percent',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ),
          ],
        ),
      ),
    );
  }
}
