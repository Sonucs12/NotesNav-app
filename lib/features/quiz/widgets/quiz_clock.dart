import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../quiz_utils.dart';

/// Updates the timer without rebuilding the quiz.
class QuizClock extends StatelessWidget {
  const QuizClock({super.key, required this.secondsLeft});
  final ValueListenable<int> secondsLeft;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: secondsLeft,
    builder: (context, seconds, _) {
      final colors = Theme.of(context).colorScheme;
      final urgent = seconds < quizUrgentSeconds;
      return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: urgent
                    ? const Color(0xFFF43F5E).withValues(alpha: 0.14)
                    : colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color:
                      urgent ? const Color(0xFFF43F5E) : colors.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Icon(
                    Icons.schedule,
                    size: 13,
                    color: urgent ? const Color(0xFFF43F5E) : colors.primary,
                  ),
                  Text(
                    formatQuizClock(seconds),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: urgent
                              ? const Color(0xFFF43F5E)
                              : colors.onSurface,
                        ),
                  ),
                ],
              ),
            );
    },
  );
}
