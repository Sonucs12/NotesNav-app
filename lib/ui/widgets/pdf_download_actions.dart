import 'package:flutter/material.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/pdf_transfer.dart';
import 'app_bottom_sheet.dart';
import 'confirm_dialog.dart';

// Shared controls for every PDF options sheet.
class PdfDownloadActions extends StatefulWidget {
  const PdfDownloadActions({super.key, required this.noteId,
    required this.parentContext, this.service});
  final String noteId;
  final BuildContext parentContext;
  final OfflinePdfService? service;

  @override
  State<PdfDownloadActions> createState() => _PdfDownloadActionsState();
}

class _PdfDownloadActionsState extends State<PdfDownloadActions> {
  OfflinePdfService? get _owner => widget.service ?? OfflinePdfService.downloadOwner(widget.noteId);
  (bool, PdfTransferPhase?, Object?) _read() => (
    OfflinePdfService.isDownloading(widget.noteId),
    OfflinePdfService.downloadPhase(widget.noteId),
    OfflinePdfService.downloadIdentity(widget.noteId));
  late var _state = _read();
  @override
  void initState() {
    super.initState();
    OfflinePdfService.listenToDownload(widget.noteId, _changed);
  }
  @override
  void didUpdateWidget(covariant PdfDownloadActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteId != widget.noteId) {
      OfflinePdfService.stopListeningToDownload(oldWidget.noteId, _changed);
      OfflinePdfService.listenToDownload(widget.noteId, _changed);
      _state = _read();
    }
  }
  void _changed() {
    final next = _read();
    if (mounted && next != _state) setState(() => _state = next);
  }
  @override
  void dispose() {
    OfflinePdfService.stopListeningToDownload(widget.noteId, _changed);
    super.dispose();
  }
  bool _current(OfflinePdfService owner, Object handle, String id) =>
    owner.active.value && identical(OfflinePdfService.downloadOwner(id), owner) &&
    identical(OfflinePdfService.downloadIdentity(id), handle) &&
    OfflinePdfService.isDownloading(id) &&
    OfflinePdfService.downloadPhase(id) != PdfTransferPhase.finishing;

  Future<void> _cancel(OfflinePdfService owner, Object handle) async {
    final parent = widget.parentContext;
    final id = widget.noteId;
    if (!_current(owner, handle, id)) return;
    Navigator.pop(context);
    if (!parent.mounted) return;
    final yes = await showConfirmDialog(context: parent, title: 'Cancel download?',
      message: 'Remove the unfinished download?', confirmLabel: 'Cancel download', destructive: true);
    if (yes && parent.mounted && _current(owner, handle, id)) owner.cancelDownload(id);
  }

  @override
  Widget build(BuildContext context) {
    final (active, phase, handle) = _state;
    final owner = _owner;
    if (!active || owner == null || handle == null || !_current(owner, handle, widget.noteId)) {
      return const SizedBox.shrink();
    }
    final paused = phase == PdfTransferPhase.paused;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      AppSheetActionRow(icon: paused ? Icons.play_circle_outline : Icons.pause_circle_outline,
        title: paused ? 'Resume download' : 'Pause download',
        onTap: () {
          if (!_current(owner, handle, widget.noteId)) return;
          OfflinePdfService.toggleDownloadPause(widget.noteId);
          Navigator.pop(context);
        }),
      AppSheetActionRow(icon: Icons.close, title: 'Cancel download', destructive: true,
        onTap: () => _cancel(owner, handle)),
    ]);
  }
}
