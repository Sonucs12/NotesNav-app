import 'package:flutter/material.dart';

/// Local, theme-aware artwork for both search states.
class WebSearchIllustration extends StatelessWidget {
  const WebSearchIllustration({super.key, this.empty = false, this.animate = false});
  final bool empty, animate;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final art = RepaintBoundary(child: SizedBox(width: 220, height: 158, child: Stack(
      alignment: Alignment.center, children: [
        Container(width: 142, height: 142, decoration: BoxDecoration(
          shape: BoxShape.circle, color: colors.primaryContainer.withValues(alpha: .48))),
        Positioned(left: 18, top: 16, child: Transform.rotate(angle: -.10,
          child: Container(width: 132, height: 102, decoration: BoxDecoration(
            color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant)),
            child: Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(10,8,10,5),
                child: Row(spacing: 4, children: [
                  for (var i = 0; i < 3; i++) Container(width: 5, height: 5,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: colors.outline)),
                  Expanded(child: Container(height: 10, decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4), color: colors.surfaceContainerHighest))),
                ])),
              Expanded(child: Icon(Icons.language_rounded, size: 54, color: colors.primary)),
              const SizedBox(height: 8),
            ])))),
        Positioned(right: 12, top: 32, child: Transform.rotate(angle: .12,
          child: Container(width: 76, height: 94, decoration: BoxDecoration(
            color: colors.surfaceContainerHigh, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 6, children: [
              Icon(empty ? Icons.description_outlined : Icons.picture_as_pdf_outlined,
                size: 32, color: empty ? colors.outline : colors.error),
              Container(width: 40, height: 4, decoration: BoxDecoration(
                color: colors.outlineVariant, borderRadius: BorderRadius.circular(3))),
              Container(width: 28, height: 4, decoration: BoxDecoration(
                color: colors.outlineVariant, borderRadius: BorderRadius.circular(3))),
            ])))),
        Positioned(bottom: 3, left: 78, child: Container(width: 66, height: 66,
          decoration: BoxDecoration(color: colors.primaryContainer, shape: BoxShape.circle,
            border: Border.all(color: colors.surface, width: 3)),
          child: Icon(empty ? Icons.search_off_rounded : Icons.search_rounded,
            size: 35, color: colors.onPrimaryContainer))),
      ],
    )));
    final content = Column(mainAxisSize: MainAxisSize.min, children: [
      art, const SizedBox(height: 16),
      Text(empty ? 'No matching resources found.' : 'Explore the educational web',
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
      if (!empty) ...[
        const SizedBox(height: 8),
        Text('Find PDFs, books, notes, syllabi and PYQs from supported websites.',
          textAlign: TextAlign.center, style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
      ],
    ]);
    final animated = !animate || MediaQuery.disableAnimationsOf(context) ? content :
      TweenAnimationBuilder<double>(tween: Tween(begin: 0,end: 1),
        duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic,
        child: RepaintBoundary(child: content),
        builder: (_, value, child) => Opacity(opacity: value,
          child: Transform.translate(offset: Offset(0, 12 * (1-value)), child: child)));
    final layout = Padding(padding: const EdgeInsets.all(20), child: Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: animated)));
    return empty ? Center(child: SingleChildScrollView(child: layout)) : layout;
  }
}
