import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'ui_spacing.dart';
import 'list_row_style.dart';

/// Compact quiz list item based on the NotesNav web dashboard's list structure.
/// The card and hover styling remain native to the app.
class QuizListRow extends StatelessWidget {
  QuizListRow({
    super.key,
    required QuizMetadata quiz,
    required this.onTap,
  })  : title = quiz.title,
        subtitle = quiz.subject.trim(),
        icon = Icons.menu_book_outlined;

  /// Same row for a subject: subject name as the title and the quiz count below.
  QuizListRow.subject({
    super.key,
    required String name,
    required int count,
    required this.onTap,
  })  : title = name,
        subtitle = count == 1 ? '1 quiz' : '$count quizzes',
        icon = Icons.folder_outlined;

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
              child: Icon(icon,
                size: 21, color: colors.onTertiaryContainer),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: materialListTitleStyle(context)),
                  if (subtitle.isNotEmpty)
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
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
