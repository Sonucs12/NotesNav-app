import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'ui_spacing.dart';

/// Compact quiz list item based on the NotesNav web dashboard's list structure.
/// The card and hover styling remain native to the app.
class QuizListRow extends StatelessWidget {
  const QuizListRow({super.key, required this.quiz, required this.onTap});

  final QuizMetadata quiz;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subject = quiz.subject.trim();
    final difficulty = quiz.difficulty.trim();
    final details = [
      '${quiz.totalQuestions} questions',
      '${quiz.durationMinutes} min',
      if (difficulty.isNotEmpty)
        '${difficulty[0].toUpperCase()}${difficulty.substring(1)}',
    ].join(' • ');
    return InkWell(
      borderRadius: BorderRadius.circular(UiSpacing.rowRadius),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: UiSpacing.rowInner,
          vertical: 10,
        ),
        child: Row(
          spacing: 10,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colors.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.menu_book_outlined,
                size: 21, color: colors.onTertiaryContainer),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [
                  if (subject.isNotEmpty)
                    Text(subject, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.primary)),
                  Text(quiz.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant, fontWeight: FontWeight.w400,
                      height: 1.25,
                    )),
                  Text(details, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
