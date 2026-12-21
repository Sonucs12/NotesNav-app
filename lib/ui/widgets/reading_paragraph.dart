import 'package:flutter/material.dart';

/// Shared reading style for Guide and About. Double asterisks mark key terms.
class ReadingParagraph extends StatelessWidget {
  const ReadingParagraph(this.content, {super.key});
  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = content.split('**');
    final emphasis = TextStyle(
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurface,
    );
    return Text.rich(
      TextSpan(children: [
        for (final (index, part) in parts.indexed)
          TextSpan(text: part, style: index.isOdd ? emphasis : null),
      ]),
      style: theme.textTheme.bodyMedium?.copyWith(
        fontSize: 15, height: 1.4, letterSpacing: 0,
      ),
    );
  }
}
