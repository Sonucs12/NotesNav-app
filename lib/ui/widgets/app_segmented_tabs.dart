import 'package:flutter/material.dart';
import 'ui_spacing.dart';

class AppTabItem<T> {
  const AppTabItem({
    required this.value,
    required this.label,
    this.activeColor,
    this.count,
  });

  final T value;
  final String label;
  final Color? activeColor;
  final int? count;
}

/// Shared segmented control matching the native Theme selector.
/// When labels overflow, only the segments scroll: the outside outline
/// stays fixed and clips the content at its rounded ends.
class AppSegmentedTabs<T> extends StatelessWidget {
  const AppSegmentedTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.compact = false,
    this.fitWidth = false,
    this.revealSelected = false,
  });

  final List<AppTabItem<T>> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool compact;
  /// Keep every segment visible; used for result filters with counts.
  final bool fitWidth;
  final bool revealSelected;

  double _segmentWidth(BuildContext context, AppTabItem<T> item, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: item.label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final count = item.count;
    double badgeWidth = 0;
    if (count != null) {
      final badge = TextPainter(
        text: TextSpan(text: '$count', style: style?.copyWith(fontSize: 11)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      badgeWidth = (badge.width + 8).clamp(20.0, double.infinity).toDouble() + 6;
      badge.dispose();
    }
    final width = (painter.width.ceilToDouble() + badgeWidth + 32).clamp(64.0, double.infinity).toDouble();
    painter.dispose();
    return width;
  }

  Widget _label(BuildContext context, AppTabItem<T> item, {TextStyle? style}) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        Text(item.label, maxLines: 1, softWrap: false, style: style),
        if (item.count != null)
          Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                '${item.count}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onPrimary, fontSize: 11,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textStyle = theme.textTheme.labelLarge;
    Color? activeColor;
    for (final item in items) {
      if (item.value == selected) activeColor = item.activeColor;
    }
    final selectedColor = activeColor;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (fitWidth && constraints.hasBoundedWidth) {
          return _fitSegments(context);
        }
        final widths = [
          for (final item in items) _segmentWidth(context, item, textStyle),
        ];
        final widest = widths.reduce((a, b) => a > b ? a : b);
        // Use the actual native widget whenever it fits, rather than
        // approximating the appearance of the Settings theme selector.
        if (!constraints.hasBoundedWidth ||
            widest * items.length <= constraints.maxWidth - 2) {
          return SegmentedButton<T>(
            segments: [
              for (final item in items)
                ButtonSegment<T>(value: item.value, label: _label(context, item)),
            ],
            selected: {selected},
            showSelectedIcon: false,
            expandedInsets: constraints.hasBoundedWidth ? EdgeInsets.zero : null,
            style: !compact && selectedColor == null ? null : ButtonStyle(
              minimumSize: compact ? const WidgetStatePropertyAll(Size(0, 36)) : null,
              visualDensity: compact ? const VisualDensity(vertical: -1) : null,
              backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => states.contains(WidgetState.selected) ? selectedColor : null,
              ),
              foregroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => selectedColor != null && states.contains(WidgetState.selected) ? Colors.white : null,
              ),
            ),
            onSelectionChanged: (values) {
              if (values.isNotEmpty && values.first != selected) onChanged(values.first);
            },
          );
        }

        // The outline belongs to the viewport, not the scrolling row.
        // No extra background, inset pills or reduced label font.
        final total = widths.fold<double>(0, (sum, width) => sum + width) +
            items.length - 1;
        final extra = ((constraints.maxWidth - total) / items.length)
            .clamp(0.0, double.infinity).toDouble();
        final selectedIndex = items.indexWhere((item) => item.value == selected);
        final start = selectedIndex < 0 ? 0.0 : widths.take(selectedIndex)
          .fold<double>(0, (sum, width) => sum + width + extra + 1);
        final end = selectedIndex < 0 ? 0.0 : start + widths[selectedIndex] + extra;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: UiSpacing.controlBorder(colors)),
            ),
            child: ClipPath(
              clipper: const ShapeBorderClipper(shape: StadiumBorder()),
              child: Material(
                type: MaterialType.transparency,
                child: _SegmentScroll(reveal: revealSelected, start: start, end: end,
                  viewportWidth: constraints.maxWidth,
                  child: IntrinsicHeight(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i != 0)
                            SizedBox(width: UiSpacing.controlBorderWidth, child: ColoredBox(color: UiSpacing.controlBorder(colors).color)),
                          SizedBox(
                            width: widths[i] + extra,
                            child: Semantics(
                              button: true,
                              selected: items[i].value == selected,
                              child: Ink(
                                color: items[i].value == selected
                                    ? items[i].activeColor ?? colors.secondaryContainer
                                    : Colors.transparent,
                                child: InkWell(
                                  onTap: () { if (items[i].value != selected) onChanged(items[i].value); },
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(minHeight: compact ? 36 : 40),
                                    child: Center(
                                      child: Padding(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: 12, vertical: compact ? 6 : 8,
                                        ),
                                        child: _label(context, items[i],
                                          style: textStyle?.copyWith(
                                            color: items[i].value == selected
                                                ? items[i].activeColor != null
                                                    ? Colors.white
                                                    : colors.onSecondaryContainer
                                                : colors.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
  Widget _fitSegments(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(shape: StadiumBorder(side: UiSpacing.controlBorder(colors))),
      child: ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: Material(type: MaterialType.transparency,
          child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) SizedBox(width: UiSpacing.controlBorderWidth, child: ColoredBox(color: UiSpacing.controlBorder(colors).color)),
                Expanded(child: Semantics(button: true, selected: items[i].value == selected,
                  child: Ink(color: items[i].value == selected
                    ? items[i].activeColor ?? colors.secondaryContainer : Colors.transparent,
                    child: InkWell(
                      onTap: () { if (items[i].value != selected) onChanged(items[i].value); },
                      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, spacing: 2,
                            children: [
                              Text(items[i].label, textAlign: TextAlign.center,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: items[i].value == selected
                                    ? items[i].activeColor != null ? Colors.white : colors.onSecondaryContainer
                                    : colors.onSurface)),
                              if (items[i].count != null)
                                Text('${items[i].count}', textAlign: TextAlign.center,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: items[i].value == selected
                                      ? items[i].activeColor != null ? Colors.white : colors.onSecondaryContainer
                                      : colors.onSurfaceVariant)),
                            ]),
                        ),
                      ),
                    ),
                  ),
                )),
              ],
            ],
          )),
        ),
      ),
    );
  }

}

