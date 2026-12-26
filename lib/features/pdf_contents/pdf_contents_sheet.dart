import 'package:flutter/material.dart';

import '../../ui/widgets/app_bottom_sheet.dart';
import '../../ui/widgets/list_row_style.dart';
import 'pdf_contents_controller.dart';

Future<PdfContentsEntry?> showPdfContentsSheet(BuildContext context, PdfContentsController controller) =>
  showAppBottomSheet<PdfContentsEntry>(context: context,
    builder: (_) => PdfContentsSheet(controller: controller));

class PdfContentsSheet extends StatefulWidget {
  const PdfContentsSheet({super.key, required this.controller});
  final PdfContentsController controller;
  @override
  State<PdfContentsSheet> createState() => _PdfContentsSheetState();
}

class _PdfContentsSheetState extends State<PdfContentsSheet> with TickerProviderStateMixin {
  final _collapsed = <PdfContentsEntry>{};
  final _animations = <PdfContentsEntry, AnimationController>{};

  void _toggle(PdfContentsEntry item) {
    final closing = !_collapsed.contains(item);
    final animation = _animations.putIfAbsent(item, () {
      final controller = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 250), value: closing ? 1 : 0);
      controller.addStatusListener((status) {
        if (status == AnimationStatus.dismissed && mounted) setState(() {});
      });
      return controller;
    });
    setState(() {
      if (closing) {
        _collapsed.add(item);
      } else {
        _collapsed.remove(item);
      }
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      animation.value = closing ? 0 : 1;
    } else if (closing) {
      animation.reverse();
    } else {
      animation.forward();
    }
  }

  @override
  void dispose() {
    for (final animation in _animations.values) { animation.dispose(); }
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<PdfContentsState>(
    valueListenable: widget.controller.state,
    builder: (context, state, _) {
      // Three levels are listed (heading, sub-heading, topic); deeper outline levels are dropped.
      final entries = [for (final e in state.entries) if (e.depth <= 2) e];
      final visible = <({int index, List<AnimationController> animations, bool blocked})>[];
      final ancestors = <PdfContentsEntry>[];
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        while (ancestors.isNotEmpty && ancestors.last.depth >= entry.depth) {
          ancestors.removeLast();
        }
        final hidden = ancestors.any((parent) => _collapsed.contains(parent) &&
          (_animations[parent]?.isDismissed ?? true));
        if (!hidden) {
          visible.add((index: i,
            animations: [for (final parent in ancestors)
              if (_animations[parent] != null) _animations[parent]!],
            blocked: ancestors.any(_collapsed.contains)));
        }
        ancestors.add(entry);
      }
      final positions = <PdfContentsEntry, int>{
        for (var i = 0; i < visible.length; i++) entries[visible[i].index]: i + 1,
      };
      final theme = Theme.of(context);
      final status = state.running ? 'Finding headings… ${state.scanned}/${state.total} pages'
        : state.incomplete ? 'Some pages could not be fully analyzed.'
        : entries.isEmpty && state.finished
          ? (state.hasText ? 'No headings could be reliably detected.' : 'No selectable text found. Scanned PDFs require OCR.')
          : !state.original && entries.isNotEmpty ? 'Automatically detected headings' : null;
      return ListView.builder(
        shrinkWrap: true, primary: true,
        padding: const EdgeInsets.fromLTRB(16,0,16,16),
        itemCount: visible.length + 1,
        findChildIndexCallback: (key) {
          if (key == const ValueKey('toc-header')) return 0;
          if (key is ObjectKey) return positions[key.value];
          return null;
        },
        itemBuilder: (context, index) {
          if (index == 0) return Column(
            key: const ValueKey('toc-header'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetHeading(title: 'Table of Contents', icon: Icons.format_list_bulleted),
              if (status != null) Padding(padding: const EdgeInsets.only(top: 8, bottom: 6),
                child: Text(status, style: theme.listTileTheme.subtitleTextStyle ?? theme.textTheme.bodyMedium)),
              if (state.running) Padding(padding: const EdgeInsets.only(bottom: 6),
                child: LinearProgressIndicator(value: state.total > 0 ? state.scanned / state.total : null, minHeight: 3)),
              const SizedBox(height: 4),
            ],
          );
          final row = visible[index-1];
          final i = row.index, item = entries[i];
          final hasChildren = i+1 < entries.length && entries[i+1].depth > item.depth;
          final collapsed = _collapsed.contains(item);
          Widget tile = Padding(
            padding: EdgeInsets.only(left: (item.depth.clamp(0, 5) * 8).toDouble()),
            child: ListTile(
              dense: true, minTileHeight: 44,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(item.title, style: listRowTitleStyle(context,
                fontWeight: item.depth == 0 ? FontWeight.w700
                  : item.depth == 1 ? FontWeight.w500 : FontWeight.w400,
                letterSpacing: 0,
                color: item.depth == 0 ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurfaceVariant)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${item.page}', style: theme.textTheme.bodySmall),
                  const SizedBox(width: 8),
                  if (hasChildren)
                    IconButton(
                      tooltip: collapsed ? 'Expand heading' : 'Collapse heading',
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                        foregroundColor: theme.colorScheme.onSurfaceVariant,
                        minimumSize: const Size.square(36),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(collapsed ? Icons.expand_more : Icons.expand_less, size: 20),
                      onPressed: () => _toggle(item),
                    )
                  else const SizedBox(width: 36),
                ],
              ),
              onTap: () => Navigator.pop(context, item),
            ),
          );
          // Animate only descendants. The lazy list retains unrelated rows.
          if (row.animations.isNotEmpty) {
            tile = IgnorePointer(ignoring: row.blocked,
              child: ExcludeSemantics(excluding: row.blocked, child: tile));
            for (final animation in row.animations.reversed) {
              tile = SizeTransition(
                sizeFactor: animation.drive(CurveTween(curve: Curves.easeInOutCubic)),
                axisAlignment: -1, child: tile);
            }
          }
          return KeyedSubtree(key: ObjectKey(item), child: tile);
        },
      );
    },
  );
}
