import 'package:flutter/material.dart';

import '../../../ui/widgets/ui_spacing.dart';

/// Keeps navigation outside the question scroll area in One by One mode.
class QuizSingleQuestionLayout extends StatelessWidget {
  const QuizSingleQuestionLayout({
    super.key,
    required this.index,
    required this.total,
    required this.question,
    required this.onPrevious,
    required this.onNext,
    required this.onFinish,
  });

  final int index;
  final int total;
  final Widget question;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            // A new question opens at its top, including palette jumps.
            key: ValueKey(index),
            primary: false,
            padding: UiSpacing.page.copyWith(top: 18, bottom: 12),
            child: question,
          ),
        ),
        SafeArea(
          top: false,
          minimum: UiSpacing.page.copyWith(top: 4),
          child: Row(
            spacing: 12,
            children: [
              if (index > 0)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPrevious,
                    icon: const Icon(Icons.chevron_left),
                    label: const Text('Previous'),
                  ),
                ),
              Expanded(
                child: FilledButton(
                  onPressed: index < total - 1 ? onNext : onFinish,
                  child: Text(index < total - 1 ? 'Next' : 'Finish Quiz'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
