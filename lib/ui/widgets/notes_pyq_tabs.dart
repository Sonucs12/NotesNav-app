import 'package:flutter/material.dart';

import 'app_segmented_tabs.dart';

class NotesPyqTabs extends StatelessWidget {
  const NotesPyqTabs({
    super.key,
    required this.selected,
    required this.notesCount,
    required this.pyqsCount,
    required this.onChanged,
  });

  final String selected; // 'notes' | 'pyq'
  final int notesCount;
  final int pyqsCount;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppSegmentedTabs<String>(
      selected: selected,
      onChanged: onChanged,
      items: [
        AppTabItem(value: 'notes', label: 'Notes ($notesCount)'),
        AppTabItem(value: 'pyq', label: 'PYQs ($pyqsCount)'),
      ],
    );
  }
}
