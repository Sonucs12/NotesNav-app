import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../widgets/studio_figure_assets.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_storage.dart';
import '../services/studio_files.dart';

class StudioImagesScreen extends StatefulWidget {
  const StudioImagesScreen({super.key, required this.draft, required this.mode,
    required this.storage, required this.engine, required this.onChanged,
    this.embedded = false, this.enabled = true, this.onBusyChanged});
  final StudioDraft draft;
  final StudioMode mode;
  final StudioStorage storage;
  final PdfEngineBridge engine;
  final VoidCallback onChanged;
  final bool embedded, enabled;
  final ValueChanged<bool>? onBusyChanged;
  @override
  State<StudioImagesScreen> createState() => _StudioImagesScreenState();
}

class _StudioImagesScreenState extends State<StudioImagesScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool get _disabled => _busy || !widget.enabled;
  bool _busy = false;
  String? _undoJson;
  final _thumbnailCache = StudioThumbnailCache();
  StudioDraft get draft => widget.draft;

  Future<void> _perform(Future<void> Function() action) async {
    if (_disabled) return;
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    try { await action(); }
    catch (e) { if (mounted) showError(context, e, fallback: 'Could not update figures.'); }
    finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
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

  void _attach(StudioFigure figure, dynamic source) {
    final root = jsonDecode(draft.json);
    dynamic node = root;
    for (final key in figure.path) { node = node[key]; }
    if (node is! Map) return;
    _undoJson = draft.json;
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
        _placed = (data['placed'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _changed();
        if (mounted) showMessage(context, 'Matched ${(data['placed'] as List? ?? []).length} figures.');
      } else if (mounted) {
        showMessage(context, 'Valid notes JSON is required for auto-placement.', error: true);
      }
    } finally { await result.directory.delete(recursive: true); }
  });

  Widget _thumbnail(String? source, String title) =>
    StudioFigureThumbnail(source: source, title: title, cache: _thumbnailCache);

  Widget _figureRow(StudioFigure figure, String? source) {
    final theme = Theme.of(context);
    final attached = source != null;
    final status = attached ? const Color(0xFF10B981) : theme.colorScheme.onSurfaceVariant;
    return Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(spacing: 6, children: [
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
        _action('Paste image', Icons.content_paste, () => _paste(figure: figure)),
        _action(attached ? 'Replace' : 'Browse', Icons.upload_outlined, () => _pick(figure: figure)),
      ]));
  }

  Widget _action(String label, IconData icon, VoidCallback action) => IconButton(
    tooltip: label, onPressed: _disabled ? null : action,
    constraints: const BoxConstraints.tightFor(width: 36, height: 42),
    padding: EdgeInsets.zero, visualDensity: VisualDensity.compact,
    icon: Icon(icon, size: 20),
  );

  Map<String, String> _resolvedImages = const {};
  List<StudioFigure>? _resolvedFigures;
  List<String?> _sources = const [];
  void _resolve(List<StudioFigure> figures) {
    if (identical(_resolvedFigures, figures) &&
        _resolvedImages.length == draft.images.length &&
        _resolvedImages.entries.every((e) => draft.images[e.key] == e.value)) return;
    _resolvedFigures = figures;
    _resolvedImages = Map.of(draft.images);
    _sources = [for (final figure in figures) resolveStudioFigure(figure.source, _resolvedImages)];
  }

  void _undo() {
    if (_undoJson == null || _disabled) return;
    draft.json = _undoJson!;
    _undoJson = null;
    _placed = const [];
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final figures = _figures();
    _resolve(figures);
    final attached = _sources.where((source) => source != null).length;
    final panel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 8), child: Row(spacing: 8, children: [
        Icon(Icons.image_outlined, size: 20, color: colors.primary),
        Expanded(child: Text('Figures & Diagrams', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
        if (_undoJson != null) _action('Undo JSON change', Icons.undo, _undo),
      ])),
      Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: Row(spacing: 8, children: [
            const Icon(Icons.image_outlined, size: 24),
            Expanded(child: Text('Figure & Diagram Images', maxLines: 1,
              overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context))),
            OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 9),
                minimumSize: const Size(0, 36)),
              onPressed: _disabled ? null : () => _pick(),
              child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                const Icon(Icons.upload_outlined, size: 18),
                Text(draft.images.isEmpty ? 'Upload images' : 'Add more', style: theme.textTheme.labelMedium),
              ]),
            ),
          ])),
          if (_busy) const LinearProgressIndicator(),
          if (figures.isNotEmpty) ...[
            const Divider(height: 1),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: Row(spacing: 6, children: [
              Icon(Icons.image_outlined, size: 16, color: colors.primary),
              Expanded(child: Text('Figure Placeholders (${figures.length})', maxLines: 1,
                overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge)),
              Text('$attached/${figures.length} attached', style: theme.textTheme.bodySmall),
            ])),
            const Divider(height: 1),
            SizedBox(height: (figures.length * 62.0).clamp(62.0, 320.0).toDouble(),
              child: ListView.separated(
                key: const PageStorageKey('studio-figure-list'), primary: false,
                padding: EdgeInsets.zero, itemCount: figures.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, index) => RepaintBoundary(
                  key: ValueKey(figures[index].key),
                  child: _figureRow(figures[index], _sources[index])),
              )),
          ] else const Padding(padding: EdgeInsets.all(12),
            child: Text('No figure placeholders found. Import notes JSON first.')),
          if (draft.images.isNotEmpty) ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 10),
            title: Text('Uploaded images (${draft.images.length})', style: theme.textTheme.labelLarge),
            children: [
              for (final entry in draft.images.entries)
                ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  leading: _thumbnail(entry.value, entry.key),
                  title: Text(entry.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
                  trailing: _action('Remove attachment', Icons.close, () {
                    draft.images.remove(entry.key); _changed();
                  })),
            ]),
          if (widget.mode != StudioMode.pyq) ...[
            const Divider(height: 1),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: Row(spacing: 8, children: [
              if (draft.supportPath != null) _thumbnail(draft.supportPath, 'Support page')
              else const Icon(Icons.favorite_border, size: 24),
              Expanded(child: Text('Support Page Image', maxLines: 1,
                overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context))),
              if (draft.supportPath != null) _action('Remove support page', Icons.close, () {
                draft.supportPath = null; _changed();
              }),
              OutlinedButton(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 9),
                  minimumSize: const Size(0, 36)),
                onPressed: _disabled ? null : () => _pick(support: true),
                child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
                  const Icon(Icons.upload_outlined, size: 18),
                  Text(draft.supportPath == null ? 'Add support page' : 'Change', style: theme.textTheme.labelMedium),
                ]),
              ),
            ])),
            if (draft.images.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(padding: const EdgeInsets.all(10), child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(spacing: 8, children: [
                    Expanded(child: Text('Auto-place figures', style: materialListTitleStyle(context))),
                    TextButton(onPressed: _disabled ? null : _autoPlace, child: const Text('Sync into JSON')),
                  ]),
                  for (final item in _placed) ListTile(contentPadding: EdgeInsets.zero,
                    leading: _thumbnail(resolveStudioFigure(item['filename'], draft.images), item['filename'].toString()),
                    title: Text(item['filename'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
                    subtitle: Text(item['sectionHeading']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)),
                ],
              )),
            ],
          ],
        ]),
      ),
    ]);
    return widget.embedded ? panel : Scaffold(
      appBar: AppBar(title: const Text('Figures & diagrams')),
      body: ListView(padding: const EdgeInsets.all(12), children: [panel]),
    );
  }
}
