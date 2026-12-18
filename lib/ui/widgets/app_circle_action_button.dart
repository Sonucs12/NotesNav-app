import 'package:flutter/material.dart';

/// Shared compact circular action with native Material hover, focus and ripple.
class AppCircleActionButton extends StatelessWidget {
  const AppCircleActionButton({super.key, required this.tooltip, required this.icon,
    required this.onPressed, this.filled = false});
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;
  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      minimumSize: const Size.square(40), fixedSize: const Size.square(40),
      padding: EdgeInsets.zero, shape: const CircleBorder());
    final child = Icon(icon, size: 20);
    return filled
      ? IconButton.filled(tooltip: tooltip, onPressed: onPressed, style: style, icon: child)
      : IconButton.outlined(tooltip: tooltip, onPressed: onPressed, style: style, icon: child);
  }
}
