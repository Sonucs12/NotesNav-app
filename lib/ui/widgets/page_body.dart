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
    this.onRefresh,
    this.padding = UiSpacing.page,
  });

  final String title;
  final bool showTitle;
  /// Pages with edge-to-edge rows pass zero side padding and pad their own children.
  final EdgeInsets padding;
  final Widget? titleTrailing;
  final Future<void> Function()? onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // Fill the available viewport even when the page has only a few rows.
    // Otherwise a short SingleChildScrollView clips its contents mid-screen
    // when bouncing beyond its natural content height.
    return SizedBox.expand(
      child: SmoothScroll(
        builder: (context, controller) {
          final scroll = SingleChildScrollView(
          controller: controller,
          physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
          padding: padding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: UiSpacing.pageGap,
                children: [
                  if (showTitle) PageBodyHeading(title: title, trailing: titleTrailing),
                  ...children,
                ],
              ),
            ),
          ),
        );
        final refresh = onRefresh;
        return refresh == null ? scroll : RefreshIndicator(onRefresh: refresh, child: scroll);
        },
      ),
    );
  }
}

/// Shared page title and optional inline actions.
class PageBodyHeading extends StatelessWidget {
  const PageBodyHeading({super.key, required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Text(title, style: Theme.of(context).textTheme.headlineMedium,
      textAlign: TextAlign.start);
    if (trailing == null) return heading;
    return Row(spacing: 8, children: [Expanded(child: heading), trailing!]);
  }
}

/// Same page insets and scrolling as PageBody, with one viewport for long lists.
class SliverPageBody extends StatelessWidget {
  const SliverPageBody({super.key, required this.title, required this.slivers, this.onRefresh, this.showTitle = true});
  final String title;
  final List<Widget> slivers;
  final bool showTitle;
  /// When set, pulling down at the top runs this and shows the refresh spinner.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) => Center(child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 664),
    child: SmoothScroll(builder: (_, controller) {
      final scroll = CustomScrollView(
      controller: controller,
      physics: onRefresh == null ? null : const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (showTitle) SliverPadding(padding: UiSpacing.page,
          sliver: SliverToBoxAdapter(child: PageBodyHeading(title: title)))
        else const SliverToBoxAdapter(child: SizedBox(height: 12)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
      ],
    );
      final refresh = onRefresh;
      return refresh == null ? scroll : RefreshIndicator(onRefresh: refresh, child: scroll);
    }),
  ));
}
