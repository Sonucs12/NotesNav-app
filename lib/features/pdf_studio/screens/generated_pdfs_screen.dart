import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/messages.dart';
import '../models/studio_models.dart';
import '../services/studio_storage.dart';

Future<void> exportStudioPdf(BuildContext context, StudioPdf pdf) async {
  try {
    final path = await FilePicker.saveFileFromStream(dialogTitle: 'Save PDF',
      fileName: pdf.fileName, mimeType: 'application/pdf',
      data: File(pdf.path).openRead().map((bytes) => Uint8List.fromList(bytes)));
    if (path != null && context.mounted) showMessage(context, 'PDF saved.');
  } catch (e) {
    if (context.mounted) showError(context, e, fallback: 'Could not export PDF.');
  }
}

Future<void> shareStudioPdf(BuildContext context, StudioPdf pdf) async {
  try {
    await Share.shareXFiles([XFile(pdf.path, mimeType: 'application/pdf')], subject: pdf.fileName);
  } catch (e) {
    if (context.mounted) showError(context, e, fallback: 'Could not share PDF.');
  }
}

Future<void> previewStudioPdf(BuildContext context, StudioPdf pdf) => Navigator.of(context).push<void>(
  MaterialPageRoute(builder: (_) => StudioPreviewScreen(pdf: pdf)),
);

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
                }, itemBuilder: (_) => const [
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
