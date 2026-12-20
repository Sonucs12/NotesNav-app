import 'package:flutter/material.dart';

import 'ui_spacing.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.trailing,
    this.onHeaderTap,
    this.fullWidthRows = false,
    this.childSpacing = UiSpacing.cardGap,
  });

  final IconData icon;
  final String title;
  final Widget? trailing;
  /// Optional full-header tap target without a row-wide hover or ripple.
  final VoidCallback? onHeaderTap;
  final bool fullWidthRows;
  final double childSpacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final header = Padding(
      padding: EdgeInsets.symmetric(horizontal: fullWidthRows ? UiSpacing.rowOuter + UiSpacing.rowInner : UiSpacing.rowOuter),
      child: Row(
        spacing: 8,
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          Expanded(child: Text(title,
            maxLines: trailing == null ? null : 1,
            overflow: trailing == null ? null : TextOverflow.ellipsis,
            textAlign: TextAlign.start,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
          )),
          if (trailing != null) trailing!,
        ],
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: fullWidthRows ? const EdgeInsets.only(top: 12) : UiSpacing.card,
        child: Column(
          mainAxisSize: fullWidthRows ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: childSpacing,
          children: [
            if (onHeaderTap == null) header
            else GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onHeaderTap,
              child: header,
            ),
            for (final child in children)
              if (child is SectionCardRows)
                child
              else
                Padding(padding: EdgeInsets.symmetric(horizontal: fullWidthRows ? UiSpacing.rowOuter + UiSpacing.rowInner : UiSpacing.rowOuter), child: child),
          ],
        ),
      ),
    );
  }
}

/// Rows use eight pixels of the card's outer space for their rounded hover
/// background and eight pixels inside the row, retaining the 16px text inset.
class SectionCardRows extends StatelessWidget {
  const SectionCardRows({super.key, required this.children, this.dividers = false, this.topPadding = 0, this.rowGap = 0});

  final List<Widget> children;
  final bool dividers;
  final double topPadding;
  final double rowGap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (topPadding > 0) SizedBox(height: topPadding),
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0 && rowGap > 0) SizedBox(height: rowGap),
        if (dividers && i > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowOuter),
            child: Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
          ),
        children[i],
      ],
    ],
  );
}

/// Reuse the card header and let the page viewport create rows on demand.
class SliverSectionRows extends StatelessWidget {
  const SliverSectionRows({super.key, required this.header, required this.itemCount,
    required this.itemBuilder, this.empty});
  final Widget header;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Widget? empty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedSliver(
      decoration: ShapeDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
        shape: theme.cardTheme.shape ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      sliver: SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(child: header),
        SliverPadding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          sliver: empty != null ? SliverToBoxAdapter(child: empty) : SliverList.builder(
            itemCount: itemCount,
            itemBuilder: (context, index) => Material(type: MaterialType.transparency,
              child: itemBuilder(context, index)),
          )),
      ]),
    );
  }
}
