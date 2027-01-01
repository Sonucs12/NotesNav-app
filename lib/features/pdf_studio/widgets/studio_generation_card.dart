import '../services/studio_share.dart';
import '../../../ui/widgets/app_icons.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../../../ui/widgets/app_progress.dart';
import '../../../ui/widgets/app_circle_action_button.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../screens/generated_pdfs_screen.dart';

String studioReadyLabel(String raw) {
  if (isStudioMarkdown(raw)) return 'Ready: Markdown validated';
  try {
    final root = jsonDecode(raw);
    if (root is! Map) return 'Ready: JSON validated';
    final counts = <String, int>{};
    void add(String key, [int value = 1]) => counts[key] = (counts[key] ?? 0) + value;
    void walk(dynamic node, int depth) {
      if (depth > 64) return;
      if (node is Map) {
        for (final key in ['sections', 'blocks', 'questions']) {
          if (node[key] is List) add(key, (node[key] as List).length);
        }
        final type = node['type'];
        if (const {
          'image', 'mermaid', 'circuit', 'er', 'automaton', 'tree', 'hierarchy',
          'graph', 'knapsack', 'mergesort', 'binarysearch', 'quicksort',
          'heapsort', 'bubblesort', 'selectionsort', 'insertionsort',
          'stack', 'queue', 'linkedlist', 'infixpostfix', 'postfixeval',
          'hashing', 'avltree',
        }.contains(type)) add('images');
        if (node['mcqs'] is List) add('MCQs', (node['mcqs'] as List).length);
        if (type == 'table') add('tables');
        if (type == 'mcq') {
          final items = node['items'] ?? node['questions'];
          add('MCQs', items is List ? items.length : 1);
        }
        if (type != 'image' && (node['image'] is String || node['figure'] is String)) add('images');
        for (final value in node.values) { walk(value, depth + 1); }
      } else if (node is List) {
        for (final value in node) { walk(value, depth + 1); }
      }
    }
    walk(root, 0);
    final parts = [for (final key in ['sections', 'blocks', 'MCQs', 'tables', 'images', 'questions'])
      if ((counts[key] ?? 0) > 0) '${counts[key]} $key'];
    return parts.isEmpty ? 'Ready: JSON validated' : 'Ready: ${parts.join(', ')}';
  } catch (_) { return 'Ready: JSON validated'; }
}

class StudioGenerationCard extends StatelessWidget {
  const StudioGenerationCard({super.key, required this.output, required this.stale,
    required this.busy, required this.generating, required this.progress,
    required this.hasJson, required this.valid, required this.invalid, required this.onGenerate, this.onPreview,
    this.canRegenerate = false});
  final StudioPdf? output;
  final bool stale, busy, generating, hasJson, valid, invalid;
  /// True for a PDF loaded from Saved PDFs: it can be rebuilt without editing the JSON.
  final bool canRegenerate;
  final ValueNotifier<EngineProgress?> progress;
  final VoidCallback onGenerate;
  final ValueChanged<StudioPdf>? onPreview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pdf = output;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(12), child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10, children: [
          if (generating)
            ValueListenableBuilder<EngineProgress?>(valueListenable: progress,
              builder: (context, value, _) => Column(spacing: 6, children: [
                Row(spacing: 8, children: [
                  Expanded(child: Text(value?.step ?? 'Preparing document...',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge)),
                  Text('${((value?.fraction ?? 0) * 100).round()}%', style: theme.textTheme.labelLarge),
                ]),
                AppLinearProgress(value: value?.fraction ?? 0),
              ]),
            )
          else if (pdf != null)
            Row(spacing: 10, children: [
              Icon(Icons.check_circle_outline, color: stale ? colors.tertiary : const Color(0xFF10B981), size: 26),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(pdf.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
                Text(stale ? 'Content modified · Click Regenerate'
                    : 'PDF ready · ${formatFileSize(pdf.size)} · ${pdf.pages} pages',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
              ])),
            ])
          else
            Text(!hasJson ? 'Paste your document to continue.' : invalid ? 'Fix the errors above, then generate.'
              : valid ? 'Everything looks good. Generate your PDF.' : 'Validate your document before generating.',
              style: theme.textTheme.bodyMedium),
          if (pdf == null)
            FilledButton(onPressed: busy || !hasJson || !valid ? null : onGenerate,
              child: generating ? const Text('Generating') : const Text('Generate PDF'))
          else
            LayoutBuilder(builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(constraints: BoxConstraints(minWidth: box.maxWidth),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, spacing: 12, children: [
                  Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    if (stale || generating)
                      FilledButton(onPressed: busy || !hasJson || !valid ? null : onGenerate,
                        child: Text(generating ? 'Regenerating' : 'Regenerate'))
                    else ...[
                      OutlinedButton(onPressed: busy ? null : () {
                        if (onPreview != null) { onPreview!(pdf); } else { previewStudioPdf(context, pdf); }
                      }, child: const Text('Preview')),
                      if (canRegenerate)
                        FilledButton(onPressed: busy || !hasJson || !valid ? null : onGenerate,
                          child: const Text('Regenerate')),
                    ],
                  ]),
                  Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
                    AppCircleActionButton(tooltip: 'Download', icon: AppIcons.download,
                      filled: !stale && !canRegenerate, onPressed: busy ? null : () => exportStudioPdf(context, pdf)),
                    AppCircleActionButton(tooltip: 'Share', icon: Icons.share_outlined,
                      onPressed: busy ? null : () => shareStudioPdf(context, pdf)),
                    AppCircleActionButton(tooltip: 'PDF information', icon: Icons.more_vert,
                      onPressed: busy ? null : () => showStudioPdfInfo(context, pdf)),
                  ]),
                ])))),
        ],
      )),
    );
  }
}
