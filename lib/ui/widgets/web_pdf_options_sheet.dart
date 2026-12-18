import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/file_size.dart';
import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/web_resource_search.dart';
import '../../services/pdf_transfer.dart';
import 'app_bottom_sheet.dart';
import 'messages.dart';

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

Widget _detail(BuildContext context, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
    Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end)),
  ]));

Future<void> showWebPdfDetails({required BuildContext context, required WebResource resource,
  required OfflinePdfService? service, required VoidCallback onOpenSource, VoidCallback? onDownload}) async {
  final note = resource.asNote();
  final size = await service?.cachedPdfSize(note) ?? 0;
  if (!context.mounted || service?.active.value == false) return;
  final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
    ListView(shrinkWrap: true, primary: true, padding: const EdgeInsets.fromLTRB(12,0,12,16), children: [
      Padding(padding: const EdgeInsets.fromLTRB(8,0,8,10),
        child: SheetHeading(title: note.title, icon: Icons.picture_as_pdf_outlined, maxLines: 2)),
      _detail(ctx, 'Source', resource.publisher),
      _detail(ctx, 'Category', resource.type == 'pyq' ? 'PYQ' : resource.type == 'book' ? 'Book'
        : resource.type == 'syllabus' ? 'Syllabus' : resource.type == 'notes' ? 'Notes' : 'Resource'),
      _detail(ctx, 'File type', 'PDF'),
      if (size > 0) _detail(ctx, 'File size', formatFileSize(size)),
      _detail(ctx, 'Source type', resource.official ? 'Official' : 'Third-party'),
      AppSheetActionRow(icon: Icons.link, title: 'Original source', onTap: () => Navigator.pop(ctx, 'source')),
      AppSheetActionRow(icon: Icons.share_outlined, title: 'Share PDF link', onTap: () => Navigator.pop(ctx, 'link')),
      if (service?.savedIds.value.contains(note.id) == true)
        AppSheetActionRow(icon: Icons.share_outlined, title: 'Share downloaded PDF', onTap: () => Navigator.pop(ctx, 'file')),
      if (OfflinePdfService.isDownloading(note.id))
        AppSheetActionRow(icon: Icons.pause_circle_outline,
          title: OfflinePdfService.downloadPhase(note.id) == PdfTransferPhase.paused ? 'Resume download' : 'Pause download',
          onTap: () => Navigator.pop(ctx, 'pause'))
      else if (onDownload != null && service?.savedIds.value.contains(note.id) != true)
        AppSheetActionRow(icon: Icons.download_outlined, title: 'Download', onTap: () => Navigator.pop(ctx, 'download'))
      else if (service?.savedIds.value.contains(note.id) == true)
        Padding(padding: const EdgeInsets.all(12), child: Text('Saved in Offline Library',
          style: Theme.of(ctx).textTheme.bodySmall)),
    ]));
  if (!context.mounted || service?.active.value == false) return;
  switch (action) {
    case 'source': onOpenSource(); break;
    case 'link': await _shareLink(context, note.title, resource.url); break;
    case 'download': onDownload?.call(); break;
    case 'pause': OfflinePdfService.toggleDownloadPause(note.id); break;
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
    ListView(shrinkWrap: true, primary: true, padding: const EdgeInsets.fromLTRB(12,0,12,16), children: [
      Padding(padding: const EdgeInsets.fromLTRB(8,0,8,10),
        child: SheetHeading(title: item.title, icon: Icons.picture_as_pdf_outlined, maxLines: 2)),
      for (final (key, title, icon) in [
        ('open','Open PDF',Icons.open_in_new), ('share','Share PDF',Icons.share_outlined),
        ('info','File information',Icons.info_outline), ('delete','Delete offline file',Icons.delete_outline),
      ]) AppSheetActionRow(icon: icon, title: title, destructive: key == 'delete',
        onTap: () => Navigator.pop(ctx, key)),
    ]));
  if (!context.mounted || !service.active.value) return;
  switch (action) {
    case 'open': onOpen(); break;
    case 'delete': onDelete(); break;
    case 'share': await _shareSaved(context, service, item); break;
    case 'info':
      await showAppBottomSheet<void>(context: context, builder: (ctx) =>
        ListView(shrinkWrap: true, primary: true, padding: const EdgeInsets.fromLTRB(12,0,12,20), children: [
          const SheetHeading(title: 'File information', icon: Icons.info_outline),
          _detail(ctx, 'Title', item.title),
          _detail(ctx, 'Size', formatFileSize(item.sizeBytes)),
          _detail(ctx, 'Type', 'PDF'),
          _detail(ctx, 'Storage', 'Offline Library · Web resources'),
          if (item.savedAtIso.isNotEmpty) _detail(ctx, 'Saved', item.savedAtIso.split('T').first),
        ]));
      break;
  }
}
