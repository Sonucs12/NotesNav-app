import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import 'quiz_ask_ai_button.dart';

enum _OptState { idle, selected, correct, wrong }

class QuizQuestionCard extends StatelessWidget {
  const QuizQuestionCard({
    super.key,
    required this.question,
    required this.index,
    required this.total,
    required this.selectedOption,
    required this.isFunMode,
    required this.revealed,
    required this.onSelectOption,
    this.onClearOption,
    this.showHint = false,
    this.subject = '',
    this.quizTitle = '',
  });

  final QuizQuestionItem question;
  final int index;
  final int total;
  final int? selectedOption;
  final bool isFunMode;
  final bool revealed;
  final ValueChanged<int> onSelectOption;
  final VoidCallback? onClearOption;
  final bool showHint;
  final String subject;
  final String quizTitle;

  _OptState _optionState(int optIndex) {
    if (isFunMode && selectedOption != null) {
      if (optIndex == selectedOption) {
        return optIndex == question.correctIndex
            ? _OptState.correct
            : _OptState.wrong;
      }
      if (optIndex == question.correctIndex && revealed) {
        return _OptState.correct;
      }
      return _OptState.idle;
    }
    return selectedOption == optIndex ? _OptState.selected : _OptState.idle;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locked = isFunMode && selectedOption != null;
    final isCorrectPick = selectedOption == question.correctIndex;
    final showFeedback = locked && (isCorrectPick || revealed);
    final reserveClear = !isFunMode && onClearOption != null;
    final canClear = reserveClear && selectedOption != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: reserveClear ? 6 : 12,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${index + 1}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(
                text: '/$total.  ',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
              TextSpan(
                text: question.question,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < question.options.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _OptionRow(
                  letter: String.fromCharCode(65 + i),
                  text: question.options[i],
                  state: _optionState(i),
                  disabled: locked,
                  onTap: () => onSelectOption(i),
                ),
              ],
            ],
          ),
        ),
        // Reserve the same compact footer whether or not an answer is
        // selected. The question title always has its full available width.
        if (reserveClear)
          SizedBox(
            height: 36,
            child: Align(
              alignment: Alignment.centerRight,
              child: canClear ? Tooltip(
                message: 'Clear selection',
                child: TextButton.icon(
                  onPressed: onClearOption,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Clear selection'),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.error,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ) : null,
            ),
          ),
        if (showFeedback)
          _FeedbackBanner(
            isCorrect: isCorrectPick,
            explanation: question.explanation,
            question: question,
            subject: subject,
            quizTitle: quizTitle,
          ),
        if (showHint)
          Text(
            locked
                ? '✅ Answer recorded. Review above or move to Next.'
                : '💡 Tap an option to select',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.letter,
    required this.text,
    required this.state,
    required this.disabled,
    required this.onTap,
  });

  final String letter;
  final String text;
  final _OptState state;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    const emerald = Color(0xFF10B981);
    const rose = Color(0xFFF43F5E);

    final bgColor = switch (state) {
      _OptState.idle => Colors.transparent,
      _OptState.selected => emerald.withValues(alpha: isDark ? 0.16 : 0.10),
      _OptState.correct => emerald.withValues(alpha: isDark ? 0.22 : 0.14),
      _OptState.wrong => rose.withValues(alpha: isDark ? 0.22 : 0.14),
    };

    final badgeColor = switch (state) {
      _OptState.idle => colors.onSurfaceVariant,
      _OptState.selected || _OptState.correct => emerald,
      _OptState.wrong => rose,
    };

    final IconData? statusIcon = switch (state) {
      _OptState.idle => null,
      _OptState.selected || _OptState.correct => Icons.check_circle_outline,
      _OptState.wrong => Icons.cancel_outlined,
    };

    return Material(
      color: bgColor,
      child: InkWell(
        onTap: disabled ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              SizedBox(
                width: 22,
                // Keep the marker's text metrics in every state, including
                // large accessibility fonts. Swapping a letter for an icon
                // must never change the height of the option row.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 20),
                  child: Stack(
                    alignment: Alignment.topLeft,
                    children: [
                      ExcludeSemantics(
                        excluding: statusIcon != null,
                        child: Opacity(
                          opacity: statusIcon == null ? 1 : 0,
                          child: Text(
                            '$letter)',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.clip,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ),
                      if (statusIcon != null)
                        Positioned(top: 0, left: 0,
                          child: Icon(statusIcon, size: 20, color: badgeColor)),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurface,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({
    required this.isCorrect,
    required this.explanation,
    required this.question,
    required this.subject,
    required this.quizTitle,
  });

  final bool isCorrect;
  final String explanation;
  final QuizQuestionItem question;
  final String subject;
  final String quizTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tone = isCorrect ? const Color(0xFF10B981) : const Color(0xFFF43F5E);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tone.withValues(alpha: isDark ? 0.5 : 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            spacing: 8,
            children: [
              Text(isCorrect ? '🎉' : '❌', style: const TextStyle(fontSize: 16)),
              Text(
                isCorrect ? 'Correct!' : 'Wrong answer',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: tone,
                ),
              ),
            ],
          ),
          if (explanation.isNotEmpty)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Explanation: ',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                  TextSpan(
                    text: explanation,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          QuizAskAiButton(question: question, subject: subject, quizTitle: quizTitle),
        ],
      ),
    );
  }
}
