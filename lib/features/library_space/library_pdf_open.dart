import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../ui/screens/pdf_reader_screen.dart';
import '../../ui/widgets/confirm_dialog.dart';
import '../../ui/widgets/messages.dart';
import '../pdf_studio/services/studio_files.dart';
import 'library_store.dart';

/// Shared linked-file viewer flow for Dashboard and Library Space.
/// Keep the native preview alive until the viewer's reverse transition ends.
Future<void> openLibraryPdf({
  required BuildContext context,
  required OfflinePdfService service,
  required LibraryEntry entry,
  required bool Function() isActive,
  required Future<void> Function(int openedAt) onOpened,
  required Future<void> Function() onLocate,
}) async {
  bool active() => context.mounted && service.active.value && isActive();
  if (entry.folder || !active()) return;
  if (!PlatformCapabilities.current.deviceFiles) {
    showMessage(context, PlatformCapabilities.filesUnavailable);
    return;
  }
  String? path;
  try {
    path = await StudioFiles.channel.invokeMethod<String>('openLinkedPdf', {'uri': entry.uri});
    if (!active()) return;
    if (path == null) throw StateError('File unavailable');
    if (!active()) return;
    final route = MaterialPageRoute<void>(builder: (_) => PdfReaderScreen(
      note: PdfNote(id: 'library-${entry.id}', title: entry.name),
      offlineService: service, localFilePath: path, linkedDocument: true,
      onOpened: () async { if (active()) { try { await onOpened(DateTime.now().millisecondsSinceEpoch); } catch (_) {} } },
    ));
    await Navigator.of(context).push(route);
    await route.completed;
  } catch (_) {
    if (!active()) return;
    final locate = await showConfirmDialog(context: context,
      title: 'PDF unavailable',
      message: 'The file may have moved, been removed, or lost access. Locate the original PDF again.',
      confirmLabel: 'Locate file');
    if (locate == true && active()) await onLocate();
  } finally {
    if (path != null) {
      try { await StudioFiles.channel.invokeMethod<void>('releaseLinkedPdf', {'path': path}); } catch (_) {}
    }
  }
}
