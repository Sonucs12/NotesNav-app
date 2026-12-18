import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/utils/file_size.dart';
import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/app_form_field.dart';
import '../../ui/widgets/list_row_style.dart';
import '../../ui/widgets/messages.dart';
import 'library_store.dart';

class SharedLibraryBatch {
  const SharedLibraryBatch({required this.id, required this.files, this.skipped = 0});
  final String id;
  final List<Map> files;
  final int skipped;
}

class LibraryShareReceiver {
  static const channel = MethodChannel('notesnav/library_share');
  static Future<SharedLibraryBatch?> take() async {
    final value = await channel.invokeMapMethod<String, dynamic>('take');
    if (value == null) return null;
    return SharedLibraryBatch(id: value['id'] as String,
      files: (value['files'] as List).cast<Map>(), skipped: (value['skipped'] as num?)?.toInt() ?? 0);
  }

  static Future<SharedLibraryBatch> prepare(String id, String scope) async {
    final value = await channel.invokeMapMethod<String, dynamic>('prepare', {'id': id, 'scope': scope});
    if (value == null) throw StateError('No PDFs received.');
    return SharedLibraryBatch(id: id, files: (value['files'] as List).cast<Map>(),
      skipped: (value['skipped'] as num?)?.toInt() ?? 0);
  }

  static Future<void> finish(String id, {required bool saved}) async {
    try { await channel.invokeMethod<void>('finish', {'id': id, 'saved': saved}); } catch (_) {}
  }
}

class LibraryShareSelection {
  const LibraryShareSelection(this.destination, this.newFolders);
  final String destination;
  final List<LibraryEntry> newFolders;
}

Future<LibraryShareSelection?> showLibraryShareSheet(BuildContext context, {
  required SharedLibraryBatch batch, required List<LibraryEntry> entries,
}) => showAppBottomSheet<LibraryShareSelection>(context: context,
  builder: (_) => LibraryShareSheet(batch: batch, entries: entries));

class LibraryShareSheet extends StatefulWidget {
  const LibraryShareSheet({super.key, required this.batch, required this.entries});
  final SharedLibraryBatch batch;
  final List<LibraryEntry> entries;
  @override
  State<LibraryShareSheet> createState() => _LibraryShareSheetState();
}

class _LibraryShareSheetState extends State<LibraryShareSheet> {
  final _newFolders = <LibraryEntry>[];
  final _name = TextEditingController();
  var _destination = '', _browsing = '', _choosing = false, _creating = false;
  List<LibraryEntry> get _folders => [...widget.entries.where((e) => e.folder), ..._newFolders];
  LibraryEntry? _folder(String id) => _folders.where((e) => e.id == id).firstOrNull;
  String _path(String id) {
    final parts = <String>[], seen = <String>{};
    while (id.isNotEmpty && seen.add(id)) {
      final folder = _folder(id);
      if (folder == null) break;
      parts.add(folder.name);
      id = folder.parent;
    }
    return ['Space', ...parts.reversed].join(' / ');
  }
  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty || name.length > 120 || name.contains('/') || name == '.' || name == '..') {
      showMessage(context, 'Enter a valid folder name.');
      return;
    }
    if ([...widget.entries, ..._newFolders].any((e) => e.parent == _browsing &&
        e.name.toLowerCase() == name.toLowerCase())) {
      showMessage(context, 'That name already exists.');
      return;
    }
    final folder = LibraryEntry(id: 'shared-folder-${DateTime.now().microsecondsSinceEpoch}',
      parent: _browsing, name: name, added: DateTime.now().millisecondsSinceEpoch);
    setState(() { _newFolders.add(folder); _browsing = folder.id; _creating = false; _name.clear(); });
    FocusManager.instance.primaryFocus?.unfocus();
  }
  void _choose() => setState(() { _browsing = _destination; _choosing = true; });
  void _confirm() {
    // Commit only folders on the selected destination's path.
    final ids = <String>{};
    var id = _destination;
    while (id.isNotEmpty && ids.add(id)) {
      id = _folder(id)?.parent ?? '';
    }
    Navigator.pop(context, LibraryShareSelection(_destination,
      _newFolders.where((e) => ids.contains(e.id)).toList()));
  }
  @override
  void dispose() { _name.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final files = widget.batch.files;
    final children = _folders.where((e) => e.parent == _browsing).toList()
      ..sort((a,b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return PopScope(
      canPop: !_choosing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _choosing) setState(() {
          if (_creating) { _creating = false; _name.clear(); }
          else if (_browsing.isNotEmpty) { _browsing = _folder(_browsing)?.parent ?? ''; }
          else { _choosing = false; }
        });
      },
      child: ListView(primary: true, shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(16,0,16,16 + MediaQuery.viewInsetsOf(context).bottom),
        children: [
          if (!_choosing) ...[
            const SheetHeading(title: 'Add to Space'),
            const SizedBox(height: 8),
            for (final file in files)
              ListTile(
                contentPadding: EdgeInsets.zero, visualDensity: VisualDensity.compact,
                leading: const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF7777), size: 28),
                title: Text(file['name'] as String, style: materialListTitleStyle(context),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text((file['size'] as num? ?? 0) > 0
                  ? formatFileSize((file['size'] as num).toInt()) : 'PDF'),
              ),
            if (widget.batch.skipped > 0)
              Text('${widget.batch.skipped} unavailable files will be skipped.',
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Text('Save to', style: theme.textTheme.labelMedium),
            const SizedBox(height: 4),
            Card(margin: EdgeInsets.zero, child: ListTile(
              leading: Icon(Icons.folder_outlined, color: theme.colorScheme.primary),
              title: Text(_folder(_destination)?.name ?? 'Space', style: materialListTitleStyle(context)),
              subtitle: Text(_destination.isEmpty ? 'Default location' : _path(_destination)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _choose,
            )),
            const SizedBox(height: 12),
            FilledButton(onPressed: _confirm,
              child: Text('Add ${files.length} ${files.length == 1 ? 'file' : 'files'}')),
          ] else ...[
            SheetHeading(title: 'Choose folder',
              trailing: IconButton(tooltip: 'New folder', icon: const Icon(Icons.create_new_folder_outlined),
                onPressed: () => setState(() => _creating = !_creating))),
            ListTile(contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.arrow_back),
              title: Text(_path(_browsing), maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => setState(() {
                if (_browsing.isNotEmpty) _browsing = _folder(_browsing)?.parent ?? '';
                else _choosing = false;
                _creating = false;
              })),
            if (_creating) ...[
              AppFormField(controller: _name, decoration: const InputDecoration(labelText: 'Folder name'),
                onFieldSubmitted: (_) => _create()),
              const SizedBox(height: 8),
              FilledButton.tonal(onPressed: _create, child: const Text('Create folder')),
            ],
            for (final folder in children)
              ListTile(contentPadding: EdgeInsets.zero, visualDensity: VisualDensity.compact,
                leading: Icon(Icons.folder_outlined, color: theme.colorScheme.primary),
                title: Text(folder.name, style: materialListTitleStyle(context)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() { _browsing = folder.id; _creating = false; })),
            if (children.isEmpty && !_creating)
              Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('No subfolders', style: theme.textTheme.bodySmall)),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => setState(() {
              _destination = _browsing; _choosing = false; _creating = false;
            }), child: const Text('Select folder')),
          ],
        ]),
    );
  }
}
