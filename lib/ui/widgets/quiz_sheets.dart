import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'app_select.dart';

Future<void> showQuizDetailSheet({
  required BuildContext context,
  required QuizMetadata quiz,
  required void Function(String mode) onStartQuiz,
}) {
  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final colors = theme.colorScheme;
      final meta = [
        if (quiz.subject.isNotEmpty) quiz.subject,
        if (quiz.semester.isNotEmpty) quiz.semester,
        if (quiz.branch.isNotEmpty) quiz.branch,
      ];

      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              spacing: 10,
              children: [
                Icon(Icons.quiz_outlined, color: colors.primary),
                Expanded(
                  child: Text(quiz.title, style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            if (meta.isNotEmpty)
              Text(meta.join(' • '), style: theme.textTheme.bodyMedium),
            if (quiz.description.isNotEmpty)
              Text(quiz.description, style: theme.textTheme.bodyMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('${quiz.totalQuestions} Questions')),
                Chip(label: Text('${quiz.durationMinutes} min')),
                Chip(label: Text(quiz.difficulty.toUpperCase())),
              ],
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                onStartQuiz('test');
              },
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Start Test Mode (Timed)'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                onStartQuiz('fun');
              },
              icon: const Icon(Icons.lightbulb_outline),
              label: const Text('Practice Mode (Instant Answers)'),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> showQuizFilterSheet({
  required BuildContext context,
  required List<String> semesters,
  required List<String> branches,
  required String selectedSemester,
  required String selectedBranch,
  required String selectedDifficulty,
  required void Function(String semester, String branch, String difficulty) onApply,
}) {
  var sem = selectedSemester;
  var br = selectedBranch;
  var diff = selectedDifficulty;

  return showAppBottomSheet<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text('Filter Quizzes', style: Theme.of(ctx).textTheme.titleLarge),
            AppSelectGroup(
              children: [
                AppSelectRow<String>(
                  label: 'Semester',
                  value: sem,
                  options: [
                    const SelectOption(value: 'all', label: 'All Semesters'),
                    ...semesters.map((s) => SelectOption(value: s, label: s)),
                  ],
                  onChanged: (v) => setModalState(() => sem = v),
                ),
                AppSelectRow<String>(
                  label: 'Branch',
                  value: br,
                  options: [
                    const SelectOption(value: 'all', label: 'All Branches'),
                    ...branches.map((b) => SelectOption(value: b, label: b)),
                  ],
                  onChanged: (v) => setModalState(() => br = v),
                ),
                AppSelectRow<String>(
                  label: 'Difficulty',
                  value: diff,
                  options: const [
                    SelectOption(value: 'all', label: 'All Difficulties'),
                    SelectOption(value: 'easy', label: 'Easy'),
                    SelectOption(value: 'medium', label: 'Medium'),
                    SelectOption(value: 'hard', label: 'Hard'),
                  ],
                  onChanged: (v) => setModalState(() => diff = v),
                ),
              ],
            ),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onApply('all', 'all', 'all');
                    },
                    child: const Text('Reset'),
                  ),
                ),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      onApply(sem, br, diff);
                    },
                    child: const Text('Apply'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
