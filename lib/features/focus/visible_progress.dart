import 'package:flutter/material.dart';

// Wait for the containing scroll view to reveal this meter, then stop listening.
class VisibleProgress extends StatefulWidget {
  const VisibleProgress({super.key, required this.value, required this.builder,
    this.viewport, this.child});
  final double value;
  final Listenable? viewport;
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  State<VisibleProgress> createState() => _VisibleProgressState();
}

class _VisibleProgressState extends State<VisibleProgress> {
  ScrollPosition? position;
  bool started = false, pending = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    position?.removeListener(_schedule);
    position = Scrollable.maybeOf(context)?.position;
    position?.addListener(_schedule);
    widget.viewport?.removeListener(_schedule);
    widget.viewport?.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(VisibleProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (started) return;
    if (oldWidget.viewport != widget.viewport) {
      oldWidget.viewport?.removeListener(_schedule);
      widget.viewport?.addListener(_schedule);
    }
    _schedule();
  }

  void _schedule() {
    if (started || pending) return;
    pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pending = false;
      if (!mounted || started) return;
      final meter = context.findRenderObject() as RenderBox?;
      final view = position?.context.notificationContext?.findRenderObject();
      if (meter == null || !meter.attached || !meter.hasSize) return;
      if (view is RenderBox && view.hasSize) {
        final y = meter.localToGlobal(Offset.zero).dy - view.localToGlobal(Offset.zero).dy;
        if (y >= view.size.height || y + meter.size.height <= 0) return;
      }
      _detach();
      setState(() => started = true);
    });
  }

  void _detach() {
    position?.removeListener(_schedule);
    widget.viewport?.removeListener(_schedule);
    position = null;
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: TweenAnimationBuilder<double>(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 620),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: 0, end: started ? widget.value : 0),
      builder: widget.builder, child: widget.child,
    ),
  );
}
