import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared native draggable sheet. The outermost vertical scrollable must use
/// the supplied primary controller. Content scrolls before the sheet collapses;
/// a downward drag at the top can snap to zero and dismiss the modal.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double initialHeight = 480,
  double initialLimit = .6,
  bool allowExpansion = true,
  double maxWidth = 640,
  Color? backgroundColor,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  constraints: BoxConstraints(maxWidth: maxWidth),
  backgroundColor: backgroundColor,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  clipBehavior: Clip.antiAlias,
  builder: (context) {
    final height = MediaQuery.sizeOf(context).height;
    final needed = initialHeight / height;
    final initial = math.min(needed, initialLimit);
    final maximum = allowExpansion || needed > initial
        ? math.max(initial, .9) : initial;
    return DraggableScrollableSheet(
      expand: false,
      snap: true,
      initialChildSize: initial,
      minChildSize: 0,
      maxChildSize: maximum,
      snapSizes: maximum > initial ? [initial] : null,
      shouldCloseOnMinExtent: true,
      builder: (context, scroll) => PrimaryScrollController(
        controller: scroll,
        child: Builder(builder: builder),
      ),
    );
  },
);

/// Consistent leading outline icon and left-aligned title in modal sheets.
/// All sheet titles use the same typography as the app bar.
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
    final style = theme.appBarTheme.titleTextStyle ??
        theme.textTheme.titleLarge?.copyWith(fontSize: 20);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      spacing: 10,
      children: [
        if (icon != null)
          Icon(icon, color: theme.colorScheme.primary, size: compact ? 20 : 24),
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