class _SegmentScroll extends StatefulWidget {
  const _SegmentScroll({required this.reveal, required this.start,
    required this.end, required this.viewportWidth, required this.child});
  final bool reveal;
  final double start, end, viewportWidth;
  final Widget child;
  @override
  State<_SegmentScroll> createState() => _SegmentScrollState();
}
class _SegmentScrollState extends State<_SegmentScroll> {
  final _controller = ScrollController();
  @override
  void initState() { super.initState(); _reveal(); }
  @override
  void didUpdateWidget(covariant _SegmentScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.start != widget.start || oldWidget.end != widget.end ||
        oldWidget.viewportWidth != widget.viewportWidth || oldWidget.reveal != widget.reveal) _reveal();
  }
  void _reveal() {
    if (!widget.reveal) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || !_controller.position.hasContentDimensions) return;
      final pos = _controller.position;
      final offset = pos.pixels;
      final target = (widget.start < offset ? widget.start :
        widget.end > offset + pos.viewportDimension ? widget.end - pos.viewportDimension : offset)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent).toDouble();
      if ((target - offset).abs() < 1) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.jumpTo(target);
      } else {
        _controller.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }
  @override
  void dispose() { _controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: _controller, scrollDirection: Axis.horizontal, primary: false, child: widget.child);
}
