import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import '../models/studio_models.dart';
import '../services/studio_share.dart';

class StudioFigure {
  const StudioFigure(this.path, this.field, this.caption, this.source, this.section, {this.embedded = false});
  final List<Object> path;
  final String field, caption, section;
  /// Written inside Markdown notes: it can be previewed here but not replaced.
  final bool embedded;
  final dynamic source;
  String get key => jsonEncode(path);
}

List<StudioFigure> detectStudioFigures(String json, StudioMode mode) {
  try {
    final root = jsonDecode(json);
    final result = <StudioFigure>[];
    void walk(dynamic value, List<Object> path, String section) {
      if (path.length > 64 || result.length >= 500) return;
      if (value is Map) {
        final heading = (value['heading'] ?? value['title'] ?? '').toString().trim();
        final nextSection = heading.isEmpty ? section : heading;
        if (value['type'] == 'image') {
          result.add(StudioFigure(path, 'src', (value['caption'] ?? 'Figure ${result.length + 1}').toString(),
            value['src'], nextSection));
        } else if (mode == StudioMode.pyq && (value.containsKey('image') || value.containsKey('figure'))) {
          final field = value.containsKey('image') ? 'image' : 'figure';
          final question = (value['text'] ?? value['question'] ?? 'Question figure').toString();
          result.add(StudioFigure(path, field, (value['caption'] ?? question).toString(),
            value[field], 'Question ${value['number'] ?? result.length + 1}'));
        }
        for (final e in value.entries) { walk(e.value, [...path, e.key as Object], nextSection); }
      } else if (value is List) {
        for (var i = 0; i < value.length; i++) { walk(value[i], [...path, i], section); }
      }
    }
    walk(root, [], '');
    return result;
  } catch (_) { return isStudioMarkdown(json) ? detectMarkdownFigures(json) : []; }
}

/// Diagrams written inside Markdown notes: ~~~svg blocks, standalone <svg> and ![](data:image/...).
List<StudioFigure> detectMarkdownFigures(String markdown) {
  final result = <StudioFigure>[];
  final lines = const LineSplitter().convert(markdown);
  final fence = RegExp(r'^\s*(~~~|```)\s*([A-Za-z0-9_+-]*)\s*(.*)$');
  final image = RegExp(r'!\[([^\]]*)\]\((data:image/[^)\s]+)\)');
  var section = '';
  void add(String caption, String source) {
    if (result.length < 500) result.add(StudioFigure(['markdown', result.length], 'src',
      caption.trim().isEmpty ? 'Figure ${result.length + 1}' : caption.trim(), source, section, embedded: true));
  }
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final open = fence.firstMatch(line);
    if (open != null) {
      final marker = open.group(1)!;
      final body = <String>[];
      while (++i < lines.length && lines[i].trim() != marker) { body.add(lines[i]); }
      if (open.group(2)!.toLowerCase() == 'svg' && body.join('\n').trim().startsWith('<svg')) {
        add(open.group(3)!, body.join('\n').trim());
      }
      continue;
    }
    final heading = RegExp(r'^#{1,6}\s+(.*?)\s*#*\s*$').firstMatch(line);
    if (heading != null) { section = heading.group(1)!; continue; }
    if (line.trimLeft().startsWith('<svg')) {
      final body = [line];
      while (!body.last.contains('</svg>') && ++i < lines.length) { body.add(lines[i]); }
      add('', body.join('\n').trim());
      continue;
    }
    for (final m in image.allMatches(line)) { add(m.group(1)!, m.group(2)!); }
  }
  return result;
}

String? resolveStudioFigure(dynamic raw, Map<String, String> images) {
  if (raw is! String || raw.trim().isEmpty) return null;
  final source = raw.trim();
  if (source.startsWith('<svg') || source.startsWith('data:image/')) return source;
  final direct = images[source];
  if (direct != null) return direct;
  final name = source.toLowerCase();
  final stem = p.basenameWithoutExtension(name);
  for (final e in images.entries) {
    if (e.key.toLowerCase() == name || p.basenameWithoutExtension(e.key.toLowerCase()) == stem) return e.value;
  }
  return null;
}

