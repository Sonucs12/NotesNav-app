import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../../ui/widgets/app_scrollbar.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as p;

import '../../../ui/widgets/messages.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../../../ui/widgets/section_card.dart';
import '../widgets/studio_figure_assets.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../services/studio_share.dart';
import '../services/studio_storage.dart';
import '../services/studio_files.dart';
import '../services/studio_clipboard.dart';

class StudioImagesScreen extends StatefulWidget {
  const StudioImagesScreen({super.key, required this.draft, required this.mode,
    required this.storage, required this.engine, required this.onChanged,
    this.embedded = false, this.enabled = true, this.onBusyChanged, this.beforeAutoPlace});
  final StudioDraft draft;
  final StudioMode mode;
  final StudioStorage storage;
  final PdfEngineBridge engine;
  final VoidCallback onChanged;
  final bool embedded, enabled;
  final Future<void> Function(bool)? onBusyChanged;
  final Future<void> Function()? beforeAutoPlace;
  @override
  State<StudioImagesScreen> createState() => _StudioImagesScreenState();
}

class _StudioImagesScreenState extends State<StudioImagesScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool get _disabled => _busy || _checkingClipboard || _detecting || !widget.enabled;
  bool _busy = false;
  bool _checkingClipboard = false;
  String? _undoJson;
  final _thumbnailCache = StudioThumbnailCache();
  final _figureScroll = ScrollController();
  @override
  void dispose() { _figureScroll.dispose(); super.dispose(); }
  StudioDraft get draft => widget.draft;

  Future<void> _perform(Future<void> Function() action) async {
    if (_disabled) return;
    setState(() => _busy = true);
    try {
      await widget.onBusyChanged?.call(true);
      if (mounted) await action();
    }
    catch (e) { if (mounted) showError(context, e, fallback: 'Could not update figures.'); }
    finally {
      if (mounted) {
        setState(() => _busy = false);
        await widget.onBusyChanged?.call(false);
      }
    }
  }

  void _changed() {
    widget.onChanged();
    if (mounted) setState(_refreshFigures);
  }

  Future<void> _pick({bool support = false, StudioFigure? figure}) => _perform(() async {
    final picked = await StudioFiles.pick(images: true, multiple: !support && figure == null);
    if (picked.isEmpty) return;
    var changed = false;
    try {
      for (final item in picked) {
        final file = await widget.storage.importImage(item.path, item.name);
        if (support) { draft.supportPath = file; }
        else {
          final name = _uniqueName(item.name);
          draft.images[name] = file;
          changed = true;
          if (figure != null) await _attach(figure, name);
        }
        changed = true;
      }
    } finally {
      for (final item in picked) { await StudioFiles.release(item); }
      if (changed) _changed();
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

  Future<void> _paste({StudioFigure? figure, bool support = false}) async {
    if (_disabled) return;
    // Checking the clipboard is a no-op until an actual image is available.
    // Do not change the page geometry or disable/enable every row.
    _checkingClipboard = true;
    String? path;
    try {
      path = await readStudioClipboardImage(widget.engine);
    } catch (e) {
      if (mounted) showError(context, e, fallback: 'Could not read clipboard image.');
      return;
    } finally {
      _checkingClipboard = false;
    }
    if (!mounted) {
      if (path != null) { try { await File(path).delete(); } catch (_) {} }
      return;
    }
    if (path == null) {
      if (mounted) showMessage(context,
        'Clipboard has no accessible image. Copy the actual image, not its link, or use Upload.');
      return;
    }
    final imagePath = path;
    await _perform(() async {
    try {
      final name = _uniqueName(p.basename(imagePath));
      final copied = await widget.storage.importImage(imagePath, name);
      if (support) { draft.supportPath = copied; }
      else {
        draft.images[name] = copied;
        if (figure != null) await _attach(figure, name);
      }
      _changed();
    } finally {
      try { await File(imagePath).delete(); } catch (_) {}
    }
    });
  }

  String? _cachedJson;
  List<StudioFigure> _cachedFigures = const [];
  bool _detecting = false;
  int _figureRevision = 0;

  @override
  void initState() {
    super.initState();
    _refreshFigures();
  }

  void _refreshFigures() {
    final json = draft.json;
    if (_cachedJson == json) return;
    _cachedJson = json;
    final revision = ++_figureRevision;
    if (json.length <= 24000) {
      _cachedFigures = detectStudioFigures(json, widget.mode);
      _detecting = false;
      return;
    }
    _detecting = true;
    compute(_detectFigures, (json: json, mode: widget.mode)).then((figures) {
      if (!mounted || revision != _figureRevision) return;
      setState(() { _cachedFigures = figures; _detecting = false; });
    }, onError: (Object error, StackTrace stack) {
      if (!mounted || revision != _figureRevision) return;
      setState(() { _cachedFigures = const []; _detecting = false; });
      showError(context, error, fallback: 'Could not detect figures.');
    });
  }
  List<Map<String, dynamic>> _placed = const [];

  Map<String, String>? _undoImages;
  Future<void> _attach(StudioFigure figure, String source) async {
    final previous = draft.json;
    final old = resolveStudioFigure(figure.source, draft.images);
    final next = await compute(_attachFigure, (json: previous, path: figure.path, field: figure.field, source: source));
    _undoJson = previous;
    _undoImages = Map.of(draft.images)..remove(source);
    draft.json = next;
    // Replaced assets must not become extra unassigned uploads. Keep shared
    // sources and physical files (saved PDF drafts may still refer to them).
    if (old != null && _cachedFigures.where((f) =>
        resolveStudioFigure(f.source, draft.images) == old).length == 1) {
      draft.images.removeWhere((key, value) => key != source && value == old);
    }
  }

  Future<void> _autoPlace() => _perform(() async {
    // Only auto-placement needs the shared PDF engine.
    await widget.beforeAutoPlace?.call();
    if (!mounted) return;
    final result = await widget.engine.run(widget.mode, draft, 'autoPlace');
    try {
      final data = result.data;
      if (data['json'] is String) {
        final next = data['json'] as String;
        final changed = next != draft.json;
        if (changed) { _undoJson = draft.json; _undoImages = Map.of(draft.images); draft.json = next; }
        _placed = (data['placed'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        if (changed) _changed();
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
            TextSpan(text: figure.embedded ? '✓ In Markdown' : attached ? '✓ Ready' : 'Missing', style: TextStyle(color: status)),
          ]), maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
        ])),
        // Diagrams written in Markdown are part of the text, so they are shown but not replaced here.
        if (!figure.embedded) Row(mainAxisSize: MainAxisSize.min, spacing: 0, children: [
          _action('Paste image', Icons.content_paste, () => _paste(figure: figure)),
          _action(attached ? 'Replace' : 'Browse', Icons.upload_outlined, () => _pick(figure: figure)),
        ]),
      ]));
  }

  Widget _action(String label, IconData icon, VoidCallback action) => IconButton(
    tooltip: label, onPressed: _disabled ? null : action,
    constraints: const BoxConstraints.tightFor(width: 34, height: 42),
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
    if (_undoImages != null) { draft.images..clear()..addAll(_undoImages!); }
    _undoImages = null;
    _undoJson = null;
    _placed = const [];
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final figures = _cachedFigures;
    _resolve(figures);
    final attached = _sources.where((source) => source != null).length;
    final assigned = _sources.whereType<String>().toSet();
    final unassigned = draft.images.values.where((path) => !assigned.contains(path)).length;
    final panel = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
      SectionCard(icon: Icons.image_outlined, title: 'Figure & diagram images',
        fullWidthRows: true, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            FilledButton.icon(onPressed: _disabled ? null : () => _pick(), icon: const Icon(Icons.upload_file),
              label: Text(draft.images.isEmpty ? 'Upload images' : 'Add more')),
            OutlinedButton.icon(onPressed: _disabled ? null : () => _paste(), icon: const Icon(Icons.content_paste),
              label: const Text('Paste')),
          ]),
          // Detection uses a fixed status area; image actions never insert a progress row.
          if (figures.isNotEmpty) ...[
            Row(children: [
              Expanded(child: Text(figures.every((f) => f.embedded)
                  ? 'Diagrams in Markdown (${figures.length})' : 'Figure Placeholders (${figures.length})',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall)),
              if (!figures.every((f) => f.embedded))
                Text('$attached/${figures.length} attached', style: theme.textTheme.bodySmall),
            ]),
            SectionCardRows(children: [
              const Divider(height: 1),
              SizedBox(height: (figures.length * 62.0).clamp(62.0, 320.0).toDouble(),
                child: AppScrollbar(controller: _figureScroll,
                  child: ListView.separated(
                  controller: _figureScroll,
                  key: const PageStorageKey('studio-figure-list'), primary: false,
                  padding: EdgeInsets.zero, itemCount: figures.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, index) => RepaintBoundary(
                    key: ValueKey(figures[index].key),
                    child: _figureRow(figures[index], _sources[index])),
                ))),
              const Divider(height: 1),
            ]),
          ] else if (_detecting) const Text('Detecting figure placeholders…')
          else Text(isStudioMarkdown(draft.json)
            ? 'No diagrams found in the Markdown. Add them as ~~~svg blocks.'
            : 'No figure placeholders found. Import notes JSON first.'),
          if (_undoJson != null) Align(alignment: Alignment.centerRight,
            child: TextButton.icon(onPressed: _disabled ? null : _undo,
              icon: const Icon(Icons.undo), label: const Text('Undo JSON change'))),
          const SizedBox(height: 2),
        ]),
      if (widget.mode != StudioMode.pyq) ...[
        SectionCard(icon: Icons.favorite_border, title: 'Support page image', children: [
          Row(spacing: 8, children: [
            _thumbnail(draft.supportPath, 'Support page'),
            Expanded(child: Text(draft.supportPath == null ? 'Optional' : 'Image attached',
              style: materialListTitleStyle(context))),
            IconButton(tooltip: 'Paste support image', onPressed: _disabled ? null : () => _paste(support: true),
              icon: const Icon(Icons.content_paste)),
            IconButton(tooltip: draft.supportPath == null ? 'Add support page' : 'Change support page',
              onPressed: _disabled ? null : () => _pick(support: true), icon: const Icon(Icons.upload_outlined)),
            if (draft.supportPath != null) IconButton(tooltip: 'Remove support page', onPressed: _disabled ? null : () {
              draft.supportPath = null; _changed();
            }, icon: const Icon(Icons.close)),
          ]),
        ]),
        if (!_detecting && (unassigned > 0 || _placed.isNotEmpty))
        SectionCard(icon: Icons.auto_awesome_outlined, title: 'Auto-place figures', children: [
          if (_placed.isNotEmpty) ...[
            Text('${_placed.length} figures matched', style: theme.textTheme.bodySmall),
            for (final item in _placed) ListTile(contentPadding: EdgeInsets.zero,
              leading: _thumbnail(resolveStudioFigure(item['filename'], draft.images), item['filename'].toString()),
              title: Text(item['filename'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: materialListTitleStyle(context)),
              subtitle: Text(item['sectionHeading']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
          OutlinedButton.icon(onPressed: _disabled || unassigned == 0 ? null : _autoPlace,
            icon: const Icon(Icons.auto_awesome), label: const Text('Sync into JSON')),
        ]),
      ],
    ]);
    return widget.embedded ? panel : PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Figures & Diagrams')),
        body: ListView(padding: const EdgeInsets.all(12), children: [panel]),
      ),
    );
  }
}

List<StudioFigure> _detectFigures(({String json, StudioMode mode}) input) =>
    detectStudioFigures(input.json, input.mode);

String _attachFigure(({String json, List<Object> path, String field, String source}) input) {
  final root = jsonDecode(input.json);
  dynamic node = root;
  for (final key in input.path) { node = node[key]; }
  if (node is! Map) throw const FormatException('Figure no longer exists.');
  node[input.field] = input.source;
  return const JsonEncoder.withIndent('  ').convert(root);
}
