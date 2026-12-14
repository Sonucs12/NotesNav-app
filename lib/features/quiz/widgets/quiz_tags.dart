import 'package:flutter/material.dart';

class QuizTagChip extends StatelessWidget {
  const QuizTagChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.45 : 0.30),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: color),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isDark ? color.withValues(alpha: 0.95) : color,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class QuizTagsRow extends StatelessWidget {
  const QuizTagsRow({
    super.key,
    this.subject = '',
    this.semester = '',
    this.branch = '',
    this.difficulty,
    this.playCount,
  });

  final String subject;
  final String semester;
  final String branch;
  final String? difficulty;
  final int? playCount;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final diff = difficulty?.trim().toLowerCase() ?? '';
    final diffColor = switch (diff) {
      'easy' => const Color(0xFF10B981),
      'hard' => const Color(0xFFF43F5E),
      _ => const Color(0xFFF59E0B),
    };
    final diffLabel = diff.isEmpty
        ? ''
        : '${diff[0].toUpperCase()}${diff.substring(1)}';

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (subject.trim().isNotEmpty)
          QuizTagChip(
            label: subject.trim(),
            color: const Color(0xFF6366F1),
            icon: Icons.menu_book_outlined,
          ),
        if (semester.trim().isNotEmpty)
          QuizTagChip(
            label: semester.trim(),
            color: const Color(0xFF8B5CF6),
            icon: Icons.layers_outlined,
          ),
        if (branch.trim().isNotEmpty)
          QuizTagChip(
            label: branch.trim(),
            color: const Color(0xFF0EA5E9),
            icon: Icons.school_outlined,
          ),
        if (diffLabel.isNotEmpty)
          QuizTagChip(label: diffLabel, color: diffColor),
        if (playCount != null && playCount! > 0)
          QuizTagChip(
            label: '$playCount plays',
            color: colors.onSurfaceVariant,
            icon: Icons.play_circle_outline,
          ),
      ],
    );
  }
}

class QuizModeBadge extends StatelessWidget {
  const QuizModeBadge({super.key, required this.isFun});

  final bool isFun;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = isFun ? const Color(0xFFF59E0B) : colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isFun
            ? const Color(0xFFF59E0B).withValues(alpha: 0.14)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isFun
              ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
              : colors.outlineVariant,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (isFun) Icon(Icons.auto_awesome, size: 12, color: color),
          Text(
            isFun ? 'Fun Mode' : 'Strict Mode',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
          ),
        ],
      ),
    );
  }
}
