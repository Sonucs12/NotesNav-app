import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'ui_spacing.dart';
import 'list_row_style.dart';

/// Compact quiz list item based on the NotesNav web dashboard's list structure.
/// The card and hover styling remain native to the app.
class QuizListRow extends StatelessWidget {
  const QuizListRow({
    super.key,
    required this.quiz,
    required this.onTap,
  });

  final QuizMetadata quiz;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final subject = quiz.subject.trim();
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
                spacing: 4,
                children: [
                  Text(quiz.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: materialListTitleStyle(context)),
                  if (subject.isNotEmpty)
                    Text(subject, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: colors.primary)),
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
