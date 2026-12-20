import 'dart:async';
import 'package:flutter/foundation.dart' show compute;
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../../ui/widgets/app_scrollbar.dart';
import 'package:flutter/services.dart';
import 'dart:io';

import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/app_bottom_sheet.dart';
import '../../../ui/widgets/app_search_field.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../services/studio_files.dart';
import '../widgets/studio_code_field.dart';

Future<String?> importStudioJson() async {
  final picked = await StudioFiles.pick(images: false);
  if (picked.isEmpty) return null;
  final item = picked.single;
  try {
    final file = File(item.path);
    if (await file.length() > 6 * 1024 * 1024) throw const FormatException('JSON file is too large.');
    return await file.readAsString();
  } finally {
    await StudioFiles.release(item);
  }
}

String _encodeBlocks(Object? root) => const JsonEncoder.withIndent('  ').convert(root);
Object? _decodeBlocks(String raw) => jsonDecode(raw);
String prettyJson(String raw) => _encodeBlocks(jsonDecode(raw));

class JsonEditorScreen extends StatefulWidget {
  const JsonEditorScreen({super.key, required this.initial});
  final String initial;
  @override
  State<JsonEditorScreen> createState() => _JsonEditorScreenState();
}

class _JsonEditorScreenState extends State<JsonEditorScreen> {
  late final TextEditingController _text = TextEditingController(text: widget.initial);
  String? _undo;
  @override
  void dispose() { _text.dispose(); super.dispose(); }

  void _replace(String value) {
    _undo = _text.text;
    _text.text = value;
  }

  Future<void> _action(String action) async {
    try {
      switch (action) {
        case 'paste':
          final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
          if (text != null && mounted) _replace(text);
          break;
        case 'copy': await Clipboard.setData(ClipboardData(text: _text.text)); break;
        case 'import':
          final text = await importStudioJson();
          if (text != null && mounted) _replace(text);
          break;
        case 'format':
          final current = _text.text;
          final formatted = current.length > 24000 ? await compute(prettyJson, current) : prettyJson(current);
          if (mounted && current == _text.text) _replace(formatted);
          break;
        case 'clear': _replace(''); break;
        case 'undo':
          final previous = _undo;
          if (previous != null) { _text.text = previous; _undo = null; }
          break;
        case 'blocks':
          final value = await showJsonBlocksSheet(context, _text.text);
          if (value != null && mounted) _replace(value);
          break;
      }
    } catch (e) {
      if (mounted) showMessage(context, e is FormatException ? e.message : 'Could not edit JSON.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('JSON Editor'), actions: [
      IconButton(tooltip: 'Save changes', icon: const Icon(Icons.check), onPressed: () => Navigator.pop(context, _text.text)),
    ]),
    body: Column(children: [
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final item in const [
          ('paste', Icons.content_paste, 'Paste'), ('import', Icons.file_open_outlined, 'Import'),
          ('format', Icons.format_align_left, 'Format'), ('blocks', Icons.account_tree_outlined, 'Blocks'),
          ('copy', Icons.copy, 'Copy'), ('undo', Icons.undo, 'Undo'), ('clear', Icons.delete_outline, 'Clear'),
        ]) TextButton.icon(onPressed: () => _action(item.$1), icon: Icon(item.$2, size: 18), label: Text(item.$3)),
      ])),
      const Divider(height: 1),
      Expanded(child: Padding(padding: const EdgeInsets.all(12), child: StudioCodeField(
        controller: _text,
        decoration: const InputDecoration(hintText: 'Paste NotesNav JSON', border: OutlineInputBorder()),
      ))),
    ]),
    bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12),
      child: FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: const Text('Save JSON')))),
  );
}

Future<String?> showJsonBlocksSheet(BuildContext context, String raw) async {
  Object? root;
  final large = raw.length > 24000;
  try { root = large ? await compute(_decodeBlocks, raw) : jsonDecode(raw); }
  on FormatException {
    if (context.mounted) showMessage(context, 'Fix invalid JSON before editing blocks.', error: true);
    return null;
  }
  if (!context.mounted) return null;
  bool changed = false;
  await showAppBottomSheet<void>(context: context, builder: (_) => JsonBlocksScreen(
    root: root, onChanged: (value) { changed = true; root = value; },
  ));
  if (!changed) return null;
  return large ? await compute(_encodeBlocks, root) : _encodeBlocks(root);
}

class JsonBlocksScreen extends StatefulWidget {
  const JsonBlocksScreen({super.key, required this.root, required this.onChanged});
  final dynamic root;
  final ValueChanged<Object?> onChanged;
  @override
  State<JsonBlocksScreen> createState() => _JsonBlocksScreenState();
}

