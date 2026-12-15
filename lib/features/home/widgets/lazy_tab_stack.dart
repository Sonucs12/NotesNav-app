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
  final Set<int> _visited = {};

  @override
  void initState() {
    super.initState();
    _visited.add(widget.index);
  }

  @override
  void didUpdateWidget(covariant LazyTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.removeWhere((index) => index >= widget.children.length);
    _visited.add(widget.index);
  }

  @override
  Widget build(BuildContext context) => IndexedStack(
    sizing: StackFit.expand,
    index: widget.index,
    children: [
      for (var i = 0; i < widget.children.length; i++)
        TickerMode(
          enabled: i == widget.index,
          child: _visited.contains(i) ? widget.children[i] : const SizedBox.shrink(),
        ),
    ],
  );
}
