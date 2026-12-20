import 'package:flutter/material.dart';

/// Mount tabs on demand and keep visited tabs alive.
class LazyTabStack extends StatefulWidget {
  const LazyTabStack({super.key, required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<LazyTabStack> createState() => _LazyTabStackState();
}

class _LazyTabStackState extends State<LazyTabStack> {
  final _visited = <int, Widget>{};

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
  void didUpdateWidget(covariant LazyTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((index, _) => index >= widget.children.length);
    // Deliver the inactive flag once, then leave the hidden subtree alone.
    if (oldWidget.index != widget.index) _refresh(oldWidget.index);
    _refresh(widget.index);
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    sizing: StackFit.expand,
    index: widget.index,
    children: [
      for (var i = 0; i < widget.children.length; i++)
        TickerMode(
          enabled: i == widget.index,
          child: _visited[i] ?? const SizedBox.shrink(),
        ),
    ],
  );
}
