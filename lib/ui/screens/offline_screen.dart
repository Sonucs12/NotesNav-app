import 'package:flutter/material.dart';

import '../../models/note_models.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_body.dart';
import '../widgets/note_tile.dart';
import '../widgets/ui_spacing.dart';
import '../widgets/section_card.dart';

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class OfflineScreen extends StatelessWidget {
  const OfflineScreen({
    super.key,
    required this.items,
    required this.onOpenOffline,
    required this.onRemoveOffline,
  });

  final List<OfflineNoteMeta> items;
  final void Function(OfflineNoteMeta item) onOpenOffline;
  final void Function(OfflineNoteMeta item) onRemoveOffline;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return PageBody(
      title: 'Offline Library',
      subtitle: 'Notes saved inside NotesNav private storage for offline reading.',
      children: [
        SectionCard(
          icon: Icons.offline_pin_outlined,
          title: 'Saved in App (${items.length})',
          children: [
            if (items.isEmpty)
              const EmptyState(
                Icons.download_for_offline_outlined,
                'No offline notes yet. Tap the save icon on any unlocked note to read it without internet.',
              )
            else
              SectionCardRows(
                children: items
                    .map(
                      (item) => CompactNoteRow(
                        leading: SizedBox.square(
                          dimension: UiSpacing.noteIconSize,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(UiSpacing.rowRadius),
                            ),
                            child: Icon(Icons.offline_pin, color: colors.primary),
                          ),
                        ),
                        title: item.title,
                        subtitle: '${item.isPremium ? "Premium" : "Free"} • ${_formatBytes(item.sizeBytes)}',
                        trailing: IconButton(
                          onPressed: () => onRemoveOffline(item),
                          icon: const Icon(Icons.delete_outline),
                          iconSize: 22,
                          padding: EdgeInsets.zero,
                          tooltip: 'Remove offline copy',
                        ),
                        onTap: () => onOpenOffline(item),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ],
    );
  }
}
