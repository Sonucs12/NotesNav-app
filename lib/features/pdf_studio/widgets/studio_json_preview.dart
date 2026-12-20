import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../ui/widgets/app_scrollbar.dart';

/// Large documents use a virtualized read-only viewport. The raw JSON is kept
/// intact; the toolbar can open the block editor or full native text editor.
class StudioJsonPreview extends StatefulWidget {
  const StudioJsonPreview({super.key, required this.value});
  final String value;
  @override
  State<StudioJsonPreview> createState() => _StudioJsonPreviewState();
}

class _StudioJsonPreviewState extends State<StudioJsonPreview> {
  final _scroll = ScrollController();
  late Future<List<String>> _lines = compute(studioPreviewLines, widget.value);
  @override
  void didUpdateWidget(covariant StudioJsonPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _lines = compute(studioPreviewLines, widget.value);
  }
  @override
  void dispose() { _scroll.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: FutureBuilder<List<String>>(
    future: _lines,
    builder: (context, snapshot) {
      final lines = snapshot.data;
      if (lines == null) return const Center(child: Text('Preparing JSON preview…'));
      return AppScrollbar(controller: _scroll,
        child: ListView.builder(
          controller: _scroll, primary: false,
          padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
          itemExtent: 19 * MediaQuery.textScalerOf(context).scale(1),
          itemCount: lines.length,
          itemBuilder: (context, index) => Text(lines[index],
            maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.4)),
        ));
    },
  ));
}

/// A huge inline SVG/base64 string should never become a huge layout object.
List<String> studioPreviewLines(String value) {
  final lines = <String>[];
  int start = 0;
  while (true) {
    final newline = value.indexOf('\n', start);
    final end = newline < 0 ? value.length : newline;
    lines.add(end - start > 500 ? '${value.substring(start, start + 500)}…' : value.substring(start, end));
    if (newline < 0) return lines;
    start = newline + 1;
  }
}
