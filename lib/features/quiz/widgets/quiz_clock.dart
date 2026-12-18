import 'dart:ui' show FontFeature;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../quiz_utils.dart';

/// Isolate the changing digits from the surrounding quiz and timer chrome.
class QuizClock extends StatefulWidget {
  const QuizClock({super.key, required this.secondsLeft});
  final ValueListenable<int> secondsLeft;

  @override
  State<QuizClock> createState() => _QuizClockState();
}

class _QuizClockState extends State<QuizClock> {
  static const _urgentColor = Color(0xFFF43F5E);
  late bool _urgent;

  @override
  void initState() {
    super.initState();
    _urgent = widget.secondsLeft.value < quizUrgentSeconds;
    widget.secondsLeft.addListener(_onTick);
  }

  void _onTick() {
    final urgent = widget.secondsLeft.value < quizUrgentSeconds;
    if (urgent != _urgent) setState(() => _urgent = urgent);
  }

  @override
  void didUpdateWidget(covariant QuizClock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.secondsLeft != widget.secondsLeft) {
      oldWidget.secondsLeft.removeListener(_onTick);
      _urgent = widget.secondsLeft.value < quizUrgentSeconds;
      widget.secondsLeft.addListener(_onTick);
    }
  }

  @override
  void dispose() {
    widget.secondsLeft.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: _urgent ? _urgentColor : colors.onSurface,
    );
    return RepaintBoundary(
      child: Container(
        key: const ValueKey('quiz-clock-chrome'),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: _urgent ? _urgentColor.withValues(alpha: 0.14) : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _urgent ? _urgentColor : colors.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(Icons.schedule, size: 13, color: _urgent ? _urgentColor : colors.primary),
            RepaintBoundary(child: ValueListenableBuilder<int>(
              valueListenable: widget.secondsLeft,
              builder: (_, seconds, __) => Text(formatQuizClock(seconds), style: style),
            )),
          ],
        ),
      ),
    );
  }
}
