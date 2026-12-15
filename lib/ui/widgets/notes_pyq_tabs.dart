import 'package:flutter/material.dart';

import 'app_segmented_tabs.dart';

class NotesPyqTabs extends StatelessWidget {
  const NotesPyqTabs({
    super.key,
    required this.selected,
    required this.notesCount,
    required this.pyqsCount,
    required this.onChanged,
    this.compact = true,
  });

  final String selected; // 'notes' | 'pyq'
  final int notesCount;
  final int pyqsCount;
  final ValueChanged<String> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AppSegmentedTabs<String>(
      selected: selected,
      compact: compact,
      onChanged: onChanged,
      items: [
        AppTabItem(value: 'notes', label: 'Notes', count: notesCount),
        AppTabItem(value: 'pyq', label: 'PYQs', count: pyqsCount),
      ],
    );
  }
}
