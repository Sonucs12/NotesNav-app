import 'package:flutter/material.dart';

/// A compact, opaque, theme-based badge for ordinary metadata.
/// Semantic colors belong to status indicators, not subject/category tags.
class AppBadge extends StatelessWidget {
  const AppBadge({super.key, required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: colors.primary),
          Flexible(child: Text(label,
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w500, color: colors.onSurface,
            ),
          )),
        ],
      ),
    );
  }
}
