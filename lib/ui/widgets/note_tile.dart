import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../../services/offline_pdf_service.dart';
import 'note_type_icon.dart';
import 'ui_spacing.dart';

/// Matches DeviceStream's EntryTile style: ListTile inside a Material 3 list,
/// with ripple tap and a trailing action button.
class NoteTile extends StatelessWidget {
  const NoteTile({
    super.key,
    required this.note,
    required this.isUnlocked,
    required this.isSavedOffline,
    required this.onTap,
    this.onSaveOffline,
    this.onLongPress,
  });

  final PdfNote note;
  final bool isUnlocked;
  final bool isSavedOffline;
  final VoidCallback onTap;
  final VoidCallback? onSaveOffline;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final locked = note.isPremium && !isUnlocked;

    return CompactNoteRow(
      leading: note.isPyq
          ? const NoteTypeIcon.pyq()
          : const NoteTypeIcon.notes(),
      title: note.title,
      trailing: locked
          ? Icon(Icons.lock_outline, color: colors.onSurfaceVariant,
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
class PdfDownloadIconButton extends StatelessWidget {
  const PdfDownloadIconButton({
    super.key,
    required this.noteId,
    required this.isSavedOffline,
    required this.onPressed,
    this.savedIcon = Icons.offline_pin,
    this.savedTooltip = 'Saved in app',
  });

  final String noteId;
  final bool isSavedOffline;
  final VoidCallback? onPressed;
  final IconData savedIcon;
  final String savedTooltip;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<Map<String, double?>>(
      valueListenable: OfflinePdfService.downloadProgress,
      builder: (_, progressMap, __) {
        final downloading = progressMap.containsKey(noteId);
        if (downloading) {
          final progress = progressMap[noteId];
          return IconButton(
            onPressed: null,
            iconSize: 22,
            padding: EdgeInsets.zero,
            tooltip: 'Downloading...',
            icon: SizedBox.square(
              dimension: 22,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 2,
                    backgroundColor:
                        colors.outlineVariant.withValues(alpha: 0.4),
                  ),
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: 12,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          );
        }
        return IconButton(
          onPressed: onPressed,
          iconSize: 22,
          padding: EdgeInsets.zero,
          icon: Icon(
            isSavedOffline ? savedIcon : Icons.download_for_offline_outlined,
            color: isSavedOffline ? colors.primary : null,
          ),
          tooltip: isSavedOffline ? savedTooltip : 'Save offline in app',
        );
      },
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
    this.onLongPress,
  });

  final Widget leading;
  final String title;
  final Widget trailing;
  final VoidCallback onTap;
  final String? subtitle;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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
        style: theme.textTheme.bodyLarge?.copyWith(
          fontFamily: 'sans-serif-medium',
          fontWeight: FontWeight.w400,
          height: 1.25,
          color: colors.onSurfaceVariant,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: SizedBox.square(
        dimension: UiSpacing.actionTarget,
        child: trailing,
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