typedef _DecodedFigure = ({Uint8List? bytes, String? svg});

/// Session-local LRU for data URLs. Keeps byte identity stable for Flutter's
/// raster image cache when a lazy list disposes and recreates thumbnail rows.
class StudioThumbnailCache {
  final _entries = <String, _DecodedFigure>{};
  int _weight = 0;
  static const _budget = 12 * 1024 * 1024;
  int _cost(String source, _DecodedFigure value) =>
      source.length * 2 + (value.bytes?.length ?? 0) + (value.svg?.length ?? 0) * 2;
  _DecodedFigure decode(String source) {
    final cached = _entries.remove(source);
    if (cached != null) {
      _entries[source] = cached;
      return cached;
    }
    _DecodedFigure value = (bytes: null, svg: null);
    try {
      final data = UriData.parse(source);
      value = data.mimeType == 'image/svg+xml'
          ? (bytes: null, svg: utf8.decode(data.contentAsBytes()))
          : (bytes: data.contentAsBytes(), svg: null);
    } catch (_) {}
    final cost = _cost(source, value);
    if (cost <= _budget) {
      while (_entries.isNotEmpty && (_entries.length >= 48 || _weight + cost > _budget)) {
        final key = _entries.keys.first;
        _weight -= _cost(key, _entries.remove(key)!);
      }
      _entries[source] = value;
      _weight += cost;
    }
    return value;
  }
}

class StudioFigureThumbnail extends StatelessWidget {
  const StudioFigureThumbnail({super.key, required this.source, required this.title, this.size = 46, this.cache});
  final String? source;
  final String title;
  final double size;
  final StudioThumbnailCache? cache;
  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size,
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6), clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: source == null ? null : () => showStudioFigurePreview(context, source!, title),
        child: RepaintBoundary(child: _StudioImage(source: source, thumbnail: true, cache: cache)),
      ),
    ));
}

void showStudioFigurePreview(BuildContext context, String source, String title) {
  showDialog<void>(context: context, builder: (ctx) => Dialog(
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640, maxHeight: 640),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx))),
        Flexible(child: InteractiveViewer(maxScale: 5, child: _StudioImage(source: source, thumbnail: false))),
        const SizedBox(height: 12),
      ]),
    ),
  ));
}

class _StudioImage extends StatefulWidget {
  const _StudioImage({required this.source, required this.thumbnail, this.cache});
  final StudioThumbnailCache? cache;
  final String? source;
  final bool thumbnail;
  @override
  State<_StudioImage> createState() => _StudioImageState();
}
class _StudioImageState extends State<_StudioImage> {
  Uint8List? _bytes;
  String? _svg;
  @override
  void initState() { super.initState(); _decode(); }
  @override
  void didUpdateWidget(covariant _StudioImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) _decode();
  }
  void _decode() {
    _bytes = null; _svg = null;
    final source = widget.source;
    if (source == null) return;
    if (source.startsWith('<svg')) { _svg = source; return; }
    if (!source.startsWith('data:image/')) return;
    final decoded = (widget.cache ?? StudioThumbnailCache()).decode(source);
    _svg = decoded.svg;
    _bytes = decoded.bytes;
  }
  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    const fit = BoxFit.contain;
    const missing = Icon(Icons.broken_image_outlined);
    if (source == null) return const Icon(Icons.image_outlined);
    if (_svg != null) return SvgPicture.string(_svg!, fit: fit, placeholderBuilder: (_) => const Icon(Icons.image_outlined));
    if (_bytes != null) return Image.memory(_bytes!, fit: fit,
      cacheWidth: widget.thumbnail ? 120 : null, errorBuilder: (_, __, ___) => missing);
    if (source.startsWith('data:')) return missing;
    final file = File(source);
    return p.extension(source).toLowerCase() == '.svg'
      ? SvgPicture.file(file, fit: fit, placeholderBuilder: (_) => const Icon(Icons.image_outlined))
      : Image.file(file, fit: fit, cacheWidth: widget.thumbnail ? 120 : null,
          errorBuilder: (_, __, ___) => missing);
  }
}
