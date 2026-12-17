import 'package:flutter/material.dart';
import '../../core/utils/file_size.dart';
import '../../ui/widgets/note_tile.dart';
import '../../ui/widgets/section_card.dart';
import 'library_store.dart';

List<LibraryEntry> libraryRecentFiles(List<LibraryEntry> entries) {
  final sorted = entries.where((e) => !e.folder && e.opened > 0).toList()
    ..sort((a, b) => b.opened.compareTo(a.opened));
  return sorted.take(5).toList(growable: false);
}

/// The recent list never enters the file manager's selection mode.
class LibraryRecentFilesCard extends StatefulWidget {
  const LibraryRecentFilesCard({super.key, required this.entries, required this.initiallyExpanded,
    required this.onOpen, required this.onOptions});
  final List<LibraryEntry> entries;
  final bool initiallyExpanded;
  final ValueChanged<LibraryEntry> onOpen, onOptions;
  @override
  State<LibraryRecentFilesCard> createState() => _LibraryRecentFilesCardState();
}
class _LibraryRecentFilesCardState extends State<LibraryRecentFilesCard> with AutomaticKeepAliveClientMixin {
  late bool _expanded = widget.initiallyExpanded;
  @override bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SectionCard(icon: Icons.history, title: 'Recent files',
      trailing: IconButton(tooltip: _expanded ? 'Collapse recent files' : 'Expand recent files',
        icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
        onPressed: () => setState(() => _expanded = !_expanded)),
      children: [
        if (_expanded) SectionCardRows(children: [
          for (final entry in widget.entries) CompactNoteRow(
            leading: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF7777), size: 28),
            title: entry.name, subtitle: entry.size > 0 ? formatFileSize(entry.size) : 'Size unavailable',
            trailing: IconButton(tooltip: 'File options', icon: const Icon(Icons.more_vert),
              onPressed: () => widget.onOptions(entry)),
            onTap: () => widget.onOpen(entry)),
        ]),
      ]);
  }
}
