import 'package:flutter/material.dart';

/// Main tabs as a lazily built, kept-alive pager. A page is built the first time
/// it is shown (or swiped into view) and only the active page runs tickers.
/// Horizontal scrollers inside a page keep their own swipes; only a drag that
/// starts outside them moves between tabs.
class LazyTabStack extends StatefulWidget {
  const LazyTabStack({super.key, required this.index, required this.children,
    this.onIndexChanged, this.swipe = false});

  final int index;
  final List<Widget> children;
  final ValueChanged<int>? onIndexChanged;
  final bool swipe;

  @override
  State<LazyTabStack> createState() => _LazyTabStackState();
}

class _LazyTabStackState extends State<LazyTabStack> {
  final _visited = <int, Widget>{};
  late final PageController _controller = PageController(initialPage: widget.index);

  void _refresh(int index) {
    if (index >= 0 && index < widget.children.length) {
      _visited[index] = widget.children[index];
    }
  }

  @override
  void initState() {
    super.initState();
    _refresh(widget.index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant LazyTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((index, _) => index >= widget.children.length);
    // Deliver the inactive flag once, then leave the hidden subtree alone.
    if (oldWidget.index != widget.index) _refresh(oldWidget.index);
    _refresh(widget.index);
    if (_controller.hasClients) {
      final shown = _controller.page?.round();
      if (shown != widget.index) {
        // Neighbours slide; far jumps skip the pages in between so they are not built.
        if (shown != null && (shown - widget.index).abs() == 1 &&
            !MediaQuery.disableAnimationsOf(context)) {
          _controller.animateToPage(widget.index,
            duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
        } else {
          _controller.jumpToPage(widget.index);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: _controller,
    itemCount: widget.children.length,
    physics: widget.swipe ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
    onPageChanged: (i) {
      FocusManager.instance.primaryFocus?.unfocus();
      if (i != widget.index) widget.onIndexChanged?.call(i);
    },
    itemBuilder: (context, i) {
      _visited.putIfAbsent(i, () => widget.children[i]);
      return _KeepAlive(child: TickerMode(
        enabled: i == widget.index,
        child: _visited[i]!,
      ));
    },
  );
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;
  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
