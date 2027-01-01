import 'package:flutter/material.dart';

import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../models/studio_models.dart';
import '../services/studio_share.dart';

/// Asks before a shared JSON file replaces the JSON in PDF Studio.
Future<bool?> showStudioShareSheet(BuildContext context, SharedStudioJson shared, StudioMode? mode) =>
    showAppBottomSheet<bool>(
      context: context,
      builder: (_) => _StudioShareSheet(shared: shared, mode: mode),
    );

class _StudioShareSheet extends StatelessWidget {
  const _StudioShareSheet({required this.shared, required this.mode});
  final SharedStudioJson shared;
  final StudioMode? mode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final target = mode?.label ?? 'current';
    return ListView(
      primary: true,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        const SheetHeading(title: 'Open in PDF Studio'),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          leading: Icon(Icons.data_object_rounded, color: theme.colorScheme.primary, size: 28),
          title: Text(shared.name, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('${mode?.label ?? 'JSON'} · ${formatFileSize(shared.text.length)}'),
        ),
        const SizedBox(height: 4),
        Text('This replaces the current text in the $target editor, including unsaved edits. You can review it before generating the PDF.',
          style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        Row(spacing: 12, children: [
          Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel'))),
          Expanded(child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Insert'))),
        ]),
      ],
    );
  }
}
