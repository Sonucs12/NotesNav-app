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

/// Shared segmented tab bar that stretches tabs evenly when they fit, and
/// scrolls horizontally inside the container when they overflow.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final innerWidth =
              (constraints.maxWidth - 8).clamp(0.0, double.infinity);
          final minTabWidth = items.isEmpty ? 0.0 : innerWidth / items.length;

          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in items) ...[
                  Builder(
                    builder: (_) {
                      final isSelected = item.value == selected;
                      final bg = isSelected
                          ? (item.activeColor ?? colors.surface)
                          : Colors.transparent;
                      final fg = isSelected
                          ? (item.activeColor != null
                              ? Colors.white
                              : colors.onSurface)
                          : colors.onSurfaceVariant;

                      return ConstrainedBox(
                        constraints: BoxConstraints(minWidth: minTabWidth),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => onChanged(item.value),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.label,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              softWrap: false,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: fg,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
