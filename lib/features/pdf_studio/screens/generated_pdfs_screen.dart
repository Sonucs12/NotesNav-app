import '../../../ui/widgets/select_circle.dart';
import '../../../ui/widgets/app_icons.dart';
import 'package:flutter/material.dart';
import '../../../ui/widgets/confirm_dialog.dart';
import '../../../models/note_models.dart';
import '../../../services/offline_pdf_service.dart';
import '../../../ui/screens/pdf_reader_screen.dart';
import '../../../ui/widgets/note_tile.dart';
import '../../../ui/widgets/note_type_icon.dart';
import '../../../ui/widgets/app_scrollbar.dart';

import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../features/library_space/add_to_space.dart';
import '../models/studio_models.dart';
import '../services/studio_storage.dart';
import '../services/studio_files.dart';

Future<void> exportStudioPdf(BuildContext context, StudioPdf pdf) async {
  try {
    final saved = await StudioFiles.exportPdf(pdf.path, pdf.fileName);
    if (saved && context.mounted) showMessage(context, 'PDF saved.');
  } catch (e) {
    if (context.mounted) showError(context, e, fallback: 'Could not export PDF.');
  }
}

Future<void> shareStudioPdf(BuildContext context, StudioPdf pdf) async {
  try {
    await StudioFiles.sharePdf(pdf.path);
  } catch (e) {
    if (context.mounted) showError(context, e, fallback: 'Could not share PDF.');
  }
}

Future<void> previewStudioPdf(BuildContext context, StudioPdf pdf, {OfflinePdfService? offlineService}) async {
  final service = offlineService ?? OfflinePdfService();
  if (!service.active.value) return;
  await showAppBottomSheet<void>(context: context, maxWidth: 960,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * .85,
      child: StudioPreviewScreen(pdf: pdf, offlineService: service),
    ));
}

Future<void> showStudioPdfInfo(BuildContext context, StudioPdf pdf) =>
    showAppBottomSheet<void>(context: context, builder: (ctx) {
      final date = DateTime.fromMillisecondsSinceEpoch(pdf.createdAt).toLocal();
      final localizations = MaterialLocalizations.of(ctx);
      final fields = <(String, String)>[
        ('File name', pdf.fileName), ('Document type', pdf.mode.label),
        ('Size', formatFileSize(pdf.size)), ('Pages', '${pdf.pages}'),
        ('Created', '${localizations.formatMediumDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}'),
      ];
      return AppSheetMenu(title: 'PDF information', icon: Icons.info_outline, children: [
        for (final field in fields) AppSheetDetailRow(label: field.$1, value: field.$2),
      ]);
    });

class StudioPreviewScreen extends StatelessWidget {
  const StudioPreviewScreen({super.key, required this.pdf, required this.offlineService});
  final StudioPdf pdf;
  final OfflinePdfService offlineService;
  @override
  Widget build(BuildContext context) => PdfReaderScreen(
    note: PdfNote(id: 'studio-${pdf.id}', title: pdf.fileName),
    offlineService: offlineService, localFilePath: pdf.path, linkedDocument: true, sheetPreview: true,
    localActions: [
      (ctx) => IconButton(tooltip: 'Download', icon: const Icon(AppIcons.download),
        onPressed: () => exportStudioPdf(ctx, pdf)),
      (ctx) => IconButton(tooltip: 'PDF information', icon: const Icon(Icons.more_vert),
        onPressed: () => showStudioPdfInfo(ctx, pdf)),
    ],
  );
}

/// Content-sized saved PDF browser hosted in the shared modal sheet.
class GeneratedPdfsScreen extends StatefulWidget {
  const GeneratedPdfsScreen({super.key, required this.storage, this.offlineService});
  final StudioStorage storage;
  final OfflinePdfService? offlineService;
  @override
  State<GeneratedPdfsScreen> createState() => _GeneratedPdfsScreenState();
}

