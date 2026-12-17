import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/utils/file_size.dart';
import '../../../ui/widgets/list_row_style.dart';
import '../models/studio_models.dart';
import '../services/pdf_engine_bridge.dart';
import '../screens/generated_pdfs_screen.dart';

String studioReadyLabel(String raw) {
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
    required this.hasJson, required this.valid, required this.invalid, required this.onGenerate});
  final StudioPdf? output;
  final bool stale, busy, generating, hasJson, valid, invalid;
  final ValueNotifier<EngineProgress?> progress;
  final VoidCallback onGenerate;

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
                LinearProgressIndicator(value: value?.fraction, borderRadius: BorderRadius.circular(6)),
              ]),
            )
          else if (pdf != null && !stale) ...[
            Row(spacing: 10, children: [
              const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 26),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 2, children: [
                Text(pdf.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: materialListTitleStyle(context)),
                Text('PDF ready · ${formatFileSize(pdf.size)} · ${pdf.pages} pages',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
              ])),
            ]),
            Row(spacing: 6, children: [
              Expanded(child: OutlinedButton(
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                onPressed: busy ? null : () => previewStudioPdf(context, pdf), child: const Text('Preview'))),
              Expanded(flex: 2, child: FilledButton(
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                onPressed: busy ? null : () => exportStudioPdf(context, pdf),
                child: const FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, spacing: 4,
                  children: [Icon(Icons.download_outlined, size: 18), Text('Download')])))),
              IconButton.outlined(tooltip: 'Share', onPressed: busy ? null : () => shareStudioPdf(context, pdf),
                icon: const Icon(Icons.share_outlined, size: 20), padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40)),
              IconButton.outlined(tooltip: 'PDF information', onPressed: busy ? null : () => showStudioPdfInfo(context, pdf),
                icon: const Icon(Icons.more_vert, size: 20), padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 40, height: 40)),
            ]),
          ] else
            Text(!hasJson ? 'Paste your JSON to continue.' : invalid ? 'Fix the errors above, then generate.'
              : stale ? 'Content changed. Regenerate your PDF.' : valid ? 'Everything looks good. Generate your PDF.'
              : 'Validate your JSON before generating.',
              style: theme.textTheme.bodyMedium),
          if (busy && !generating) const LinearProgressIndicator(),
          if (generating || pdf == null || stale)
            FilledButton(onPressed: busy || !hasJson || !valid ? null : onGenerate,
              child: generating ? const Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                Text('Generating'),
              ]) : Text(pdf == null ? 'Generate PDF' : 'Regenerate PDF')),
        ],
      )),
    );
  }
}
