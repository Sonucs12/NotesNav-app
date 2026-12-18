import 'package:flutter/material.dart';

/// Shared tab navigation: the same edge-to-edge slide and subtle fade for
/// quizzes and PDF search. The caller owns its controller and selected tab.
void animateAppTabPage(BuildContext context, PageController controller, int index) {
  if (index < 0 || !controller.hasClients) return;
  FocusManager.instance.primaryFocus?.unfocus();
  if (MediaQuery.disableAnimationsOf(context)) {
    controller.jumpToPage(index);
  } else {
    controller.animateToPage(index, duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic);
  }
}

class AppSwipeTabPager extends StatelessWidget {
  const AppSwipeTabPager({super.key, this.pageKey, required this.controller,
    required this.itemCount, required this.onPageChanged, required this.itemBuilder,
    this.fadePages = true});

  final Key? pageKey;
  final PageController controller;
  final int itemCount;
  final ValueChanged<int> onPageChanged;
  final IndexedWidgetBuilder itemBuilder;
  final bool fadePages;

  @override
  Widget build(BuildContext context) => PageView.builder(
    key: pageKey,
    controller: controller,
    itemCount: itemCount,
    onPageChanged: (index) {
      onPageChanged(index);
      FocusManager.instance.primaryFocus?.unfocus();
    },
    itemBuilder: (context, index) => !fadePages
      ? itemBuilder(context, index)
      : AnimatedBuilder(
      animation: controller,
      child: itemBuilder(context, index),
      builder: (context, child) {
        final position = controller.hasClients && controller.position.hasContentDimensions
          ? controller.page ?? controller.initialPage.toDouble()
          : controller.initialPage.toDouble();
        final distance = (position - index).abs().clamp(0.0, 1.0);
        final opacity = MediaQuery.disableAnimationsOf(context)
          ? 1.0 : 1.0 - .28 * distance;
        return Opacity(opacity: opacity, child: child);
      },
    ),
  );
}