typedef _BlockRow = ({List<Object> path, dynamic value, int depth});

class _JsonBlocksScreenState extends State<JsonBlocksScreen> {
  late dynamic _root = widget.root;
  final _expanded = <String>{'[]'};
  VoidCallback? _undo;
  String? _notice;
  Timer? _searchTimer;
  String _query = '';
  late List<_BlockRow> _rows = _collect();
  List<Object>? _editPath;
  final _editor = TextEditingController();
  final _blockScroll = ScrollController();
  String? _error;

  @override
  void dispose() { _searchTimer?.cancel(); _editor.dispose(); _blockScroll.dispose(); super.dispose(); }

  dynamic _at(List<Object> path) {
    dynamic value = _root;
    for (final key in path) { value = value[key]; }
    return value;
  }
  Iterable<(Object, dynamic)> _entries(dynamic value) sync* {
    if (value is Map) {
      for (final e in value.entries) { yield (e.key as Object, e.value); }
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) { yield (i, value[i]); }
    }
  }
  bool _container(dynamic value) => value is Map || value is List;
  String _key(List<Object> path) => jsonEncode(path);
  String _label(List<Object> path) => path.isEmpty ? 'root' : path.last.toString();
  String _pathLabel(List<Object> path) => path.isEmpty ? 'root' : path.join(' / ');
  String _hint(dynamic value) {
    if (value is Map) return (value['heading'] ?? value['title'] ?? value['subject'] ??
      value['type'] ?? value['question'] ?? value['text'] ?? '').toString();
    return value is List ? '' : value.toString();
  }
  String _describe(dynamic value) {
    if (value is Map) return 'object · ${value.length} keys';
    if (value is List) return 'array · ${value.length} items';
    if (value is String) return 'string · ${value.length} characters';
    return value == null ? 'null' : value is bool ? 'boolean' : 'number';
  }

  List<_BlockRow> _collect() {
    final rows = <_BlockRow>[];
    final query = _query.trim().toLowerCase();
    void walk(dynamic value, List<Object> path, int depth) {
      if (depth > 64 || (query.isNotEmpty && rows.length >= 100)) return;
      if (query.isEmpty || _label(path).toLowerCase().contains(query) ||
          _hint(value).toLowerCase().contains(query)) {
        rows.add((path: path, value: value, depth: depth));
      }
      if (!_container(value) || (query.isEmpty && !_expanded.contains(_key(path)))) return;
      for (final entry in _entries(value)) {
        walk(entry.$2, [...path, entry.$1], depth + 1);
        if (query.isNotEmpty && rows.length >= 100) break;
      }
    }
    walk(_root, [], 0);
    return rows;
  }

  void _refresh() { _rows = _collect(); }
  void _changed(String notice) {
    _notice = notice;
    _refresh();
    widget.onChanged(_root);
  }
  void _search(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted && value != _query) setState(() { _query = value; _refresh(); });
    });
  }

  // Only one container changes per operation. Preserve its order for undo.
  void _rememberParent(List<Object> path) {
    if (path.isEmpty) {
      final previous = _root;
      _undo = () { _root = previous; };
      return;
    }
    final parentPath = path.sublist(0, path.length - 1);
    final parent = _at(parentPath);
    final previous = parent is List ? List.of(parent) : Map<String, dynamic>.of(parent as Map<String, dynamic>);
    _undo = () {
      if (parentPath.isEmpty) {
        _root = previous;
      } else {
        _at(parentPath.sublist(0, parentPath.length - 1))[parentPath.last] = previous;
      }
    };
  }

  void _toggle(List<Object> path) => setState(() {
    final key = _key(path);
    if (!_expanded.remove(key)) _expanded.add(key);
    _refresh();
  });
  void _startEdit(List<Object> path) => setState(() {
    _editPath = path;
    _editor.text = const JsonEncoder.withIndent('  ').convert(_at(path));
    _error = null;
  });
  void _back() => setState(() { _editPath = null; _error = null; });
  void _format() {
    try { _editor.text = prettyJson(_editor.text); setState(() => _error = null); }
    on FormatException { setState(() => _error = 'Not valid JSON yet.'); }
  }
  void _replace() {
    final path = _editPath!;
    dynamic next;
    try { next = jsonDecode(_editor.text); }
    on FormatException {
      setState(() => _error = 'Invalid JSON. Text values need double quotes.');
      return;
    }
    setState(() {
      _rememberParent(path);
      if (path.isEmpty) { _root = next; }
      else { _at(path.sublist(0, path.length - 1))[path.last] = next; }
      _editPath = null;
      _changed('Replaced ${_pathLabel(path)}');
    });
  }
  void _delete(List<Object> path) {
    if (path.isEmpty) return;
    setState(() {
      _rememberParent(path);
      final parent = _at(path.sublist(0, path.length - 1));
      if (parent is List) { parent.removeAt(path.last as int); }
      else if (parent is Map) { parent.remove(path.last); }
      final prefix = path.sublist(0, path.length - 1);
      _expanded.removeWhere((key) {
        final parts = jsonDecode(key) as List;
        if (parts.length <= prefix.length) return false;
        for (var i = 0; i < prefix.length; i++) {
          if (parts[i] != prefix[i]) return false;
        }
        return true;
      });
      _changed('Deleted ${_pathLabel(path)}');
    });
  }
  void _restore() {
    if (_undo == null) return;
    setState(() {
      _undo!(); _undo = null;
      _expanded..clear()..add('[]');
      _changed('Restored');
    });
  }

  Widget _row(_BlockRow row) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final path = row.path;
    final value = row.value;
    final container = _container(value);
    final searching = _query.trim().isNotEmpty;
    final rawHint = _hint(value);
    final hint = rawHint.length > 160 ? '${rawHint.substring(0, 160)}…' : rawHint;
    final indent = searching ? 0.0 : (row.depth * 12.0).clamp(0.0, 48.0).toDouble();
    return Material(
      color: row.depth.isOdd ? colors.surfaceContainerLow : Colors.transparent,
      child: InkWell(
        onTap: () => container && !searching ? _toggle(path) : _startEdit(path),
        child: Padding(padding: EdgeInsets.fromLTRB(8 + indent, 4, 4, 4),
          child: Row(spacing: 4, children: [
            SizedBox(width: 20, child: container && !searching
              ? Icon(_expanded.contains(_key(path)) ? Icons.expand_more : Icons.chevron_right, size: 20)
              : Icon(Icons.data_object, size: 15, color: colors.onSurfaceVariant)),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
              Text.rich(TextSpan(style: materialListTitleStyle(context), children: [
                TextSpan(text: searching ? _pathLabel(path) : _label(path),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                if (hint.isNotEmpty) TextSpan(text: '  $hint',
                  style: TextStyle(color: colors.onSurfaceVariant, fontWeight: FontWeight.w400)),
              ]), maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(_describe(value), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ])),
            IconButton(tooltip: 'Edit ${_pathLabel(path)}', icon: const Icon(Icons.edit_outlined, size: 20),
              visualDensity: VisualDensity.compact, onPressed: () => _startEdit(path)),
            if (path.isNotEmpty) IconButton(tooltip: 'Delete ${_pathLabel(path)}',
              icon: const Icon(Icons.delete_outline, size: 20),
              visualDensity: VisualDensity.compact, onPressed: () => _delete(path)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = _editPath != null;
    return SafeArea(child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(children: [
            if (editing) IconButton(tooltip: 'Back to blocks', onPressed: _back, icon: const Icon(Icons.arrow_back)),
            Expanded(child: SheetHeading(title: editing ? 'Edit block' : 'Edit blocks', compact: true)),
            IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ])),
        if (editing) ...[
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_pathLabel(_editPath!), maxLines: 1, overflow: TextOverflow.ellipsis)),
          Flexible(child: Padding(padding: const EdgeInsets.all(12),
            child: SizedBox(height: 240, child: StudioCodeField(
              controller: _editor,
              onChanged: (_) { if (_error != null) setState(() => _error = null); },
              decoration: InputDecoration(labelText: 'Block JSON', errorText: _error))))),
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(alignment: WrapAlignment.end, spacing: 6, children: [
              TextButton(onPressed: _format, child: const Text('Format')),
              TextButton(onPressed: _back, child: const Text('Cancel')),
              FilledButton(onPressed: _replace, child: const Text('Replace')),
            ])),
        ] else ...[
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: AppSearchField(hintText: 'Search keys or text', compact: true,
              initialText: _query, onChanged: _search)),
          if (_notice != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(child: Text(_notice!, maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (_undo != null) TextButton.icon(onPressed: _restore, icon: const Icon(Icons.undo), label: const Text('Undo')),
            ])),
          const Divider(height: 1),
          if (_rows.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No matches.')))
          else Flexible(child: AppScrollbar(controller: _blockScroll,
            child: ListView.separated(
              controller: _blockScroll, primary: false, shrinkWrap: true, itemCount: _rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) => _row(_rows[i]),
            ))),
          if (_query.trim().isNotEmpty && _rows.length >= 100)
            const Padding(padding: EdgeInsets.all(8), child: Text('Showing first 100 matches. Refine your search.')),
        ],
      ]),
    ));
  }
}
