import 'app_icons.dart';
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
  List<({String label, String value})> details = const [],
  bool pairedActions = false,
}) {
  return showAppBottomSheet<void>(
    context: context,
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
          if (details.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 10,
              children: [
                for (final detail in details)
                  Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2,
                    children: [
                      Text(detail.label, style: Theme.of(ctx).textTheme.bodySmall),
                      Text(detail.value, style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurface)),
                    ]),
              ]),
          ),
          if (pairedActions) ...[
            if (!isUnlocked) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Premium PDF · ₹${note.price}', style: Theme.of(ctx).textTheme.bodySmall),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(spacing: 8, children: [
                Expanded(child: isUnlocked
                  ? FilledButton(onPressed: () { Navigator.pop(ctx); onOpen(); }, child: const Text('Open PDF'))
                  : const OutlinedButton(onPressed: null, child: Text('Open PDF'))),
                Expanded(child: isUnlocked
                  ? OutlinedButton(
                      onPressed: () { Navigator.pop(ctx); onToggleOffline(); },
                      child: Text(isSavedOffline ? removeLabel : 'Save offline', textAlign: TextAlign.center),
                    )
                  : FilledButton(
                      onPressed: () { Navigator.pop(ctx); onOpen(); },
                      child: const Text('Unlock PDF'),
                    )),
              ]),
            ),
          ] else ...[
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
                    : AppIcons.download,
              ),
              title: Text(
                isSavedOffline ? removeLabel : 'Save offline',
              ),
              onTap: () {
                Navigator.pop(ctx);
                onToggleOffline();
              },
            ),
          ],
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
