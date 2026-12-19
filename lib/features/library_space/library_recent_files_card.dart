import 'package:flutter/material.dart';
import '../../core/utils/file_size.dart';
import '../../ui/widgets/note_tile.dart';
import '../../ui/widgets/section_card.dart';
import 'library_store.dart';

List<LibraryEntry> libraryRecentFiles(List<LibraryEntry> entries) {
  final pinned = entries.where((e) => !e.folder && e.recentPinnedAt > 0).toList()
    ..sort((a, b) {
      final order = b.recentPinnedAt.compareTo(a.recentPinnedAt);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  final recent = entries.where((e) => !e.folder && e.opened > 0 && e.recentPinnedAt == 0).toList()
    ..sort((a, b) {
      final order = b.opened.compareTo(a.opened);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  // Never evict a pinned file just because newer PDFs were opened.
  return [...pinned, ...recent.take(pinned.length < 5 ? 5 - pinned.length : 0)];
}

/// The recent list never enters the file manager's selection mode.
class LibraryRecentFilesCard extends StatefulWidget {
  const LibraryRecentFilesCard({super.key, required this.entries, required this.initiallyExpanded,
    required this.onOpen, required this.onOptions, this.title = 'Recent files', this.downloadNoteId});
  final List<LibraryEntry> entries;
  final String title;
  final String Function(LibraryEntry)? downloadNoteId;
  final bool initiallyExpanded;
  final ValueChanged<LibraryEntry> onOpen, onOptions;
  @override
  State<LibraryRecentFilesCard> createState() => _LibraryRecentFilesCardState();
}
class _LibraryRecentFilesCardState extends State<LibraryRecentFilesCard> with AutomaticKeepAliveClientMixin {
  late bool _expanded = widget.initiallyExpanded;
  void _toggle() => setState(() => _expanded = !_expanded);
  @override bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SectionCard(icon: Icons.history, title: widget.title,
      onHeaderTap: _toggle,
      trailing: IconButton(tooltip: _expanded ? 'Collapse recent files' : 'Expand recent files',
        icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
        onPressed: _toggle),
      children: [
        if (_expanded) SectionCardRows(children: [
          for (final entry in widget.entries) CompactNoteRow(key: ValueKey(entry.id),
            leading: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF7777), size: 28),
            title: entry.name, subtitle: entry.size > 0 ? formatFileSize(entry.size) : 'Size unavailable',
            trailing: widget.downloadNoteId == null
              ? IconButton(tooltip: 'File options', icon: const Icon(Icons.more_vert),
                  onPressed: () => widget.onOptions(entry))
              : PdfDownloadIconButton(noteId: widget.downloadNoteId!(entry), isSavedOffline: false,
                  onPressed: null, idleChild: IconButton(tooltip: 'File options',
                    icon: const Icon(Icons.more_vert), onPressed: () => widget.onOptions(entry))),
            onTap: () => widget.onOpen(entry),
            onLongPress: widget.downloadNoteId == null ? null : () => widget.onOptions(entry)),
        ]),
      ]);
  }
}
