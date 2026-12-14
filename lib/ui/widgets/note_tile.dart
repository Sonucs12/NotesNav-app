import 'package:flutter/material.dart';

import '../../models/note_models.dart';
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

    return ListTile(
      contentPadding: const EdgeInsets.only(left: UiSpacing.rowInner),
      minLeadingWidth: UiSpacing.noteIconSize,
      horizontalTitleGap: 10,
      minTileHeight: 52,
      minVerticalPadding: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(UiSpacing.rowRadius)),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: colors.onSurface.withValues(alpha: 0.08),
      visualDensity: const VisualDensity(vertical: -1),
      leading: note.isPyq
          ? const NoteTypeIcon.pyq()
          : const NoteTypeIcon.notes(),
      title: Text(
        note.title,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w400, height: 1.25, color: colors.onSurfaceVariant,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: SizedBox.square(
        dimension: UiSpacing.actionTarget,
        child: locked
            ? Icon(Icons.lock_outline, color: colors.onSurfaceVariant,
                size: 22, semanticLabel: 'Locked note')
            : IconButton(
                onPressed: onSaveOffline,
                iconSize: 22,
                padding: EdgeInsets.zero,
                icon: Icon(
                  isSavedOffline ? Icons.offline_pin_outlined : Icons.download_for_offline_outlined,
                ),
                tooltip: isSavedOffline ? 'Saved in app' : 'Save offline in app',
              ),
      ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
