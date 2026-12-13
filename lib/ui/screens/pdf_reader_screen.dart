import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/messages.dart';

class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.note,
    required this.offlineService,
    this.localFilePath,
    this.onOfflineChanged,
  });

  final PdfNote note;
  final OfflinePdfService offlineService;
  final String? localFilePath;
  final VoidCallback? onOfflineChanged;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  String? _localPath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _localPath = widget.localFilePath;
    if (_localPath == null) {
      widget.offlineService.getOfflineNote(widget.note.id).then((meta) {
        if (mounted && meta != null) {
          setState(() => _localPath = meta.filePath);
        }
      });
    }
  }

  Future<void> _toggleOffline() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      if (_localPath != null) {
        await widget.offlineService.removeOfflineNote(widget.note.id);
        if (mounted) {
          setState(() => _localPath = null);
          showMessage(context, 'Removed from offline storage.');
        }
      } else {
        final saved = await widget.offlineService.saveNoteOffline(widget.note);
        if (mounted) {
          setState(() => _localPath = saved.filePath);
          showMessage(context, 'Saved offline inside NotesNav.');
        }
      }
      widget.onOfflineChanged?.call();
    } catch (e) {
      if (mounted) showMessage(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.note.resolvedPdfUrl;
    final hasLocal = _localPath != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (_saving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              onPressed: _toggleOffline,
              icon: Icon(
                hasLocal ? Icons.offline_pin : Icons.download_for_offline_outlined,
              ),
              tooltip: hasLocal ? 'Remove offline copy' : 'Save offline in app',
            ),
        ],
      ),
      body: hasLocal
          ? PdfViewer.file(_localPath!)
          : url != null
              ? PdfViewer.uri(
                  Uri.parse(url),
                  params: PdfViewerParams(
                    errorBannerBuilder: (context, error, stackTrace, documentRef) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 12,
                            children: [
                              const Icon(Icons.picture_as_pdf_outlined, size: 48),
                              const Text(
                                'Could not render this PDF directly inside the viewer.',
                                textAlign: TextAlign.center,
                              ),
                              if (widget.note.driveUrl.isNotEmpty)
                                FilledButton.icon(
                                  onPressed: () => launchUrl(
                                    Uri.parse(widget.note.driveUrl),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text('Open Link'),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                )
              : const EmptyState(
                  Icons.file_present_outlined,
                  'No PDF link is attached to this note.',
                ),
    );
  }
}
