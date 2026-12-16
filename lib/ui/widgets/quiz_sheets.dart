import 'package:flutter/material.dart';

import 'app_bottom_sheet.dart';
import 'app_select.dart';

export '../../features/quiz/widgets/quiz_detail_sheet.dart'
    show showQuizDetailSheet;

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
    initialHeight: 430,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => SingleChildScrollView(
        primary: true,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            const SheetHeading(title: 'Filter quizzes', icon: Icons.filter_list_outlined),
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
    ),
  );
}
