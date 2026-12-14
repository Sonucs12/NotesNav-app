import 'package:flutter/material.dart';

/// Shared Material 3 modal bottom sheet with drag handle, safe area,
/// backdrop tap dismiss, and swipe-down-to-close enabled.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    enableDrag: true,
    isDismissible: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: builder,
  );
}

/// Consistent leading outline icon and left-aligned title in modal sheets.
/// Uses the caller's original text size (titleLarge or titleMedium).
class SheetHeading extends StatelessWidget {
  const SheetHeading({
    super.key,
    required this.title,
    required this.icon,
    this.compact = false,
    this.maxLines,
  });

  final String title;
  final IconData icon;
  final bool compact;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = compact
        ? theme.textTheme.titleMedium?.copyWith(fontSize: 18)
        : theme.textTheme.titleLarge;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 10,
      children: [
        Icon(icon, color: theme.colorScheme.primary, size: 24),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.start,
            style: style?.copyWith(fontWeight: FontWeight.w700, height: 1.3),
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
