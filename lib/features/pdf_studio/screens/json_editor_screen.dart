import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';

import '../../../ui/widgets/messages.dart';
import '../services/studio_files.dart';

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

String prettyJson(String raw) => const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));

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
        case 'format': _replace(prettyJson(_text.text)); break;
        case 'clear': _replace(''); break;
        case 'undo':
          final previous = _undo;
          if (previous != null) { _text.text = previous; _undo = null; }
          break;
        case 'blocks':
          final raw = jsonDecode(_text.text);
          final value = await Navigator.push<String>(context, MaterialPageRoute(
            builder: (_) => JsonBlocksScreen(root: raw)));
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
      Expanded(child: Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _text, expands: true, maxLines: null, minLines: null,
        keyboardType: TextInputType.multiline, autocorrect: false, enableSuggestions: false,
        textAlignVertical: TextAlignVertical.top, style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: const InputDecoration(hintText: 'Paste NotesNav JSON', border: OutlineInputBorder()),
      ))),
    ]),
    bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12),
      child: FilledButton(onPressed: () => Navigator.pop(context, _text.text), child: const Text('Save JSON')))),
  );
}

class JsonBlocksScreen extends StatefulWidget {
  const JsonBlocksScreen({super.key, required this.root});
  final dynamic root;
  @override
  State<JsonBlocksScreen> createState() => _JsonBlocksScreenState();
}

class _JsonBlocksScreenState extends State<JsonBlocksScreen> {
  late dynamic _root = widget.root;
  String? _undo;
  String _query = '';
  List<Object> _path = [];

  dynamic _at(List<Object> path) {
    dynamic value = _root;
    for (final key in path) { value = value[key]; }
    return value;
  }

  List<(Object, dynamic)> _entries(dynamic value) {
    if (value is Map) return value.entries.map<(Object, dynamic)>((e) => (e.key as Object, e.value)).toList();
    if (value is List) return [for (var i = 0; i < value.length; i++) (i, value[i])];
    return [];
  }

  bool _container(dynamic value) => value is Map || value is List;
  String _label(dynamic value) {
    if (value is Map) return (value['type'] ?? value['heading'] ?? value['title'] ?? value['question'] ?? '${value.length} fields').toString();
    if (value is List) return '${value.length} items';
    return value.toString();
  }

  Future<void> _edit(List<Object> path) async {
    final controller = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(_at(path)));
    String? error;
    final result = await showDialog<String>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(title: const Text('Edit block'),
        content: SizedBox(width: 500, child: TextField(controller: controller,
          maxLines: 12, style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: InputDecoration(errorText: error, border: const OutlineInputBorder()))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            try { jsonDecode(controller.text); Navigator.pop(ctx, controller.text); }
            catch (_) { setDialogState(() => error = 'Invalid JSON'); }
          }, child: const Text('Save')),
        ])));
    controller.dispose();
    if (result == null || !mounted) return;
    setState(() {
      _undo = jsonEncode(_root);
      if (path.isEmpty) { _root = jsonDecode(result); }
      else { _at(path.sublist(0, path.length - 1))[path.last] = jsonDecode(result); }
    });
  }

  void _delete(List<Object> path) {
    if (path.isEmpty) return;
    setState(() {
      _undo = jsonEncode(_root);
      final parent = _at(path.sublist(0, path.length - 1));
      if (parent is List) { parent.removeAt(path.last as int); }
      else if (parent is Map) { parent.remove(path.last); }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = <(List<Object>, dynamic)>[];
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      for (final entry in _entries(_at(_path))) { rows.add(([..._path, entry.$1], entry.$2)); }
    } else {
      void walk(dynamic value, List<Object> path) {
        if (rows.length >= 250 || path.length > 64) return;
        for (final entry in _entries(value)) {
          final next = [...path, entry.$1];
          if (entry.$1.toString().toLowerCase().contains(query) || _label(entry.$2).toLowerCase().contains(query)) rows.add((next, entry.$2));
          if (_container(entry.$2)) walk(entry.$2, next);
        }
      }
      walk(_root, []);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Edit JSON blocks'), actions: [
        IconButton(tooltip: 'Undo', icon: const Icon(Icons.undo), onPressed: _undo == null ? null : () => setState(() {
          _root = jsonDecode(_undo!); _undo = null; _path = [];
        })),
        IconButton(tooltip: 'Save blocks', icon: const Icon(Icons.check),
          onPressed: () => Navigator.pop(context, const JsonEncoder.withIndent('  ').convert(_root))),
      ]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: TextField(onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search keys or text'))),
        ListTile(leading: IconButton(tooltip: 'Parent', icon: const Icon(Icons.arrow_upward),
          onPressed: _path.isEmpty ? null : () => setState(() => _path = _path.sublist(0, _path.length - 1))),
          title: Text(_path.isEmpty ? 'Root' : _path.join(' / '), maxLines: 1),
          trailing: TextButton(onPressed: () => _edit(_path), child: const Text('Edit'))),
        Expanded(child: ListView.builder(itemCount: rows.length, itemBuilder: (context, index) {
          final (path, value) = rows[index];
          return ListTile(
            leading: Icon(_container(value) ? Icons.folder_outlined : Icons.text_snippet_outlined),
            title: Text(query.isEmpty ? path.last.toString() : path.join(' / '), maxLines: 1),
            subtitle: Text(_label(value), maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () { if (_container(value)) { setState(() { _path = path; _query = ''; }); } else { _edit(path); } },
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(path)),
              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(path)),
            ]),
          );
        })),
      ]),
    );
  }
}
