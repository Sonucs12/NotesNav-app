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

/// Read-only course information. Opening and downloading remain on the list row.
Future<void> showNoteDetailsSheet({
  required BuildContext context,
  required PdfNote note,
  required bool isUnlocked,
  required List<({String label, String value})> details,
}) => showAppBottomSheet<void>(
  context: context,
  builder: (ctx) {
    final theme = Theme.of(ctx);
    final fields = [
      ...details,
      if (note.isPremium)
        (label: 'Access', value: isUnlocked ? 'Premium PDF · Unlocked' : 'Premium PDF · ₹${note.price}'),
    ];
    return SingleChildScrollView(
      primary: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 6, 28, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            SheetHeading(title: note.title, icon: Icons.description_outlined, compact: true),
            for (final field in fields)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(field.label, style: theme.textTheme.bodySmall),
                  Text(field.value, style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface)),
                ],
              ),
          ],
        ),
      ),
    );
  },
);
