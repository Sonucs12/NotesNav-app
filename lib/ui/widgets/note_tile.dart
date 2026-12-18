import 'app_icons.dart';
import 'package:flutter/material.dart';
import 'app_progress.dart';
import '../../core/utils/file_size.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import '../../services/pdf_transfer.dart';
import 'note_type_icon.dart';
import 'ui_spacing.dart';
import 'list_row_style.dart';

/// Matches DeviceStream's EntryTile style: ListTile inside a Material 3 list, with ripple tap and a trailing action button.
class NoteTile extends StatelessWidget {
  const NoteTile({
    super.key,
    required this.note,
    required this.isUnlocked,
    required this.isSavedOffline,
    required this.onTap,
    this.onSaveOffline,
    this.onLongPress,
    this.subtitle,
    this.subtitleWidget,
  });

  final PdfNote note;
  final bool isUnlocked;
  final bool isSavedOffline;
  final VoidCallback onTap;
  final VoidCallback? onSaveOffline;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final Widget? subtitleWidget;

  @override
  Widget build(BuildContext context) {
    final locked = note.isPremium && !isUnlocked;

    return CompactNoteRow(
      leading: note.isPyq
          ? const NoteTypeIcon.pyq()
          : const NoteTypeIcon.notes(),
      title: note.title,
      subtitle: subtitle,
      subtitleWidget: subtitleWidget,
      trailing: locked
          ? Icon(Icons.lock_outline, color: Colors.amber.shade700,
              size: 22, semanticLabel: 'Locked note')
          : PdfDownloadIconButton(
              noteId: note.id,
              isSavedOffline: isSavedOffline,
              onPressed: onSaveOffline,
            ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// Shared download / offline-saved icon button with an in-place circular
/// progress ring while downloading (keeps the exact 22x22 icon footprint).
class PdfDownloadIconButton extends StatefulWidget {
  const PdfDownloadIconButton({
    super.key,
    required this.noteId,
    required this.isSavedOffline,
    required this.onPressed,
    this.savedIcon = Icons.offline_pin,
    this.savedTooltip = 'Saved in app',
    this.hideWhenIdle = false,
  });

  final String noteId;
  final bool isSavedOffline;
  final VoidCallback? onPressed;
  final IconData savedIcon;
  final String savedTooltip;
  final bool hideWhenIdle;

  @override
  State<PdfDownloadIconButton> createState() => _PdfDownloadIconButtonState();
}

class _PdfDownloadIconButtonState extends State<PdfDownloadIconButton> {
  (bool, double?, PdfTransferPhase?) _snapshot() {
    final map = OfflinePdfService.downloadProgress.value;
    return (map.containsKey(widget.noteId), map[widget.noteId],
      OfflinePdfService.downloadPhase(widget.noteId));
  }
  late (bool, double?, PdfTransferPhase?) _status;

  @override
  void initState() {
    super.initState();
    _status = _snapshot();
    OfflinePdfService.downloadProgress.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant PdfDownloadIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteId != widget.noteId) _status = _snapshot();
  }

  void _changed() {
    final next = _snapshot();
    if (next != _status && mounted) setState(() => _status = next);
  }

  @override
  void dispose() {
    OfflinePdfService.downloadProgress.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (downloading, progress, phase) = _status;
        if (downloading) {
          final paused = phase == PdfTransferPhase.paused;
          final waiting = phase == PdfTransferPhase.waiting;
          final retrying = phase == PdfTransferPhase.retrying;
          final finishing = phase == null || phase == PdfTransferPhase.finishing;
          return IconButton(
            onPressed: finishing ? null : () => OfflinePdfService.toggleDownloadPause(widget.noteId),
            iconSize: 22,
            padding: EdgeInsets.zero,
            tooltip: finishing ? 'Saving PDF…' : paused ? 'Resume download'
                : waiting ? 'Waiting for internet · pause download'
                : 'Pause download',
            icon: SizedBox.square(
              dimension: 22,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AppCircularProgress(
                    value: progress ?? (paused || waiting || retrying ? 0 : null),
                    strokeWidth: 2,
                    backgroundColor:
                        colors.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Icon(
                    finishing ? Icons.check_rounded : paused ? Icons.play_arrow_rounded
                        : waiting ? Icons.wifi_off_rounded
                        : Icons.pause_rounded,
                    size: 12,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          );
        }
        if (widget.hideWhenIdle && !widget.isSavedOffline) return const SizedBox.shrink();
        return IconButton(
          onPressed: widget.onPressed,
          iconSize: 22,
          padding: EdgeInsets.zero,
          icon: Icon(
            widget.isSavedOffline ? widget.savedIcon : AppIcons.progressDownload,
            color: widget.isSavedOffline ? colors.primary : null,
          ),
          tooltip: widget.isSavedOffline ? widget.savedTooltip : 'Save offline in app',
        );
  }
}

/// Shared compact row for online notes and the offline library.
class CompactNoteRow extends StatelessWidget {
  const CompactNoteRow({
    super.key,
    required this.leading,
    required this.title,
    required this.trailing,
    required this.onTap,
    this.subtitle,
    this.subtitleWidget,
    this.onLongPress,
  });

  final Widget leading;
  final String title;
  final Widget trailing;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? subtitleWidget;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: UiSpacing.rowInner),
      minLeadingWidth: UiSpacing.noteIconSize,
      horizontalTitleGap: 10,
      minTileHeight: 52,
      // Match the inner horizontal inset inside the rounded hover area.
      minVerticalPadding: UiSpacing.rowInner,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(UiSpacing.rowRadius)),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: colors.onSurface.withValues(alpha: 0.08),
      visualDensity: const VisualDensity(vertical: -1),
      leading: leading,
      title: Text(
        title,
        style: materialListTitleStyle(context),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitleWidget ?? (subtitle == null ? null : Text(subtitle!)),
      trailing: SizedBox.square(
        dimension: UiSpacing.actionTarget,
        child: trailing,
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

class PdfDownloadStatus extends StatefulWidget {
  const PdfDownloadStatus({super.key, required this.noteId});
  final String noteId;
  @override
  State<PdfDownloadStatus> createState() => _PdfDownloadStatusState();
}

class _PdfDownloadStatusState extends State<PdfDownloadStatus> {
  ({bool active, double? progress, int received, int? total, PdfTransferPhase? phase}) _read() {
    final bytes = OfflinePdfService.downloadBytes(widget.noteId);
    return (active: OfflinePdfService.isDownloading(widget.noteId),
      progress: OfflinePdfService.downloadProgress.value[widget.noteId],
      received: bytes.received, total: bytes.total,
      phase: OfflinePdfService.downloadPhase(widget.noteId));
  }
  late var _status = _read();
  @override
  void initState() {
    super.initState();
    OfflinePdfService.downloadProgress.addListener(_changed);
  }
  void _changed() {
    final next = _read();
    if (mounted && next != _status) setState(() => _status = next);
  }
  @override
  void didUpdateWidget(covariant PdfDownloadStatus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.noteId != widget.noteId) _status = _read();
  }
  @override
  void dispose() {
    OfflinePdfService.downloadProgress.removeListener(_changed);
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    final state = _status;
    if (!state.active) return const SizedBox.shrink();
    final label = switch (state.phase) {
      PdfTransferPhase.paused => 'Paused',
      PdfTransferPhase.waiting => 'Waiting for internet',
      PdfTransferPhase.retrying => 'Retrying',
      PdfTransferPhase.finishing => 'Saving PDF',
      _ => 'Downloading',
    };
    final total = state.total;
    final bytes = state.received > 0 || (total != null && total > 0)
      ? '${formatFileSize(state.received)}${total == null ? "" : " / ${formatFileSize(total)}"}'
      : '';
    final percent = state.progress == null ? '' : '${(state.progress! * 100).round()}%';
    return Padding(padding: const EdgeInsets.only(top: 5), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
        AppLinearProgress(value: state.progress ??
          (state.phase == PdfTransferPhase.paused || state.phase == PdfTransferPhase.waiting ? 0.0 : null)),
        Row(children: [
          Expanded(child: Text(bytes.isEmpty ? label : '$label · $bytes',
            style: Theme.of(context).textTheme.labelSmall)),
          if (percent.isNotEmpty) Text(percent, style: Theme.of(context).textTheme.labelSmall),
        ]),
      ]));
  }
}
