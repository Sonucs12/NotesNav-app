import 'package:flutter/material.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/pdf_transfer.dart';
import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'confirm_dialog.dart';
import 'note_tile.dart';
import 'note_type_icon.dart';
import 'ui_spacing.dart';

class ActivePdfDownloadRow extends StatelessWidget {
  const ActivePdfDownloadRow({super.key, required this.service, required this.note});
  final OfflinePdfService service;
  final PdfNote note;
  Future<void> _options(BuildContext context) async {
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      ListView(shrinkWrap: true, primary: true, padding: UiSpacing.sheetActions, children: [
        Padding(padding: UiSpacing.sheetActionHeading,
          child: SheetHeading(title: note.title, icon: Icons.picture_as_pdf_outlined, maxLines: 2)),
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
  Widget build(BuildContext context) => CompactNoteRow(
    leading: note.isPyq ? const NoteTypeIcon.pyq() : const NoteTypeIcon.notes(),
    title: note.title,
    trailing: PdfDownloadIconButton(noteId: note.id, isSavedOffline: false,
      hideWhenIdle: true, onPressed: null),
    onTap: () => _options(context), onLongPress: () => _options(context),
  );
}
