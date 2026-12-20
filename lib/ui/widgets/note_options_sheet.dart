import 'app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';
import 'youtube_lecture_action.dart';
import 'pdf_download_actions.dart';
import '../../services/offline_pdf_service.dart';

Future<void> showNoteOptionsSheet({
  required BuildContext context,
  required PdfNote note,
  required bool isUnlocked,
  required bool isSavedOffline,
  required VoidCallback onOpen,
  required VoidCallback onToggleOffline,
  String removeLabel = 'Remove offline copy',
}) async {
  final action = await showAppBottomSheet<String>(
    context: context,
    builder: (ctx) => AppSheetMenu(title: note.title,
      icon: Icons.picture_as_pdf_outlined, children: [
        AppSheetActionRow(icon: isUnlocked ? Icons.picture_as_pdf_outlined : Icons.lock_outline,
          iconColor: isUnlocked ? null : Colors.amber.shade700,
          title: isUnlocked ? 'Open PDF' : 'Unlock note (₹${note.price})',
          onTap: () { Navigator.pop(ctx); onOpen(); }),
        YoutubeLectureMenuRow(onTap: () => Navigator.pop(ctx, 'youtube')),
        if (isUnlocked && OfflinePdfService.isDownloading(note.id))
          PdfDownloadActions(noteId: note.id, parentContext: context)
        else if (isUnlocked)
          AppSheetActionRow(icon: isSavedOffline ? Icons.delete_outline : AppIcons.download,
            title: isSavedOffline ? removeLabel : 'Save offline',
            destructive: isSavedOffline,
            onTap: () { Navigator.pop(ctx); onToggleOffline(); }),
        AppSheetActionRow(icon: Icons.copy_outlined, title: 'Copy title',
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: note.title));
            if (ctx.mounted) Navigator.pop(ctx);
            if (context.mounted) showMessage(context, 'Title copied.');
          }),
      ],
    ),
  );
  if (action == 'youtube' && context.mounted) {
    await openYoutubeLectures(context, title: note.title, subject: note.subjectName, isPyq: note.isPyq);
  }
}

/// Read-only course information. Opening and downloading remain on the list row.
Future<void> showNoteDetailsSheet({
  required BuildContext context,
  required PdfNote note,
  required bool isUnlocked,
  required List<({String label, String value})> details,
}) => showAppBottomSheet<void>(
  context: context,
  builder: (ctx) {
    final fields = [
      ...details,
      if (note.isPremium)
        (label: 'Access', value: isUnlocked ? 'Premium PDF · Unlocked' : 'Premium PDF · ₹${note.price}'),
    ];
    return AppSheetMenu(title: note.title, icon: Icons.picture_as_pdf_outlined,
      children: [
        for (final field in fields)
          AppSheetDetailRow(label: field.label, value: field.value),
        if (isUnlocked && OfflinePdfService.isDownloading(note.id))
          PdfDownloadActions(noteId: note.id, parentContext: context),
      ]);

  },
);
