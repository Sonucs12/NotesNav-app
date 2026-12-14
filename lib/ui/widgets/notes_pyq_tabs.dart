import 'package:flutter/material.dart';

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
    return SegmentedButton<String>(
      segments: [
        ButtonSegment(value: 'notes', label: Text('Notes ($notesCount)')),
        ButtonSegment(value: 'pyq', label: Text('PYQs ($pyqsCount)')),
      ],
      selected: {selected},
      showSelectedIcon: false,
      onSelectionChanged: (value) => onChanged(value.first),
    );
  }
}
