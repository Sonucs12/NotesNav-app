import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;

import '../../../ui/widgets/messages.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_storage.dart';

class StudioImagesScreen extends StatefulWidget {
  const StudioImagesScreen({super.key, required this.draft, required this.mode,
    required this.storage, required this.engine, required this.onChanged});
  final StudioDraft draft;
  final StudioMode mode;
  final StudioStorage storage;
  final PdfEngineBridge engine;
  final VoidCallback onChanged;
  @override
  State<StudioImagesScreen> createState() => _StudioImagesScreenState();
}

class _StudioImagesScreenState extends State<StudioImagesScreen> {
  bool _busy = false;
  String? _undoJson;
  final _originals = <String, dynamic>{};
  StudioDraft get draft => widget.draft;

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try { await action(); }
    catch (e) { if (mounted) showError(context, e, fallback: 'Could not update figures.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _changed() {
    widget.onChanged();
    if (mounted) setState(() {});
  }

  Future<void> _pick({bool support = false, _Figure? figure}) => _perform(() async {
    const extensions = ['png', 'jpg', 'jpeg', 'svg'];
    final List<PlatformFile> picked;
    if (support || figure != null) {
      final item = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensions);
      picked = item == null ? [] : [item];
    } else {
      picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    }
    if (picked.isEmpty) return;
    for (final item in picked) {
      if (item.path == null) continue;
      final file = await widget.storage.importImage(item.path!, item.name);
      if (support) { draft.supportPath = file; }
      else {
        final name = _uniqueName(item.name);
        draft.images[name] = file;
        if (figure != null) _attach(figure, name);
      }
    }
    _changed();
  });

  String _uniqueName(String name) {
    var result = p.basename(name);
    var index = 2;
    while (draft.images.containsKey(result)) {
      result = '${p.basenameWithoutExtension(name)}-$index${p.extension(name)}';
      index++;
    }
    return result;
  }

  Future<void> _paste({_Figure? figure, bool support = false}) => _perform(() async {
    final path = await widget.engine.pasteImage();
    if (path == null) {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
      if (text != null && text.startsWith('<svg') && figure != null) {
        _attach(figure, text);
        _changed();
        return;
      }
      if (mounted) showMessage(context, 'No supported image found in clipboard. Use Upload instead.');
      return;
    }
    try {
      final name = _uniqueName(p.basename(path));
      final copied = await widget.storage.importImage(path, name);
      if (support) { draft.supportPath = copied; }
      else {
        draft.images[name] = copied;
        if (figure != null) _attach(figure, name);
      }
      _changed();
    } finally {
      try { await File(path).delete(); } catch (_) {}
    }
  });

  List<_Figure> _figures() {
    try {
      final root = jsonDecode(draft.json);
      final result = <_Figure>[];
      void walk(dynamic value, List<Object> path) {
        if (path.length > 64 || result.length >= 500) return;
        if (value is Map) {
          if (value['type'] == 'image') {
            result.add(_Figure(path, 'src', (value['caption'] ?? 'Figure').toString(), value['src']));
          } else if (widget.mode == StudioMode.pyq && value['question'] is String) {
            result.add(_Figure(path, 'image', (value['caption'] ?? value['question']).toString(), value['image'] ?? value['figure']));
          }
          for (final entry in value.entries) { walk(entry.value, [...path, entry.key as Object]); }
        } else if (value is List) {
          for (var i = 0; i < value.length; i++) { walk(value[i], [...path, i]); }
        }
      }
      walk(root, []);
      return result;
    } catch (_) { return []; }
  }

  void _attach(_Figure figure, dynamic source, {bool undo = false}) {
    final root = jsonDecode(draft.json);
    dynamic node = root;
    for (final key in figure.path) { node = node[key]; }
    if (node is! Map) return;
    _undoJson = draft.json;
    if (!undo) _originals.putIfAbsent(figure.key, () => node[figure.field]);
    if (source == null) { node.remove(figure.field); }
    else { node[figure.field] = source; }
    draft.json = const JsonEncoder.withIndent('  ').convert(root);
  }

  Future<void> _autoPlace() => _perform(() async {
    final result = await widget.engine.run(widget.mode, draft, 'autoPlace');
    try {
      final data = result.data;
      if (data['json'] is String) {
        _undoJson = draft.json;
        draft.json = data['json'] as String;
        _originals.clear();
        _changed();
        if (mounted) showMessage(context, 'Matched ${(data['placed'] as List? ?? []).length} figures.');
      } else if (mounted) {
        showMessage(context, 'Valid notes JSON is required for auto-placement.', error: true);
      }
    } finally { await result.directory.delete(recursive: true); }
  });

