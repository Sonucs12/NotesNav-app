import 'package:flutter/material.dart';

class AppTabItem<T> {
  const AppTabItem({
    required this.value,
    required this.label,
    this.activeColor,
  });

  final T value;
  final String label;
  final Color? activeColor;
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
  });

  final List<AppTabItem<T>> items;
  final T selected;
  final ValueChanged<T> onChanged;

  double _segmentWidth(BuildContext context, String label, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = (painter.width.ceilToDouble() + 24).clamp(64.0, double.infinity).toDouble();
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textStyle = theme.textTheme.labelLarge;
    final widths = [
      for (final item in items) _segmentWidth(context, item.label, textStyle),
    ];
    final widest = widths.reduce((a, b) => a > b ? a : b);
    Color? activeColor;
    for (final item in items) {
      if (item.value == selected) activeColor = item.activeColor;
    }
    final selectedColor = activeColor;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Use the actual native widget whenever it fits, rather than
        // approximating the appearance of the Settings theme selector.
        if (!constraints.hasBoundedWidth ||
            widest * items.length <= constraints.maxWidth - 2) {
          return SegmentedButton<T>(
            segments: [
              for (final item in items)
                ButtonSegment<T>(value: item.value, label: Text(item.label)),
            ],
            selected: {selected},
            showSelectedIcon: false,
            expandedInsets: constraints.hasBoundedWidth ? EdgeInsets.zero : null,
            style: selectedColor == null ? null : ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => states.contains(WidgetState.selected) ? selectedColor : null,
              ),
              foregroundColor: WidgetStateProperty.resolveWith<Color?>(
                (states) => states.contains(WidgetState.selected) ? Colors.white : null,
              ),
            ),
            onSelectionChanged: (values) {
              if (values.isNotEmpty) onChanged(values.first);
            },
          );
        }

        // The outline belongs to the viewport, not the scrolling row.
        // No extra background, inset pills or reduced label font.
        final total = widths.fold<double>(0, (sum, width) => sum + width) +
            items.length - 1;
        final extra = ((constraints.maxWidth - total) / items.length)
            .clamp(0.0, double.infinity).toDouble();
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: colors.outline)),
            ),
            child: ClipPath(
              clipper: const ShapeBorderClipper(shape: StadiumBorder()),
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  primary: false,
                  child: IntrinsicHeight(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i != 0)
                            SizedBox(width: 1, child: ColoredBox(color: colors.outline)),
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
                                  onTap: () => onChanged(items[i].value),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 40),
                                    child: Center(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8,
                                        ),
                                        child: Text(
                                          items[i].label,
                                          maxLines: 1,
                                          softWrap: false,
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
}
