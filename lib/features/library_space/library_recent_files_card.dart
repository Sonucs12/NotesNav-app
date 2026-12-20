import 'package:flutter/material.dart';
import '../../core/utils/file_size.dart';
import '../../ui/widgets/note_tile.dart';
import '../../ui/widgets/note_type_icon.dart';
import '../../ui/widgets/section_card.dart';
import '../../ui/widgets/ui_spacing.dart';
import 'library_store.dart';

List<LibraryEntry> libraryRecentFiles(List<LibraryEntry> entries) {
  final files = entries.where((e) => !e.folder && !e.isStudioPdf);
  final pinned = files.where((e) => e.recentPinnedAt > 0).toList()
    ..sort((a, b) {
      final order = b.recentPinnedAt.compareTo(a.recentPinnedAt);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  final recent = files.where((e) => e.opened > 0 && e.recentPinnedAt == 0).toList()
    ..sort((a, b) {
      final order = b.opened.compareTo(a.opened);
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
  // Never evict a pinned file just because newer PDFs were opened.
  return [...pinned, ...recent.take(pinned.length < 10 ? 10 - pinned.length : 0)];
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
class _LibraryRecentFilesCardState extends State<LibraryRecentFilesCard>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  late bool _expanded = widget.initiallyExpanded;
  late final _animation = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 250), value: _expanded ? 1 : 0);
  late final _size = CurvedAnimation(parent: _animation, curve: Curves.easeInOutCubic);

  @override
  void initState() {
    super.initState();
    _animation.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    // Release the hidden rows only after the closing transition has finished.
    if (status == AnimationStatus.dismissed && !_expanded && mounted) setState(() {});
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = _expanded ? 1 : 0;
    } else if (_expanded) {
      _animation.forward();
    } else {
      _animation.reverse();
    }
  }

  @override
  void dispose() {
    _animation.removeStatusListener(_onStatus);
    _size.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SectionCard(icon: Icons.history, title: widget.title,
      onHeaderTap: _toggle,
      childSpacing: 0,
      trailing: IconButton(tooltip: _expanded ? 'Collapse recent files' : 'Expand recent files',
        icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more),
        onPressed: _toggle),
      children: [
        if (_expanded || !_animation.isDismissed) SectionCardRows(children: [
          SizeTransition(sizeFactor: _size, axisAlignment: -1,
            child: IgnorePointer(ignoring: !_expanded, child: ExcludeSemantics(
              excluding: !_expanded, child: Padding(
                padding: const EdgeInsets.only(top: UiSpacing.cardGap),
                child: RepaintBoundary(child: SectionCardRows(children: [
          for (final entry in widget.entries) CompactNoteRow(key: ValueKey(entry.id),
            leading: entry.recentNote?.isPyq == true || (entry.id.startsWith('web-') && entry.parent == 'pyq')
              ? const NoteTypeIcon.pyq() : entry.recentNote != null && !entry.id.startsWith('web-') && !entry.id.startsWith('studio-')
                ? const NoteTypeIcon.notes() : const NoteTypeIcon.pdf(),
            title: entry.name, subtitle: entry.size > 0 ? formatFileSize(entry.size) : 'Size unavailable',
            trailing: widget.downloadNoteId == null
              ? IconButton(tooltip: 'File options', icon: const Icon(Icons.more_vert),
                  onPressed: () => widget.onOptions(entry))
              : PdfDownloadIconButton(noteId: widget.downloadNoteId!(entry), isSavedOffline: false,
                  onPressed: null, idleChild: IconButton(tooltip: 'File options',
                    icon: const Icon(Icons.more_vert), onPressed: () => widget.onOptions(entry))),
            onTap: () => widget.onOpen(entry),
            onLongPress: widget.downloadNoteId == null ? null : () => widget.onOptions(entry)),
                ])),
              ),
            )),
          ),
        ]),
      ]);
  }
}
