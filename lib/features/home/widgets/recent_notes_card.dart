import 'dart:async';

import 'package:flutter/material.dart';

import '../../../models/note_models.dart';
import '../../../services/notes_repository.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../ui/widgets/note_options_sheet.dart';
import '../../../ui/widgets/note_tile.dart';
import '../../../ui/widgets/section_card.dart';

/// Five newest PDFs on the dashboard. Rows, lock state, offline save and the
/// long-press sheet are the same as My Notes; opening a locked note shows the
/// same unlock sheet through [onOpenNote].
class RecentNotesCard extends StatefulWidget {
  const RecentNotesCard({super.key, required this.repo, required this.offlineService,
    required this.isUnlocked, required this.offlineIds, required this.onOpenNote,
    required this.onToggleOffline});

  final NotesRepository repo;
  final OfflinePdfService offlineService;
  final bool Function(PdfNote note) isUnlocked;
  final Set<String> offlineIds;
  final ValueChanged<PdfNote> onOpenNote, onToggleOffline;

  @override
  State<RecentNotesCard> createState() => _RecentNotesCardState();
}

class _RecentNotesCardState extends State<RecentNotesCard> {
  List<PdfNote> _notes = const [];
  StreamSubscription<List<PdfNote>>? _sub;

  @override
  void initState() {
    super.initState();
    _listen();
    widget.repo.catalogRevision.addListener(_listen);
  }

  /// Cached list first, then a version-checked refresh; no listener on Firestore.
  /// Runs again after a pull-to-refresh so this open card picks up new PDFs.
  void _listen() {
    _sub?.cancel();
    _sub = widget.repo.watchRecentNotes(isActive: () => mounted).listen((notes) {
      if (mounted) setState(() => _notes = notes);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    widget.repo.catalogRevision.removeListener(_listen);
    _sub?.cancel();
    super.dispose();
  }

  Widget _row(PdfNote note) {
    final unlocked = widget.isUnlocked(note);
    final saved = widget.offlineIds.contains(note.id);
    return NoteTile(
      note: note, isUnlocked: unlocked, isSavedOffline: saved,
      onTap: () => widget.onOpenNote(note),
      onSaveOffline: () => widget.onToggleOffline(note),
      onLongPress: () => showNoteOptionsSheet(
        context: context, note: note, service: widget.offlineService,
        isUnlocked: unlocked, isSavedOffline: saved,
        onOpen: () => widget.onOpenNote(note),
        onToggleOffline: () => widget.onToggleOffline(note)),
    );
  }

  @override
  Widget build(BuildContext context) => _notes.isEmpty ? const SizedBox.shrink()
    : SectionCard(icon: Icons.new_releases_outlined, title: 'Recently added notes',
        children: [SectionCardRows(children: [for (final n in _notes) _row(n)])]);
}
