import 'package:flutter/material.dart';

import 'smooth_scroll.dart';
import 'ui_spacing.dart';

/// The common layout of a page: a heading and a centred, scrollable column.
class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.title,
    required this.children,
    this.showTitle = true,
    this.titleTrailing,
  });

  final String title;
  final bool showTitle;
  final Widget? titleTrailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Fill the available viewport even when the page has only a few rows.
    // Otherwise a short SingleChildScrollView clips its contents mid-screen
    // when bouncing beyond its natural content height.
    return SizedBox.expand(
      child: SmoothScroll(
        builder: (context, controller) => SingleChildScrollView(
          controller: controller,
          padding: UiSpacing.page,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: UiSpacing.pageGap,
                children: [
                  if (showTitle)
                    if (titleTrailing == null)
                      Text(title, style: text.headlineMedium, textAlign: TextAlign.start)
                    else
                      Row(
                        spacing: 8,
                        children: [
                          Expanded(child: Text(title, style: text.headlineMedium,
                            textAlign: TextAlign.start)),
                          titleTrailing!,
                        ],
                      ),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