  Widget _thumbnail(String? path) {
    if (path == null) return const Icon(Icons.image_outlined);
    final file = File(path);
    return SizedBox.square(dimension: 42, child: ClipRRect(borderRadius: BorderRadius.circular(6),
      child: p.extension(path).toLowerCase() == '.svg'
        ? SvgPicture.file(file, fit: BoxFit.contain, placeholderBuilder: (_) => const Icon(Icons.image_outlined))
        : Image.file(file, fit: BoxFit.cover, cacheWidth: 100,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))));
  }

  void _preview(String path, String title) => showDialog<void>(context: context, builder: (ctx) => Dialog(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      ListTile(title: Text(title, maxLines: 2), trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
      Flexible(child: InteractiveViewer(child: p.extension(path).toLowerCase() == '.svg'
        ? SvgPicture.file(File(path)) : Image.file(File(path), errorBuilder: (_, __, ___) => const Text('Image unavailable')))),
      const SizedBox(height: 16),
    ]),
  ));

  @override
  Widget build(BuildContext context) {
    final figures = _figures();
    return Scaffold(appBar: AppBar(title: const Text('Figures & diagrams'), actions: [
      IconButton(tooltip: 'Undo JSON change', icon: const Icon(Icons.undo), onPressed: _undoJson == null || _busy ? null : () {
        draft.json = _undoJson!; _undoJson = null; _originals.clear(); _changed();
      }),
    ]), body: ListView(padding: const EdgeInsets.all(12), children: [
      if (_busy) const LinearProgressIndicator(),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _busy ? null : () => _pick(), icon: const Icon(Icons.upload_file), label: const Text('Upload images')),
        OutlinedButton.icon(onPressed: _busy ? null : () => _paste(), icon: const Icon(Icons.content_paste), label: const Text('Paste image')),
        if (widget.mode != StudioMode.pyq)
          OutlinedButton.icon(onPressed: _busy || draft.images.isEmpty ? null : _autoPlace,
            icon: const Icon(Icons.auto_awesome), label: const Text('Auto-place')),
      ]),
      const SizedBox(height: 12),
      Text('Uploaded images (${draft.images.length})', style: Theme.of(context).textTheme.titleMedium),
      if (draft.images.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('PNG, JPEG and SVG supported.')),
      for (final entry in draft.images.entries)
        ListTile(leading: _thumbnail(entry.value), title: Text(entry.key, maxLines: 2),
          onTap: () => _preview(entry.value, entry.key),
          trailing: IconButton(tooltip: 'Remove attachment', onPressed: _busy ? null : () {
            draft.images.remove(entry.key); _changed();
          }, icon: const Icon(Icons.close))),
      const Divider(),
      if (widget.mode != StudioMode.pyq) ...[
        ListTile(leading: _thumbnail(draft.supportPath), title: const Text('Support page image'),
          subtitle: Text(draft.supportPath == null ? 'Optional' : 'Image attached'),
          onTap: _busy ? null : () => _pick(support: true),
          trailing: Wrap(spacing: 0, children: [
            IconButton(tooltip: 'Paste support image', onPressed: _busy ? null : () => _paste(support: true), icon: const Icon(Icons.content_paste)),
            if (draft.supportPath != null) IconButton(tooltip: 'Remove support page', onPressed: _busy ? null : () { draft.supportPath = null; _changed(); }, icon: const Icon(Icons.close)),
          ])),
        const Divider(),
      ],
      Text('JSON figure placeholders', style: Theme.of(context).textTheme.titleMedium),
      if (figures.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('No image placeholders found. Import JSON or use auto-placement.')),
      for (final figure in figures)
        ListTile(leading: _thumbnail(draft.images[figure.source?.toString()]),
          title: Text(figure.caption, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text(figure.source?.toString().startsWith('<svg') == true ? 'Inline SVG' :
            figure.source == null || figure.source.toString().isEmpty ? 'No image attached' : 'Image source set'),
          trailing: PopupMenuButton<String>(enabled: !_busy, onSelected: (action) async {
            if (action == 'upload') await _pick(figure: figure);
            if (action == 'paste') await _paste(figure: figure);
            if (action == 'undo') { _attach(figure, _originals.remove(figure.key), undo: true); _changed(); }
            if (action == 'choose' && mounted) {
              final name = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
                title: const Text('Choose uploaded image'),
                children: [for (final item in draft.images.keys) SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, item), child: Text(item))],
              ));
              if (name != null && mounted) { _attach(figure, name); _changed(); }
            }
          }, itemBuilder: (_) => [
            const PopupMenuItem(value: 'upload', child: Text('Upload replacement')),
            const PopupMenuItem(value: 'paste', child: Text('Paste image / SVG')),
            if (draft.images.isNotEmpty) const PopupMenuItem(value: 'choose', child: Text('Choose uploaded image')),
            if (_originals.containsKey(figure.key)) const PopupMenuItem(value: 'undo', child: Text('Restore original source')),
          ])),
    ]));
  }
}

class _Figure {
  const _Figure(this.path, this.field, this.caption, this.source);
  final List<Object> path;
  final String field, caption;
  final dynamic source;
  String get key => jsonEncode(path);
}
