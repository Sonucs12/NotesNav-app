import 'package:flutter/material.dart';

import '../../models/note_models.dart';

Future<void> showQuizDetailSheet({
  required BuildContext context,
  required QuizMetadata quiz,
  required void Function(String mode) onStartQuiz,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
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

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text('Filter Quizzes', style: Theme.of(ctx).textTheme.titleLarge),
            DropdownButtonFormField<String>(
              value: sem,
              decoration: const InputDecoration(labelText: 'Semester'),
              items: [
                const DropdownMenuItem(value: 'all', child: Text('All Semesters')),
                ...semesters.map((s) => DropdownMenuItem(value: s, child: Text(s))),
              ],
              onChanged: (v) => setModalState(() => sem = v ?? 'all'),
            ),
            DropdownButtonFormField<String>(
              value: br,
              decoration: const InputDecoration(labelText: 'Branch'),
              items: [
                const DropdownMenuItem(value: 'all', child: Text('All Branches')),
                ...branches.map((b) => DropdownMenuItem(value: b, child: Text(b))),
              ],
              onChanged: (v) => setModalState(() => br = v ?? 'all'),
            ),
            DropdownButtonFormField<String>(
              value: diff,
              decoration: const InputDecoration(labelText: 'Difficulty'),
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All Difficulties')),
                DropdownMenuItem(value: 'easy', child: Text('Easy')),
                DropdownMenuItem(value: 'medium', child: Text('Medium')),
                DropdownMenuItem(value: 'hard', child: Text('Hard')),
              ],
              onChanged: (v) => setModalState(() => diff = v ?? 'all'),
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
