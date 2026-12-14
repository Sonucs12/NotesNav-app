import 'package:flutter/material.dart';

import '../../models/note_models.dart';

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

    final IconData icon = locked
        ? Icons.lock_outline
        : isSavedOffline
            ? Icons.offline_pin_outlined
            : Icons.picture_as_pdf_outlined;

    final Color iconColor = locked
        ? colors.tertiary
        : isSavedOffline
            ? colors.primary
            : colors.onSurfaceVariant;

    final parts = <String>[
      if (note.isPremium) locked ? 'Premium ₹${note.price}' : 'Unlocked',
      if (!note.isPremium) 'Free PDF',
      if (isSavedOffline) 'Saved offline',
    ];

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: colors.onSurface.withValues(alpha: 0.08),
      visualDensity: const VisualDensity(vertical: -1),
      leading: SizedBox.square(
        dimension: 44,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: iconColor),
        ),
      ),
      title: Text(
        note.title,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600, height: 1.3,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(parts.join(' • ')),
      trailing: locked
          ? const Icon(Icons.chevron_right)
          : IconButton(
              onPressed: onSaveOffline,
              icon: Icon(
                isSavedOffline ? Icons.offline_pin_outlined : Icons.download_for_offline_outlined,
              ),
              tooltip: isSavedOffline ? 'Saved in app' : 'Save offline in app',
            ),
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
