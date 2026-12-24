import 'package:flutter/material.dart';

import '../../ui/widgets/section_card.dart';
import '../library_space/library_store.dart';
import 'reading_position_store.dart';

class ReadingResume {
  const ReadingResume(this.entry, this.position);
  final LibraryEntry entry;
  final ReadingPosition position;

  /// Linked files are opened with a library-prefixed ID; catalog/reference
  /// PDFs and web PDFs use the same ID as in the shared reader.
  static String documentId(LibraryEntry entry) => entry.recentNote?.id ??
      (entry.id.startsWith('web-') ? entry.id : 'library-${entry.id}');
}

ReadingResume? latestReadingResume(Iterable<LibraryEntry> entries,
    Map<String, ReadingPosition> positions) {
  ReadingResume? best;
  for (final entry in entries) {
    if (entry.folder || entry.isStudioPdf) continue;
    final position = positions[ReadingResume.documentId(entry)];
    if (position == null || position.page <= 1) continue;
    final previous = best;
    if (previous == null || position.updatedAt > previous.position.updatedAt ||
        (position.updatedAt == previous.position.updatedAt && entry.opened > previous.entry.opened)) {
      best = ReadingResume(entry, position);
    }
  }
  return best;
}

/// Single actionable card; hidden until there is a recorded page beyond page 1.
class ContinueReadingCard extends StatelessWidget {
  const ContinueReadingCard({super.key, required this.resume, required this.onResume});
  final ReadingResume resume;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final position = resume.position;
    return SectionCard(icon: Icons.menu_book_outlined, title: 'Continue reading',
      children: [
        Text(resume.entry.name, maxLines: 2, overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium),
        LinearProgressIndicator(value: position.fraction,
          semanticsLabel: 'Reading position'),
        Row(children: [
          Expanded(child: Text('Page ${position.page} of ${position.total}',
            style: theme.textTheme.bodySmall)),
          FilledButton.tonal(onPressed: onResume, child: const Text('Resume')),
        ]),
      ]);
  }
}
