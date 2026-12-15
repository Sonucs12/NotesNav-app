import 'package:flutter/material.dart';

import '../../../ui/widgets/app_badge.dart';

/// Shared metadata badge used in quiz sheets and score reviews.
class QuizTagChip extends StatelessWidget {
  const QuizTagChip({super.key, required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => AppBadge(label: label, icon: icon);
}

class QuizTagsRow extends StatelessWidget {
  const QuizTagsRow({
    super.key,
    this.subject = '',
    this.semester = '',
    this.branch = '',
    this.difficulty,
    this.playCount,
    this.leading,
    this.alignment = WrapAlignment.start,
  });

  final String subject;
  final String semester;
  final String branch;
  final String? difficulty;
  final int? playCount;
  final Widget? leading;
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final diff = difficulty?.trim() ?? '';
    final diffLabel = diff.isEmpty ? '' : '${diff[0].toUpperCase()}${diff.substring(1)}';
    return Wrap(
      alignment: alignment,
      spacing: 6,
      runSpacing: 6,
      children: [
        if (leading != null) leading!,
        if (subject.trim().isNotEmpty)
          QuizTagChip(label: subject.trim(), icon: Icons.menu_book_outlined),
        if (semester.trim().isNotEmpty)
          QuizTagChip(label: semester.trim(), icon: Icons.layers_outlined),
        if (branch.trim().isNotEmpty)
          QuizTagChip(label: branch.trim(), icon: Icons.school_outlined),
        if (diffLabel.isNotEmpty) QuizTagChip(label: diffLabel),
        if (playCount != null && playCount! > 0)
          QuizTagChip(label: '$playCount ${playCount == 1 ? 'play' : 'plays'}',
            icon: Icons.play_circle_outline),
      ],
    );
  }
}

class QuizModeBadge extends StatelessWidget {
  const QuizModeBadge({super.key, required this.isFun});
  final bool isFun;

  @override
  Widget build(BuildContext context) => QuizTagChip(
    label: isFun ? 'Fun Mode' : 'Strict Mode',
    icon: isFun ? Icons.sentiment_very_satisfied_outlined : Icons.assignment_outlined,
  );
}
