import 'package:flutter/material.dart';
import '../../core/platform/platform_capabilities.dart';
import '../../services/offline_pdf_service.dart';
import '../../core/utils/file_size.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_form_field.dart';
import '../../ui/widgets/app_select.dart';
import '../../ui/widgets/confirm_dialog.dart';
import '../../ui/widgets/messages.dart';
import '../../ui/widgets/youtube_lecture_action.dart';
import '../pdf_studio/services/studio_files.dart';
import 'add_to_space.dart';
import 'library_store.dart';

/// Opens the same Space file menu on any route; no Library screen is required.
Future<void> showSpaceFileOptions({
  required BuildContext context,
  required OfflinePdfService service,
  required LibraryEntry entry,
  required bool Function() isActive,
  required Future<void> Function(LibraryEntry) onOpen,
  required Future<void> Function() onChanged,
  bool recent = false,
}) async {
  bool active() => context.mounted && service.active.value && isActive();
  if (entry.folder || !active()) return;
  final store = LibraryStore(service.userId);
  try {
    final initial = await store.load();
    if (!active()) return;
    final file = initial.where((e) => e.id == entry.id && !e.folder).firstOrNull;
    if (file == null) {
      showMessage(context, 'This file is no longer in your library.');
      await onChanged();
      return;
    }
    final action = await showAppBottomSheet<String>(context: context, builder: (ctx) =>
      AppSheetMenu(title: file.name, icon: Icons.picture_as_pdf_outlined, children: [
        for (final (key, label, icon) in [
          ('open', 'Open PDF', Icons.open_in_new),
          ('space', addToSpaceLabel, addToSpaceIcon),
          if (file.isPdfReference && canShowYoutubeLectures(file.recentNote!))
            ('youtube', youtubeLectureLabel, youtubeLectureIcon),
          ('rename', 'Rename', Icons.edit_outlined),
          ('move', 'Move to folder', Icons.drive_file_move_outline),
          if (recent) ('recentPin', file.recentPinnedAt > 0 ? 'Unpin' : 'Pin', Icons.push_pin_outlined),
          if (!file.isPdfReference && PlatformCapabilities.current.deviceFiles) ...[
            ('share', 'Share PDF', Icons.share_outlined),
            ('locate', 'Locate file', Icons.link),
          ],
          ('info', 'File information', Icons.info_outline),
          ('remove', 'Remove from Library', Icons.delete_outline),
        ]) AppSheetActionRow(icon: icon, title: label, destructive: key == 'remove',
          leadingWidget: key == 'youtube' ? const YoutubeLogo() : null,
          onTap: () => Navigator.pop(ctx, key)),
      ]));
    if (!active() || action == null) return;

    // Re-read only local metadata before mutations; another route may have
    // renamed/moved the file while the sheet was visible.
    Future<void> update(List<LibraryEntry> Function(List<LibraryEntry>, LibraryEntry) change) async {
      final latest = await store.load();
      if (!active()) return;
      final current = latest.where((e) => e.id == file.id && !e.folder).firstOrNull;
      if (current == null) {
        showMessage(context, 'This file is no longer in your library.');
        await onChanged();
        return;
      }
      final next = change(latest, current);
      if (identical(next, latest) || !active()) return;
      await store.save(next, previous: latest);
      if (active()) await onChanged();
    }
    switch (action) {
      case 'open': await onOpen(file); break;
      case 'space':
        await addLibraryEntryToSpace(context, service, file);
        if (active()) await onChanged();
        break;
      case 'youtube':
        final note = file.recentNote!;
        await openYoutubeLectures(context, title: file.name, subject: note.subjectName, isPyq: note.isPyq);
        break;
      case 'rename':
        final name = await showSpaceNameSheet(context, 'Rename', file.name);
        if (name == null || !active()) return;
        await update((rows, current) {
          if (name == current.name) return rows;
          if (rows.any((e) => e.id != current.id && e.parent == current.parent &&
              e.name.toLowerCase() == name.toLowerCase())) {
            showMessage(context, 'That name already exists.');
            return rows;
          }
          return [for (final e in rows) e.id == current.id ? e.copy(name: name) : e];
        });
        break;
      case 'move':
        final dest = await showAppSelectSheet<String>(context: context, title: 'Move to folder',
          selected: null, options: [
            const SelectOption(value: '', label: 'Library Space'),
            for (final f in initial.where((e) => e.folder))
              SelectOption(value: f.id, label: spaceFolderPath(initial, f.id)),
          ]);
        if (dest == null || !active()) return;
        await update((rows, current) {
          if (current.parent == dest) return rows;
          if (dest.isNotEmpty && !rows.any((e) => e.id == dest && e.folder)) {
            showMessage(context, 'Folder no longer exists.');
            return rows;
          }
          if (rows.any((e) => e.id != current.id && e.parent == dest && e.uri == current.uri)) {
            return rows.where((e) => e.id != current.id).toList();
          }
          return [for (final e in rows) e.id == current.id ? e.copy(parent: dest) : e];
        });
        break;
      case 'recentPin':
        await update((rows, current) => [for (final e in rows) e.id == current.id
          ? e.copy(recentPinnedAt: current.recentPinnedAt > 0 ? 0 : DateTime.now().microsecondsSinceEpoch)
          : e]);
        break;
      case 'locate':
        final rows = await StudioFiles.channel.invokeListMethod<dynamic>('linkPdfs', {'multiple': false});
        if (!active() || rows == null || rows.isEmpty) return;
        final row = rows.first as Map;
        await update((entries, current) => [for (final e in entries) e.id == current.id
          ? e.copy(uri: row['uri'] as String, size: (row['size'] as num?)?.toInt() ?? 0) : e]);
        break;
      case 'share':
        await StudioFiles.channel.invokeMethod<void>('shareLinkedPdf', {'uri': file.uri});
        break;
      case 'info':
        await showAppBottomSheet<void>(context: context, builder: (ctx) =>
          AppSheetMenu(title: 'File information', icon: Icons.info_outline, children: [
            AppSheetDetailRow(label: 'Title', value: file.name),
            AppSheetDetailRow(label: 'Size', value: file.size > 0 ? formatFileSize(file.size) : 'Unavailable'),
            AppSheetDetailRow(label: 'Folder', value: spaceFolderPath(initial, file.parent)),
            AppSheetDetailRow(label: 'Storage', value: file.isPdfReference
              ? 'NotesNav PDF reference. No duplicate file is stored.'
              : 'Linked device PDF. No permanent copy is stored by NotesNav.'),
          ]));
        break;
      case 'remove':
        final yes = await showConfirmDialog(context: context, title: 'Remove from Library?',
          message: 'Original device PDFs remain unchanged. Imported local copies are deleted when their last Space reference is removed.',
          confirmLabel: 'Remove', destructive: true);
        if (yes && active()) await update((rows, current) => rows.where((e) => e.id != current.id).toList());
        break;
    }
  } catch (error) {
    if (active()) showError(context, error, fallback: 'Could not complete the library action.');
  }
}

String spaceFolderPath(List<LibraryEntry> entries, String id) {
  final byId = {for (final e in entries) e.id: e};
  final names = <String>[], seen = <String>{};
  while (id.isNotEmpty && seen.add(id)) {
    final e = byId[id];
    if (e == null) break;
    names.add(e.name);
    id = e.parent;
  }
  return names.isEmpty ? 'Library Space' : names.reversed.join(' / ');
}

Future<String?> showSpaceNameSheet(BuildContext context, String title, String initial) {
  var value = initial;
  return showAppBottomSheet<String>(context: context, builder: (ctx) => Padding(
    padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
    child: SingleChildScrollView(primary: true, child: Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
        SheetHeading(title: title, icon: Icons.edit_outlined),
        AppFormField(initialValue: initial, decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (v) => value = v, onFieldSubmitted: (_) {
            if (value.trim().isNotEmpty) Navigator.pop(ctx, value.trim());
          }),
        FilledButton(onPressed: () {
          if (value.trim().isEmpty) { showMessage(ctx, 'Enter a name.'); return; }
          Navigator.pop(ctx, value.trim());
        }, child: const Text('Save')),
      ]))));
}
