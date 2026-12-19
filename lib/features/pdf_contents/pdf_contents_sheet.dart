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

class _PdfContentsSheetState extends State<PdfContentsSheet> {
  final _collapsed = <int>{};
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<PdfContentsState>(
    valueListenable: widget.controller.state,
    builder: (context, state, _) {
      final entries = state.entries;
      final visible = <int>[];
      int? hiddenDepth;
      for (var i = 0; i < entries.length; i++) {
        final depth = entries[i].depth;
        if (hiddenDepth != null && depth > hiddenDepth) continue;
        hiddenDepth = null;
        visible.add(i);
        if (_collapsed.contains(i)) hiddenDepth = depth;
      }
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
        itemBuilder: (context, index) {
          if (index == 0) return Column(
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
          final i = visible[index-1], item = entries[i];
          final hasChildren = i+1 < entries.length && entries[i+1].depth > item.depth;
          final collapsed = _collapsed.contains(i);
          return Padding(
            padding: EdgeInsets.only(left: (item.depth.clamp(0, 5) * 8).toDouble()),
            child: ListTile(
              dense: true, minTileHeight: 44,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: Text(item.title, style: listRowTitleStyle(context,
                fontWeight: item.depth == 0 ? FontWeight.w700
                  : item.depth == 1 ? FontWeight.w600 : FontWeight.w500,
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
                      onPressed: () => setState(() {
                        if (!_collapsed.add(i)) _collapsed.remove(i);
                      }),
                    )
                  else const SizedBox(width: 36),
                ],
              ),
              onTap: () => Navigator.pop(context, item),
            ),
          );
        },
      );
    },
  );
}
