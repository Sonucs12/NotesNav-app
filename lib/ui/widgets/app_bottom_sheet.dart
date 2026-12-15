import 'package:flutter/material.dart';

Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  final maxHeight = MediaQuery.sizeOf(context).height * 0.90;
  var closing = false;
  var startedAtTop = false;
  var pullDown = 0.0;

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    enableDrag: true,
    isDismissible: true,
    constraints: BoxConstraints(maxHeight: maxHeight),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (closing) return false;
        if (notification is ScrollStartNotification) {
          // Only allow pull-to-dismiss when the gesture begins at the top,
          // so swiping down to scroll back up stops at the top like Android.
          startedAtTop = notification.metrics.pixels <= 0.5;
          pullDown = 0.0;
        } else if (notification is OverscrollNotification &&
            startedAtTop &&
            notification.overscroll < 0 &&
            notification.dragDetails != null) {
          pullDown += -notification.overscroll;
          if (pullDown >= 110) {
            closing = true;
            Navigator.of(ctx).maybePop();
          }
        } else if (notification is ScrollEndNotification) {
          if (startedAtTop && pullDown >= 64) {
            closing = true;
            Navigator.of(ctx).maybePop();
          }
          startedAtTop = false;
          pullDown = 0.0;
        }
        return false;
      },
      child: builder(ctx),
    ),
  );
}

/// Consistent leading outline icon and left-aligned title in modal sheets.
/// Uses the caller's original text size (titleLarge or titleMedium).
class SheetHeading extends StatelessWidget {
  const SheetHeading({
    super.key,
    required this.title,
    this.icon,
    this.compact = false,
    this.maxLines,
  });

  final String title;
  final IconData? icon;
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
        if (icon != null)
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