class _GeneratedPdfsScreenState extends State<GeneratedPdfsScreen> {
  late Future<List<StudioPdf>> _files = widget.storage.list();
  final _selected = <String>{};
  bool get _selecting => _selected.isNotEmpty;
  final _scroll = ScrollController();
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }
  void _toggle(StudioPdf pdf) => setState(() { if (!_selected.add(pdf.id)) _selected.remove(pdf.id); });

  Future<void> _remove(List<StudioPdf> files) async {
    final confirmed = await showConfirmDialog(context: context,
      title: 'Delete generated PDFs?',
      message: 'Remove ${files.length} saved document(s) from this app?',
      destructive: true);
    if (confirmed != true) return;
    try {
      for (final file in files) { await widget.storage.remove(file); }
      if (mounted) setState(() { _selected.clear(); _files = widget.storage.list(); });
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not delete PDF.');
    }
  }

  Future<void> _shareSelected(List<StudioPdf> pdfs) async {
    if (pdfs.length == 1) { await shareStudioPdf(context, pdfs.single); return; }
    try { await StudioFiles.sharePdfs(pdfs.map((e) => e.path).toList()); }
    catch (e) { if (mounted) showError(context, e, fallback: 'Could not share selected PDFs.'); }
  }

  Future<void> _options(StudioPdf pdf) async {
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) => AppSheetMenu(title: pdf.fileName, icon: Icons.picture_as_pdf_outlined, children: [
        for (final (key, label, icon) in [
          ('info', 'PDF information', Icons.info_outline),
          if (widget.offlineService != null) ('space', addToSpaceLabel, addToSpaceIcon),
          ('edit', 'Insert JSON into editor', Icons.edit_outlined),
          ('download', 'Download', AppIcons.download),
          ('share', 'Share', Icons.share_outlined),
          ('delete', 'Delete', Icons.delete_outline),
        ]) AppSheetActionRow(icon: icon, title: label, destructive: key == 'delete',
          onTap: () => Navigator.pop(ctx, key)),
      ],
    ));
    if (!mounted) return;
    switch (action) {
      case 'space':
        final service = widget.offlineService;
        if (service != null) await addPdfToSpace(context, service, PdfNote(id: 'studio-' + pdf.id,
          title: pdf.fileName, subjectName: pdf.draft.form['subject']), size: pdf.size);
        break;
      case 'edit':
        final route = ModalRoute.of(context);
        try {
          final item = await widget.storage.loadForEdit(pdf);
          if (mounted && route?.isCurrent == true && widget.offlineService?.active.value != false) {
            Navigator.pop(context, item);
          }
        } catch (error) {
          if (mounted) showError(context, error, fallback: 'Could not load the saved draft.');
        }
        break;
      case 'download': await exportStudioPdf(context, pdf); break;
      case 'share': await shareStudioPdf(context, pdf); break;
      case 'delete': await _remove([pdf]); break;
      case 'info': await showStudioPdfInfo(context, pdf); break;
      default: break;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<StudioPdf>>(future: _files, builder: (context, snapshot) {
    final files = snapshot.data ?? const <StudioPdf>[];
    final selected = files.where((e) => _selected.contains(e.id)).toList();
    return PopScope<StudioPdf>(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) setState(_selected.clear);
      },
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
              child: SheetHeading(
                title: _selecting ? '${_selected.length}/${files.length}' : 'Saved PDFs',
                icon: _selecting ? null : Icons.folder_open_outlined,
                trailing: _selecting ? Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Cancel selection', icon: const Icon(Icons.close),
                    onPressed: () => setState(_selected.clear)),
                  SelectCircle(semanticLabel: 'Select all', value: _selected.length == files.length,
                    onChanged: (checked) => setState(() {
                      _selected.clear();
                      if (checked == true) _selected.addAll(files.map((e) => e.id));
                    })),
                ]) : null,
              ),
            ),
            if (snapshot.hasError)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Could not load saved PDFs.')))
            else if (!snapshot.hasData)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else if (files.isEmpty)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No generated PDFs yet.')))
            else
              Flexible(child: AppScrollbar(controller: _scroll, child: ListView.builder(
                controller: _scroll, primary: false, shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                itemCount: files.length,
                itemBuilder: (context, i) {
                  final pdf = files[i];
                  return CompactNoteRow(
                    key: ValueKey(pdf.id),
                    leading: const NoteTypeIcon.pdf(),
                    title: pdf.fileName, subtitle: '${pdf.mode.label} · ${formatFileSize(pdf.size)} · ${pdf.pages} pages',
                    trailing: _selecting
                      ? SelectCircle(value: _selected.contains(pdf.id), onChanged: (_) => _toggle(pdf))
                      : IconButton(tooltip: 'File options', icon: const Icon(Icons.more_vert), onPressed: () => _options(pdf)),
                    onTap: () { if (_selecting) { _toggle(pdf); } else { previewStudioPdf(context, pdf, offlineService: widget.offlineService); } },
                    onLongPress: () => _toggle(pdf),
                  );
                },
              ))),
            if (_selecting)
              Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _SavedAction(icon: AppIcons.download, title: 'Download', onTap: selected.length == 1 ? () => exportStudioPdf(context, selected.single) : null),
                  _SavedAction(icon: Icons.share_outlined, title: 'Share', onTap: selected.isEmpty ? null : () => _shareSelected(selected)),
                  _SavedAction(icon: Icons.delete_outline, title: 'Delete', onTap: selected.isEmpty ? null : () => _remove(selected)),
                  _SavedAction(icon: Icons.more_vert, title: 'More', onTap: selected.length == 1 ? () => _options(selected.single) : null),
                ]),
              )
            else const SizedBox(height: 8),
          ],
        ),
      ),
    );
  });
}

class _SavedAction extends StatelessWidget {
  const _SavedAction({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Expanded(child: InkWell(onTap: onTap,
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
        Icon(icon, color: onTap == null ? Theme.of(context).disabledColor : null),
        Text(title, style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: onTap == null ? Theme.of(context).disabledColor : null)),
      ]))));
}
