import 'package:flutter/material.dart';

import '../../models/note_models.dart';

/// Compact shared course summary for My Notes and Quizzes.
class CourseSelectionRow extends StatelessWidget {
  const CourseSelectionRow({
    super.key,
    required this.profile,
    required this.onChangeTap,
  });

  final UserProfileData profile;
  final VoidCallback onChangeTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const indigo = Color(0xFF6366F1);

    final parts = [
      if (profile.branch.trim().isNotEmpty) profile.branch.trim(),
      if (profile.semester.trim().isNotEmpty) profile.semester.trim(),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: indigo.withValues(alpha: isDark ? 0.12 : 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: indigo.withValues(alpha: isDark ? 0.38 : 0.25),
        ),
      ),
      child: Row(
        spacing: 10,
        children: [
          const Icon(Icons.school_outlined, size: 18, color: indigo),
          Expanded(
            child: parts.isNotEmpty
                ? Text(
                    parts.join(' · '),
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600, color: colors.onSurface, height: 1.25,
                    ),
                  )
                : Text(
                    'Select your course',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
          ),
          TextButton(
            onPressed: onChangeTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              parts.isNotEmpty ? 'Change' : 'Set',
              style: theme.textTheme.labelMedium?.copyWith(
                color: indigo,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
