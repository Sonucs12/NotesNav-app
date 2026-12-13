import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/note_models.dart';
import 'messages.dart';

Future<void> showNoteOptionsSheet({
  required BuildContext context,
  required PdfNote note,
  required bool isUnlocked,
  required bool isSavedOffline,
  required VoidCallback onOpen,
  required VoidCallback onToggleOffline,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              note.title,
              style: Theme.of(ctx).textTheme.titleMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ListTile(
            leading: Icon(isUnlocked ? Icons.picture_as_pdf : Icons.lock_outline),
            title: Text(isUnlocked ? 'Open PDF' : 'Unlock Premium Note (₹${note.price})'),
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
                isSavedOffline ? 'Remove Offline Copy' : 'Save Offline in NotesNav',
              ),
              onTap: () {
                Navigator.pop(ctx);
                onToggleOffline();
              },
            ),
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: const Text('Copy Note Title'),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: note.title));
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) showMessage(context, 'Title copied.');
            },
          ),
        ],
      ),
    ),
  );
}
