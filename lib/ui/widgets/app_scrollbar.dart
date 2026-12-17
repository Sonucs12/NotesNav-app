import 'package:flutter/material.dart';

/// Shared editor-style scrollbar for all explicit, independently controlled lists.
class AppScrollbar extends StatelessWidget {
  const AppScrollbar({super.key, required this.controller, required this.child});
  final ScrollController controller;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: controller, thumbVisibility: true, interactive: true,
    thickness: 5, radius: const Radius.circular(4),
    child: ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false), child: child),
  );
}
