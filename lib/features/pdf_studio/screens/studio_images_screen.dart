import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/section_card.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../../../ui/widgets/app_select.dart';
import '../widgets/studio_figure_assets.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_storage.dart';
import '../services/studio_files.dart';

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

  Future<void> _pick({bool support = false, StudioFigure? figure}) => _perform(() async {
    final picked = await StudioFiles.pick(images: true, multiple: !support && figure == null);
    if (picked.isEmpty) return;
    try {
      for (final item in picked) {
        final file = await widget.storage.importImage(item.path, item.name);
        if (support) { draft.supportPath = file; }
        else {
          final name = _uniqueName(item.name);
          draft.images[name] = file;
          if (figure != null) _attach(figure, name);
        }
      }
    } finally {
      for (final item in picked) { await StudioFiles.release(item); }
      _changed();
    }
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

  Future<void> _paste({StudioFigure? figure, bool support = false}) => _perform(() async {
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

  String? _cachedJson;
  List<StudioFigure> _cachedFigures = const [];
  List<StudioFigure> _figures() {
    if (_cachedJson != draft.json) {
      _cachedJson = draft.json;
      _cachedFigures = detectStudioFigures(draft.json, widget.mode);
    }
    return _cachedFigures;
  }
  List<Map<String, dynamic>> _placed = const [];

  void _attach(StudioFigure figure, dynamic source, {bool undo = false}) {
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
        _placed = (data['placed'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _changed();
        if (mounted) showMessage(context, 'Matched ${(data['placed'] as List? ?? []).length} figures.');
      } else if (mounted) {
        showMessage(context, 'Valid notes JSON is required for auto-placement.', error: true);
      }
    } finally { await result.directory.delete(recursive: true); }
  });

  Widget _thumbnail(String? source, String title) =>
    StudioFigureThumbnail(source: source, title: title);

  Future<void> _choose(StudioFigure figure) async {
    final name = await showAppSelectSheet<String>(context: context, title: 'Choose uploaded image',
      options: [for (final item in draft.images.keys) SelectOption(value: item, label: item)],
      selected: figure.source is String ? figure.source as String : null);
    if (name != null && mounted) { _attach(figure, name); _changed(); }
  }

  Widget _figureRow(StudioFigure figure) {
    final theme = Theme.of(context);
    final source = resolveStudioFigure(figure.source, draft.images);
    final attached = source != null;
    final status = attached ? const Color(0xFF10B981) : theme.colorScheme.onSurfaceVariant;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Row(spacing: 8, children: [
        _thumbnail(source, figure.caption),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
          Row(spacing: 5, children: [
            Icon(Icons.circle, size: 9, color: status),
            Expanded(child: Text(figure.caption, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: materialListTitleStyle(context))),
          ]),
          Text.rich(TextSpan(children: [
            if (figure.section.isNotEmpty) TextSpan(text: '${figure.section} · '),
            TextSpan(text: attached ? '✓ Ready' : 'Missing', style: TextStyle(color: status)),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
        ])),
        IconButton(tooltip: 'Paste image', onPressed: _busy ? null : () => _paste(figure: figure),
          visualDensity: VisualDensity.compact, icon: const Icon(Icons.content_paste, size: 20)),
        IconButton(tooltip: attached ? 'Replace' : 'Browse', onPressed: _busy ? null : () => _pick(figure: figure),
          visualDensity: VisualDensity.compact, icon: const Icon(Icons.upload_outlined, size: 20)),
        PopupMenuButton<String>(tooltip: 'More figure actions', enabled: !_busy,
          onSelected: (action) async {
            if (action == 'undo') {
              _attach(figure, _originals.remove(figure.key), undo: true); _changed();
            } else if (action == 'choose') { await _choose(figure); }
          }, itemBuilder: (_) => [
            if (draft.images.isNotEmpty) const PopupMenuItem(value: 'choose', child: Text('Choose uploaded image')),
            if (_originals.containsKey(figure.key)) const PopupMenuItem(value: 'undo', child: Text('Restore original source')),
          ], icon: const Icon(Icons.more_vert, size: 18)),
      ]));
  }

  @override
  Widget build(BuildContext context) {
    final figures = _figures();
    final attached = figures.where((f) => resolveStudioFigure(f.source, draft.images) != null).length;
    return Scaffold(appBar: AppBar(title: const Text('Figures & diagrams'), actions: [
      IconButton(tooltip: 'Undo JSON change', icon: const Icon(Icons.undo), onPressed: _undoJson == null || _busy ? null : () {
        draft.json = _undoJson!; _undoJson = null; _originals.clear(); _placed = const []; _changed();
      }),
    ]), body: ListView(padding: const EdgeInsets.all(12), children: [
      if (_busy) const LinearProgressIndicator(),
      SectionCard(icon: Icons.image_outlined, title: 'Figure & diagram images', children: [
        Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.icon(onPressed: _busy ? null : () => _pick(), icon: const Icon(Icons.upload_file),
            label: Text(draft.images.isEmpty ? 'Upload images' : 'Add more')),
          OutlinedButton.icon(onPressed: _busy ? null : () => _paste(), icon: const Icon(Icons.content_paste),
            label: const Text('Paste')),
        ]),
        if (figures.isNotEmpty) ...[
          Row(children: [
            Expanded(child: Text('Figure Placeholders (${figures.length})', style: Theme.of(context).textTheme.titleSmall)),
            Text('$attached/${figures.length} attached', style: Theme.of(context).textTheme.bodySmall),
          ]),
          SizedBox(height: (figures.length * 66.0).clamp(66.0, 400.0).toDouble(),
            child: ListView.separated(primary: false, itemCount: figures.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, index) => _figureRow(figures[index]))),
        ] else const Text('No figure placeholders found. Import notes JSON first.'),
        if (draft.images.isNotEmpty) ExpansionTile(
          tilePadding: EdgeInsets.zero, title: Text('Uploaded images (${draft.images.length})'),
          children: [
            for (final entry in draft.images.entries)
              ListTile(contentPadding: EdgeInsets.zero, leading: _thumbnail(entry.value, entry.key),
                title: Text(entry.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
                trailing: IconButton(tooltip: 'Remove attachment', onPressed: _busy ? null : () {
                  draft.images.remove(entry.key); _changed();
                }, icon: const Icon(Icons.close))),
          ]),
      ]),
      if (widget.mode != StudioMode.pyq) ...[
        const SizedBox(height: 12),
        SectionCard(icon: Icons.favorite_border, title: 'Support page image', children: [
          Row(spacing: 8, children: [
            _thumbnail(draft.supportPath, 'Support page'),
            Expanded(child: Text(draft.supportPath == null ? 'Optional' : 'Image attached', style: materialListTitleStyle(context))),
            IconButton(tooltip: 'Paste support image', onPressed: _busy ? null : () => _paste(support: true),
              icon: const Icon(Icons.content_paste)),
            IconButton(tooltip: draft.supportPath == null ? 'Add support page' : 'Change support page',
              onPressed: _busy ? null : () => _pick(support: true), icon: const Icon(Icons.upload_outlined)),
            if (draft.supportPath != null) IconButton(tooltip: 'Remove support page', onPressed: _busy ? null : () {
              draft.supportPath = null; _changed();
            }, icon: const Icon(Icons.close)),
          ]),
        ]),
        const SizedBox(height: 12),
        SectionCard(icon: Icons.auto_awesome_outlined, title: 'Auto-place figures', children: [
          if (_placed.isNotEmpty) ...[
            Text('${_placed.length} figures matched', style: Theme.of(context).textTheme.bodySmall),
            for (final item in _placed) ListTile(contentPadding: EdgeInsets.zero,
              leading: _thumbnail(resolveStudioFigure(item['filename'], draft.images), item['filename'].toString()),
              title: Text(item['filename'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
              subtitle: Text(item['sectionHeading']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          OutlinedButton.icon(onPressed: _busy || draft.images.isEmpty ? null : _autoPlace,
            icon: const Icon(Icons.auto_awesome), label: const Text('Sync into JSON')),
        ]),
      ],
    ]));
  }
}
