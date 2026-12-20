import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/messages.dart';
import 'library_share_sheet.dart';
import 'library_store.dart';

const addToSpaceLabel = 'Add to Space';
const addToSpaceIcon = Icons.create_new_folder_outlined;

class AddToSpaceMenuRow extends StatelessWidget {
  const AddToSpaceMenuRow({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AppSheetActionRow(
    icon: addToSpaceIcon, title: addToSpaceLabel, onTap: onTap);
}

/// Keep a reference to an app PDF, never a second or decrypted copy.
Future<void> addPdfToSpace(BuildContext context, OfflinePdfService service, PdfNote note,
    {int size = 0}) => _chooseSpace(context, service, {
  'uri': 'notesnav:space/' + Uri.encodeComponent(note.id),
  'name': note.title, 'size': size, 'note': note.withoutPremiumDelivery(),
});

Future<void> addLibraryEntryToSpace(BuildContext context, OfflinePdfService service, LibraryEntry entry) async {
  if (entry.folder) return;
  await _chooseSpace(context, service, {'uri': entry.uri!, 'name': entry.name,
    'size': entry.size, if (entry.isPdfReference) 'note': entry.recentNote});
}

Future<void> _chooseSpace(BuildContext context, OfflinePdfService service, Map file) async {
  bool active() => context.mounted && service.active.value;
  if (!active()) return;
  final store = LibraryStore(service.userId);
  try {
    final entries = await store.load();
    if (!active()) return;
    final batch = SharedLibraryBatch(id: 'existing-pdf', files: [file]);
    final selection = await showLibraryShareSheet(context, batch: batch, entries: entries);
    if (selection == null || !active()) return;
    final result = await store.importShared(destination: selection.destination,
      newFolders: selection.newFolders, files: batch.files, active: active);
    if (active()) showMessage(context, result.added == 0
      ? 'This PDF is already in this folder.' : 'Added PDF to Space.');
  } catch (error) {
    if (active()) showError(context, error, fallback: 'Could not add PDF to Space. Try again.');
  }
}
