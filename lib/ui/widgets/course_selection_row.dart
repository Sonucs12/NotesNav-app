import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'education_select_sheet.dart';
import 'list_row_style.dart';

/// Compact shared course summary for My Notes and Quizzes.
class CourseSelectionRow extends StatelessWidget {
  const CourseSelectionRow({
    super.key,
    required this.profile,
    required this.onChangeTap,
    required this.isSignedIn,
    required this.onLoginTap,
  });

  final UserProfileData profile;
  final VoidCallback onChangeTap;
  final bool isSignedIn;
  final VoidCallback onLoginTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleStyle = materialListTitleStyle(context);
    const indigo = Color(0xFF6366F1);

    final complete = isSignedIn && hasCompleteCourse(profile);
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
            child: Text(
              complete ? parts.join(' · ') : 'Select your course',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: titleStyle.copyWith(fontSize: (titleStyle.fontSize ?? 16) - 1),
            ),
          ),
          TextButton(
            onPressed: isSignedIn ? onChangeTap : onLoginTap,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              !isSignedIn ? 'Login' : complete ? 'Change' : 'Set',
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
