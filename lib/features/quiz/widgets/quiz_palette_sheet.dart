import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/app_segmented_tabs.dart';
import '../quiz_utils.dart';
import 'quiz_tags.dart';

Future<void> showQuizPaletteSheet({
  required BuildContext context,
  required QuizMetadata quiz,
  required List<QuizQuestionItem> questions,
  required Map<int, int> selected,
  required int currentIndex,
  required bool isFunMode,
  required bool viewAll,
  required ValueChanged<bool> onViewModeChanged,
  required ValueChanged<int> onJumpToQuestion,
  required VoidCallback onProceedToSubmit,
}) {
  var selectedViewAll = viewAll;
  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        final theme = Theme.of(ctx);
        final colors = theme.colorScheme;
        final summary = summarizeQuizAnswers(questions, selected);
        final answered = summary.correctCount + summary.wrongCount;

        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          const SheetHeading(
                            title: 'Question Palette',
                            icon: Icons.grid_view_outlined,
                            compact: true,
                          ),
                          Text(
                            'Jump directly to any question',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    QuizModeBadge(isFun: isFunMode),
                  ],
                ),
                QuizTagsRow(
                  subject: quiz.subject,
                  semester: quiz.semester,
                  branch: quiz.branch,
                ),
                // View toggle: All questions vs One by one
                AppSegmentedTabs<bool>(
                  selected: selectedViewAll,
                  onChanged: (all) {
                    setModalState(() => selectedViewAll = all);
                    onViewModeChanged(all);
                  },
                  items: const [
                    AppTabItem(value: true, label: 'All questions'),
                    AppTabItem(value: false, label: 'One by one'),
                  ],
                ),
                // Stats strip
                if (isFunMode)
                  Row(
                    spacing: 8,
                    children: [
                      _PaletteStat(
                        count: summary.correctCount,
                        label: 'Correct',
                        color: const Color(0xFF10B981),
                      ),
                      _PaletteStat(
                        count: summary.wrongCount,
                        label: 'Wrong',
                        color: const Color(0xFFF43F5E),
                      ),
                      _PaletteStat(
                        count: summary.unansweredCount,
                        label: 'Remaining',
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  )
                else
                  Row(
                    spacing: 8,
                    children: [
                      _PaletteStat(
                        count: answered,
                        label: 'Answered',
                        color: const Color(0xFF10B981),
                      ),
                      _PaletteStat(
                        count: summary.unansweredCount,
                        label: 'Unattempted',
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                // 5-column question grid inside bordered card
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.15,
                    ),
                    itemCount: questions.length,
                    itemBuilder: (_, i) {
                      final pick = selected[i];
                      final isCurrent = i == currentIndex;
                      final isCorrect = pick == questions[i].correctIndex;

                      const emerald = Color(0xFF10B981);
                      const rose = Color(0xFFF43F5E);

                      Color bg =
                          colors.surfaceContainerHighest.withValues(alpha: 0.5);
                      Color fg = colors.onSurfaceVariant;
                      Color border = colors.outlineVariant;
                      String? badgeText;
                      Color? badgeColor;

                      if (pick != null) {
                        if (!isFunMode) {
                          bg = emerald;
                          fg = Colors.white;
                          border = emerald;
                        } else if (isCorrect) {
                          bg = emerald;
                          fg = Colors.white;
                          border = emerald;
                          badgeText = '✓';
                          badgeColor = emerald;
                        } else {
                          bg = rose;
                          fg = Colors.white;
                          border = rose;
                          badgeText = '✗';
                          badgeColor = rose;
                        }
                      }

                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          Navigator.pop(ctx);
                          onJumpToQuestion(i);
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isCurrent ? colors.primary : border,
                                  width: isCurrent ? 2.2 : 1,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '${i + 1}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ),
                            if (badgeText != null)
                              Positioned(
                                right: -3,
                                bottom: -3,
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: colors.outlineVariant),
                                  ),
                                  child: Center(
                                    child: Text(
                                      badgeText,
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: badgeColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                // Legend
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: isFunMode
                      ? [
                          _LegendRow(
                            color: const Color(0xFF10B981),
                            mark: '✓',
                            text: 'Correct Answer (+$quizMarksPerQuestion Marks)',
                          ),
                          const _LegendRow(
                            color: Color(0xFFF43F5E),
                            mark: '✗',
                            text: 'Incorrect Answer',
                          ),
                          _LegendRow(
                            color: colors.surfaceContainerHighest,
                            text: 'Unattempted',
                          ),
                        ]
                      : [
                          const _LegendRow(
                            color: Color(0xFF10B981),
                            text: 'Answered (+$quizMarksPerQuestion Marks eligible)',
                          ),
                          _LegendRow(
                            color: colors.surfaceContainerHighest,
                            text: 'Unattempted',
                          ),
                        ],
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    onProceedToSubmit();
                  },
                  child: const Text('Proceed to Submit Test'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _PaletteStat extends StatelessWidget {
  const _PaletteStat({
    required this.count,
    required this.label,
    required this.color,
  });

  final int count;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Column(
          spacing: 2,
          children: [
            Text(
              '$count',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.text,
    this.mark,
  });

  final Color color;
  final String text;
  final String? mark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      spacing: 8,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
          child: mark == null
              ? null
              : Center(
                  child: Text(
                    mark!,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
        ),
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
