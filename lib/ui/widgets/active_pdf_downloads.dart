import 'package:flutter/material.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/pdf_transfer.dart';
import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'confirm_dialog.dart';
import 'note_tile.dart';
import 'note_type_icon.dart';
import 'section_card.dart';

class ActivePdfDownloads extends StatelessWidget {
  const ActivePdfDownloads({super.key, required this.service});
  final OfflinePdfService service;
  Future<void> _options(BuildContext context, PdfNote note) async {
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      ListView(shrinkWrap: true, primary: true, padding: const EdgeInsets.fromLTRB(12,0,12,16), children: [
        SheetHeading(title: note.title, icon: Icons.picture_as_pdf_outlined, maxLines: 2),
        AppSheetActionRow(icon: Icons.pause_circle_outline,
          title: OfflinePdfService.downloadPhase(note.id) == PdfTransferPhase.paused ? 'Resume download' : 'Pause download',
          onTap: () => Navigator.pop(ctx, 'pause')),
        AppSheetActionRow(icon: Icons.close, title: 'Cancel download', destructive: true,
          onTap: () => Navigator.pop(ctx, 'cancel')),
      ]));
    if (!context.mounted || !service.active.value || !OfflinePdfService.isDownloading(note.id)) return;
    if (action == 'pause') OfflinePdfService.toggleDownloadPause(note.id);
    if (action == 'cancel') {
      final yes = await showConfirmDialog(context: context, title: 'Cancel download?',
        message: 'Remove the unfinished download?', confirmLabel: 'Cancel download', destructive: true);
      if (yes && context.mounted && service.active.value) service.cancelDownload(note.id);
    }
  }
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<PdfNote>>(
    valueListenable: service.activeDownloads, builder: (context, notes, _) {
      if (notes.isEmpty || !service.active.value) return const SizedBox.shrink();
      return SectionCard(icon: Icons.download_outlined, title: 'Currently downloading',
        trailing: Text('${notes.length}'), children: [
          SectionCardRows(children: [
            for (final note in notes) CompactNoteRow(key: ValueKey(note.id),
              leading: note.isPyq ? const NoteTypeIcon.pyq() : const NoteTypeIcon.notes(),
              title: note.title,
              subtitleWidget: PdfDownloadStatus(noteId: note.id),
              trailing: PdfDownloadIconButton(noteId: note.id, isSavedOffline: false, onPressed: null),
              onTap: () => _options(context, note), onLongPress: () => _options(context, note)),
          ]),
        ]);
    });
}
