import 'package:flutter/material.dart';
import '../../services/offline_pdf_service.dart';
import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'pdf_download_actions.dart';
import 'section_card.dart';
import 'note_tile.dart';
import 'note_type_icon.dart';
import 'ui_spacing.dart';

class ActivePdfDownloadRow extends StatelessWidget {
  const ActivePdfDownloadRow({super.key, required this.service, required this.note});
  final OfflinePdfService service;
  final PdfNote note;
  Future<void> _options(BuildContext context) async {
    await showAppBottomSheet<void>(context: context, builder: (ctx) =>
      ListView(shrinkWrap: true, primary: true, padding: UiSpacing.sheetActions, children: [
        Padding(padding: UiSpacing.sheetActionHeading,
          child: SheetHeading(title: note.title, icon: Icons.picture_as_pdf_outlined, maxLines: 2)),
        PdfDownloadActions(noteId: note.id, parentContext: context, service: service),
      ]));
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

class ActivePdfDownloads extends StatelessWidget {
  const ActivePdfDownloads({super.key, required this.service, required this.notes});
  final OfflinePdfService service;
  final List<PdfNote> notes;
  @override
  Widget build(BuildContext context) => SectionCard(
    icon: Icons.download_outlined, title: 'Currently downloading',
    trailing: Text('${notes.length}'), children: [
      SectionCardRows(children: [
        for (final note in notes)
          ActivePdfDownloadRow(key: ValueKey(note.id), service: service, note: note),
      ]),
    ]);
}
