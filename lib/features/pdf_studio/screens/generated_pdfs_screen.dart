import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/list_row_style.dart';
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

Future<void> previewStudioPdf(BuildContext context, StudioPdf pdf) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => StudioPreviewScreen(pdf: pdf)),
);

Future<void> showStudioPdfInfo(BuildContext context, StudioPdf pdf) =>
    showAppBottomSheet<void>(context: context, builder: (ctx) {
      final theme = Theme.of(ctx);
      final date = DateTime.fromMillisecondsSinceEpoch(pdf.createdAt).toLocal();
      final localizations = MaterialLocalizations.of(ctx);
      final fields = <(String, String)>[
        ('File name', pdf.fileName), ('Document type', pdf.mode.label),
        ('Size', formatFileSize(pdf.size)), ('Pages', '${pdf.pages}'),
        ('Created', '${localizations.formatMediumDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}'),
      ];
      return SafeArea(child: SingleChildScrollView(primary: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
          const SheetHeading(title: 'PDF information', icon: Icons.info_outline),
          for (final field in fields) Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
            SizedBox(width: 100, child: Text(field.$1, style: theme.textTheme.bodySmall)),
            Expanded(child: Text(field.$2, style: materialListTitleStyle(ctx))),
          ]),
        ]),
      ));
    });

class StudioPreviewScreen extends StatelessWidget {
  const StudioPreviewScreen({super.key, required this.pdf});
  final StudioPdf pdf;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(pdf.fileName, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(tooltip: 'Download', icon: const Icon(Icons.download_outlined),
          onPressed: () => exportStudioPdf(context, pdf)),
        IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined),
          onPressed: () => shareStudioPdf(context, pdf)),
      ]),
    body: PdfViewer.file(pdf.path),
    bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12),
      child: Text('${pdf.pages} pages · ${formatFileSize(pdf.size)}', textAlign: TextAlign.center))),
  );
}

class GeneratedPdfsScreen extends StatefulWidget {
  const GeneratedPdfsScreen({super.key, required this.storage});
  final StudioStorage storage;
  @override
  State<GeneratedPdfsScreen> createState() => _GeneratedPdfsScreenState();
}

class _GeneratedPdfsScreenState extends State<GeneratedPdfsScreen> {
  late Future<List<StudioPdf>> _files = widget.storage.list();
  final _selected = <String>{};
  bool _selecting = false;

  Future<void> _remove(List<StudioPdf> files) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Delete generated PDFs?'),
      content: Text('Remove ${files.length} saved document(s) from this app?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (confirmed != true) return;
    try {
      for (final file in files) { await widget.storage.remove(file); }
      if (mounted) setState(() { _selected.clear(); _selecting = false; _files = widget.storage.list(); });
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not delete PDF.');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_selecting ? '${_selected.length} selected' : 'Saved PDFs'),
      actions: [IconButton(tooltip: _selecting ? 'Cancel selection' : 'Select files',
        icon: Icon(_selecting ? Icons.close : Icons.checklist),
        onPressed: () => setState(() { _selecting = !_selecting; _selected.clear(); }))]),
    body: FutureBuilder<List<StudioPdf>>(future: _files, builder: (context, snapshot) {
      if (snapshot.hasError) return const Center(child: Text('Could not load saved PDFs.'));
      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
      final files = snapshot.data!;
      if (files.isEmpty) return const Center(child: Text('No generated PDFs yet.'));
      return Column(children: [
        if (_selecting) Padding(padding: const EdgeInsets.all(8), child: Row(children: [
          TextButton(onPressed: () => setState(() { _selected.addAll(files.map((e) => e.id)); }),
            child: const Text('Select all')),
          const Spacer(),
          IconButton(tooltip: 'Delete selected', icon: const Icon(Icons.delete_outline),
            onPressed: _selected.isEmpty ? null : () => _remove(files.where((e) => _selected.contains(e.id)).toList())),
        ])),
        Expanded(child: ListView.separated(itemCount: files.length, separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final pdf = files[i];
            return ListTile(
              leading: _selecting ? Checkbox(value: _selected.contains(pdf.id), onChanged: (checked) {
                setState(() { if (checked == true) { _selected.add(pdf.id); } else { _selected.remove(pdf.id); } });
              }) : const Icon(Icons.picture_as_pdf_outlined),
              title: Text(pdf.fileName, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${pdf.mode.label} · ${formatFileSize(pdf.size)} · ${pdf.pages} pages'),
              onTap: _selecting ? () => setState(() { if (!_selected.add(pdf.id)) _selected.remove(pdf.id); })
                : () => previewStudioPdf(context, pdf),
              onLongPress: () => setState(() { _selecting = true; _selected.add(pdf.id); }),
              trailing: _selecting ? null : PopupMenuButton<String>(
                onSelected: (action) async {
                  if (action == 'edit') Navigator.pop(context, pdf);
                  if (action == 'download') await exportStudioPdf(context, pdf);
                  if (action == 'share') await shareStudioPdf(context, pdf);
                  if (action == 'delete') await _remove([pdf]);
                  if (action == 'info') await showStudioPdfInfo(context, pdf);
                }, itemBuilder: (_) => const [
                  PopupMenuItem(value: 'info', child: Text('PDF information')),
                  PopupMenuItem(value: 'edit', child: Text('Insert JSON into editor')),
                  PopupMenuItem(value: 'download', child: Text('Download')),
                  PopupMenuItem(value: 'share', child: Text('Share')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ]),
            );
          })),
      ]);
    }),
  );
}
