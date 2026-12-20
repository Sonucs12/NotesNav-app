import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/file_size.dart';
import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/web_resource_search.dart';
import 'pdf_download_actions.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';
import '../../features/library_space/add_to_space.dart';

const _share = MethodChannel('notesnav/studio_files');

Future<void> _shareLink(BuildContext context, String title, String url) async {
  try {
    await _share.invokeMethod<void>('sharePublicPdfLink', {'title': title, 'url': url});
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not open the share picker.', error: true);
  }
}

Future<void> _shareSaved(BuildContext context, OfflinePdfService service, OfflineNoteMeta item) async {
  try {
    final current = await service.getOfflineNote(item.id);
    if (!context.mounted || !service.active.value || current == null || current.isPremium ||
        !current.id.startsWith('web-')) return;
    await _share.invokeMethod<void>('shareOfflineWebPdf', {
      'path': current.filePath, 'scope': service.scope, 'title': current.title,
    });
  } catch (_) {
    if (context.mounted) showMessage(context, 'Could not share this PDF.', error: true);
  }
}

Future<void> showWebPdfDetails({required BuildContext context, required WebResource resource,
  required OfflinePdfService? service, required VoidCallback onOpenSource, VoidCallback? onDownload}) async {
  final note = resource.asNote();
  final size = await service?.cachedPdfSize(note) ?? 0;
  if (!context.mounted || service?.active.value == false) return;
  final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
    AppSheetMenu(title: note.title, icon: Icons.picture_as_pdf_outlined, children: [
      AppSheetDetailRow(label: 'Source', value: resource.publisher),
      AppSheetDetailRow(label: 'Category', value: resource.type == 'pyq' ? 'PYQ' : resource.type == 'book' ? 'Book'
        : resource.type == 'syllabus' ? 'Syllabus' : resource.type == 'notes' ? 'Notes' : 'Resource'),
      AppSheetDetailRow(label: 'File type', value: 'PDF'),
      if (size > 0) AppSheetDetailRow(label: 'File size', value: formatFileSize(size)),
      AppSheetDetailRow(label: 'Source type', value: resource.official ? 'Official' : 'Third-party'),
      if (service != null) AddToSpaceMenuRow(onTap: () => Navigator.pop(ctx, 'space')),
      AppSheetActionRow(icon: Icons.link, title: 'Original source', onTap: () => Navigator.pop(ctx, 'source')),
      AppSheetActionRow(icon: Icons.share_outlined, title: 'Share PDF link', onTap: () => Navigator.pop(ctx, 'link')),
      if (service?.savedIds.value.contains(note.id) == true)
        AppSheetActionRow(icon: Icons.share_outlined, title: 'Share downloaded PDF', onTap: () => Navigator.pop(ctx, 'file')),
      if (OfflinePdfService.isDownloading(note.id))
        PdfDownloadActions(noteId: note.id, parentContext: context, service: service)
      else if (onDownload != null && service?.savedIds.value.contains(note.id) != true)
        AppSheetActionRow(icon: Icons.download_outlined, title: 'Download', onTap: () => Navigator.pop(ctx, 'download'))
      else if (service?.savedIds.value.contains(note.id) == true)
        Padding(padding: const EdgeInsets.all(12), child: Text('Saved in Offline Library',
          style: Theme.of(ctx).textTheme.bodySmall)),
    ]));
  if (!context.mounted || service?.active.value == false) return;
  switch (action) {
    case 'space': if (service != null) await addPdfToSpace(context, service, note, size: size); break;
    case 'source': onOpenSource(); break;
    case 'link': await _shareLink(context, note.title, resource.url); break;
    case 'download': onDownload?.call(); break;
    case 'file':
      if (service == null) return;
      final saved = await service.getOfflineNote(note.id);
      if (context.mounted && saved != null) await _shareSaved(context, service, saved);
      break;
  }
}

Future<void> showSavedWebPdfOptions({required BuildContext context, required OfflineNoteMeta item,
  required OfflinePdfService service, required VoidCallback onOpen, required VoidCallback onDelete}) async {
  final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
    AppSheetMenu(title: item.title, icon: Icons.picture_as_pdf_outlined, children: [
      for (final (key, title, icon) in [
        ('open','Open PDF',Icons.open_in_new), ('space',addToSpaceLabel,addToSpaceIcon),
        ('share','Share PDF',Icons.share_outlined),
        ('info','File information',Icons.info_outline), ('delete','Delete offline file',Icons.delete_outline),
      ]) AppSheetActionRow(icon: icon, title: title, destructive: key == 'delete',
        onTap: () => Navigator.pop(ctx, key)),
    ]));
  if (!context.mounted || !service.active.value) return;
  switch (action) {
    case 'open': onOpen(); break;
    case 'space': await addPdfToSpace(context, service, PdfNote(id: item.id, title: item.title,
      subjectId: item.subjectId, subjectName: item.subjectName, isPyq: item.isPyq ?? false), size: item.sizeBytes); break;
    case 'delete': onDelete(); break;
    case 'share': await _shareSaved(context, service, item); break;
    case 'info':
      await showAppBottomSheet<void>(context: context, builder: (ctx) =>
        AppSheetMenu(title: 'File information', icon: Icons.info_outline, children: [
          AppSheetDetailRow(label: 'Title', value: item.title),
          AppSheetDetailRow(label: 'Size', value: formatFileSize(item.sizeBytes)),
          AppSheetDetailRow(label: 'Type', value: 'PDF'),
          AppSheetDetailRow(label: 'Storage', value: 'Offline Library · Web resources'),
          if (item.savedAtIso.isNotEmpty) AppSheetDetailRow(label: 'Saved', value: item.savedAtIso.split('T').first),
        ]));
      break;
  }
}
