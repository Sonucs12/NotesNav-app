import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/note_models.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';

Future<void> showNoteOptionsSheet({
  required BuildContext context,
  required PdfNote note,
  required bool isUnlocked,
  required bool isSavedOffline,
  required VoidCallback onOpen,
  required VoidCallback onToggleOffline,
  String removeLabel = 'Remove offline copy',
}) {
  return showAppBottomSheet<void>(
    context: context,
    initialHeight: 320,
    builder: (ctx) => SingleChildScrollView(
        primary: true,
      child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SheetHeading(
              title: note.title,
              icon: Icons.description_outlined,
              compact: true,
              maxLines: 2,
            ),
          ),
          ListTile(
            leading: Icon(isUnlocked ? Icons.picture_as_pdf_outlined : Icons.lock_outline,
                color: isUnlocked ? null : Colors.amber.shade700),
            title: Text(isUnlocked ? 'Open PDF' : 'Unlock note (₹${note.price})'),
            onTap: () {
              Navigator.pop(ctx);
              onOpen();
            },
          ),
          if (isUnlocked)
            ListTile(
              leading: Icon(
                isSavedOffline
                    ? Icons.delete_outline
                    : Icons.download_for_offline_outlined,
              ),
              title: Text(
                isSavedOffline ? removeLabel : 'Save offline',
              ),
              onTap: () {
                Navigator.pop(ctx);
                onToggleOffline();
              },
            ),
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: const Text('Copy title'),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: note.title));
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) showMessage(context, 'Title copied.');
            },
          ),
        ],
      ),
      ),
    ),
  );
}
