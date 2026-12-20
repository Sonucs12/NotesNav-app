import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'list_row_style.dart';
import 'ui_spacing.dart';

/// Content-sized modal, capped at the available screen height. Dragging at
/// the top of the content moves the whole route, not a second sheet extent.
/// No half-height, expansion or intermediate snap points.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 640,
  Color? backgroundColor,
  bool dismissible = true,
}) async {
  final maxHeight = MediaQuery.sizeOf(context).height * 0.90;
  // Use the route's animation for both native header drags and scroll pulls.
  final controller = BottomSheet.createAnimationController(Navigator.of(context));
  ModalRoute<dynamic>? route;
  try {
    return await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: dismissible,
      enableDrag: dismissible,
      isDismissible: dismissible,
      transitionAnimationController: controller,
      constraints: BoxConstraints(maxHeight: maxHeight, maxWidth: maxWidth),
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (ctx) {
        route = ModalRoute.of(ctx);
        final child = builder(ctx);
        return dismissible
            ? _SheetScrollDrag(controller: controller, child: child)
            : PopScope(
                canPop: false,
                // Reserve the same header inset as a regular sheet's native
                // drag handle, but do not display a misleading drag affordance.
                child: Padding(
                  padding: const EdgeInsets.only(top: kMinInteractiveDimension),
                  child: child,
                ),
              );
      },
    );
  } finally {
    // The result future completes when popped, before the exit animation.
    // Keep the externally-owned controller alive until the route is removed.
    final completed = route?.completed;
    if (completed != null) await completed;
    controller.dispose();
  }
}

/// Bridges custom pan-based viewers to the same sheet pull gesture as lists.
class SheetEdgeDragRegion extends StatefulWidget {
  const SheetEdgeDragRegion({super.key, required this.atTop, required this.child});
  final bool Function() atTop;
  final Widget child;

  @override
  State<SheetEdgeDragRegion> createState() => _SheetEdgeDragRegionState();
}

class _SheetEdgeDragRegionState extends State<SheetEdgeDragRegion> {
  final _pointers = <int>{};
  int? _pointer;
  Offset _movement = Offset.zero;
  bool _atTop = false, _pulling = false, _blocked = false;

  void _down(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch && event.kind != PointerDeviceKind.stylus) return;
    _pointers.add(event.pointer);
    if (_pointers.length > 1) {
      _blocked = true;
      if (_pulling && _pointer != null) _SheetEdgePull(_pointer!, 0, event.position, cancelled: true).dispatch(context);
      _pulling = false;
      return;
    }
    _pointer = event.pointer;
    _movement = Offset.zero;
    _atTop = widget.atTop();
  }

  void _move(PointerMoveEvent event) {
    if (_blocked || event.pointer != _pointer) return;
    _movement += event.delta;
    final atTop = widget.atTop();
    if (_pulling || (_atTop && atTop && event.delta.dy > 0 &&
        _movement.dy.abs() > kTouchSlop && _movement.dy.abs() > _movement.dx.abs() * 1.2)) {
      _pulling = true;
      _SheetEdgePull(event.pointer, event.delta.dy, event.position).dispatch(context);
    }
    _atTop = atTop;
  }

  void _end(PointerEvent event) {
    _pointers.remove(event.pointer);
    if (event.pointer == _pointer) { _pointer = null; _pulling = false; }
    if (_pointers.isEmpty) _blocked = false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down, onPointerMove: _move,
    onPointerUp: _end, onPointerCancel: _end, child: widget.child,
  );
}

class _SheetEdgePull extends Notification {
  const _SheetEdgePull(this.pointer, this.delta, this.position, {this.cancelled = false});
  final int pointer;
  final double delta;
  final Offset position;
  final bool cancelled;
}

/// A deliberate downward touch drag can move the route once the scrollable
/// reaches its top. Ballistic scrolling and mouse-wheel events never dismiss it.
class _SheetScrollDrag extends StatefulWidget {
  const _SheetScrollDrag({required this.controller, required this.child});
  final AnimationController controller;
  final Widget child;

  @override
  State<_SheetScrollDrag> createState() => _SheetScrollDragState();
}

class _SheetScrollDragState extends State<_SheetScrollDrag> {
  int? _pointer;
  VelocityTracker? _velocity;
  bool _scrollDrag = false;
  bool _dragging = false;
  bool _closing = false;
  double _height = 1;
  double _distance = 0;
  BottomSheet? _nativeSheet;

  void _down(PointerDownEvent event) {
    if (_pointer != null || _closing ||
        (event.kind != PointerDeviceKind.touch &&
         event.kind != PointerDeviceKind.stylus)) return;
    _pointer = event.pointer;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.position);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer == _pointer) {
      _velocity?.addPosition(event.timeStamp, event.position);
    }
  }

  void _finish({required bool cancelled, double velocity = 0}) {
    final dragged = _dragging;
    final sheet = _nativeSheet;
    _nativeSheet = null;
    _pointer = null;
    _velocity = null;
    _scrollDrag = false;
    _dragging = false;
    _distance = 0;
    if (!dragged || _closing || !mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) return;
    final controller = widget.controller;
    // Preserve the existing dismissal rules: a downward fling or a pull
    // past half the sheet. An upward fling or a cancelled touch restores it.
    final shouldClose = !cancelled && (velocity > 700 ||
        (velocity >= -700 && controller.value < 0.5));
    final details = DragEndDetails(
      velocity: Velocity(pixelsPerSecond: Offset(0, cancelled ? 0 : velocity)),
      primaryVelocity: cancelled ? 0 : velocity,
    );
    // Let the actual modal's native callback suspend its easing curve at the
    // current position. This avoids a jump when switching from drag to settle.
    sheet?.onDragEnd?.call(details, isClosing: shouldClose);
    if (shouldClose) {
      _closing = true;
      if (velocity <= 700) {
        // Retain a smooth exit after a deliberate, slow pull. Flutter scales
        // the reverse duration by the remaining fraction; avoid a tiny tail.
        final nativeExit = controller.reverseDuration ??
            controller.duration ?? const Duration(milliseconds: 200);
        final remaining = controller.value.clamp(.25, 1.0).toDouble();
        controller.reverseDuration = Duration(
          microseconds: (nativeExit.inMicroseconds / remaining).round(),
        );
      }
      // The real modal handles closing, just as for a title/handle drag.
      if (sheet != null) {
        sheet.onClosing();
      } else {
        Navigator.of(context).pop();
      }
    } else {
      controller.forward();
    }
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.position);
    final velocity = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
    _finish(cancelled: false, velocity: velocity);
  }

  void _pull(double delta, DragStartDetails details) {
    if (!_dragging) {
      final nativeState = context.findAncestorStateOfType<State<BottomSheet>>();
      _nativeSheet = nativeState?.widget ?? context.findAncestorWidgetOfExactType<BottomSheet>();
      _height = (nativeState?.context.size?.height ??
          ((context.size?.height ?? 1) + kMinInteractiveDimension))
          .clamp(1.0, double.infinity).toDouble();
      _distance = 0;
      _dragging = true;
      _nativeSheet?.onDragStart?.call(details);
    }
    _distance = (_distance + delta).clamp(0.0, _height).toDouble();
    widget.controller.value = (1 - _distance / _height).clamp(0.001, 1.0).toDouble();
  }

  bool _onEdgePull(_SheetEdgePull notification) {
    if (_closing || notification.pointer != _pointer) return false;
    if (notification.cancelled) {
      if (_dragging) _finish(cancelled: true);
      return true;
    }
    if (!_dragging && (!widget.controller.isCompleted || notification.delta <= 0)) return true;
    _pull(notification.delta, DragStartDetails(globalPosition: notification.position));
    return true;
  }

  bool _onScroll(ScrollNotification notification) {
    if (_closing || notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollStartNotification) {
      _scrollDrag = _pointer != null && notification.dragDetails != null &&
          widget.controller.isCompleted;
    } else if (notification is OverscrollNotification &&
        _scrollDrag && _pointer != null &&
        notification.dragDetails != null && notification.overscroll < 0 &&
        notification.metrics.pixels <= notification.metrics.minScrollExtent + 0.5) {
      final details = notification.dragDetails!;
      _pull(-notification.overscroll, DragStartDetails(
        globalPosition: details.globalPosition,
        localPosition: details.localPosition,
        sourceTimeStamp: details.sourceTimeStamp,
      ));
    } else if (notification is ScrollUpdateNotification &&
        _dragging && _pointer != null && notification.dragDetails != null &&
        (notification.scrollDelta ?? 0) > 0) {
      _pull(-notification.scrollDelta!, DragStartDetails(globalPosition: notification.dragDetails!.globalPosition));
    } else if (notification is ScrollEndNotification && !_dragging) {
      _scrollDrag = false;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: (event) {
        if (event.pointer == _pointer) _finish(cancelled: true);
      },
      child: NotificationListener<_SheetEdgePull>(
        onNotification: _onEdgePull,
        child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          // Clamp only inside sheets so even short lists can hand a downward
          // touch pull to the route rather than bounce and auto-dismiss.
          behavior: ScrollConfiguration.of(context).copyWith(
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            overscroll: false,
          ),
          child: widget.child,
        ),
      )),
    );
  }
}


/// Consistent leading outline icon and left-aligned title in modal sheets.
/// All sheet titles use the same typography as the app bar.
class SheetHeading extends StatelessWidget {
  const SheetHeading({
    super.key,
    required this.title,
    this.icon,
    this.compact = false,
    this.maxLines,
    this.trailing,
  });

  final String title;
  final IconData? icon;
  final bool compact;
  final int? maxLines;
  final Widget? trailing;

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
        if (trailing != null) trailing!,
      ],
    );
  }
}

// Shared layout for action menus and file information.
class AppSheetMenu extends StatelessWidget {
  const AppSheetMenu({super.key, required this.title, this.icon,
    required this.children, this.maxLines = 2});
  final String title;
  final IconData? icon;
  final List<Widget> children;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => ListView(
    primary: true, shrinkWrap: true, padding: UiSpacing.sheetActions,
    children: [
      Padding(padding: UiSpacing.sheetActionHeading,
        child: SheetHeading(title: title, icon: icon, maxLines: maxLines)),
      ...children,
    ],
  );
}

class AppSheetDetailRow extends StatelessWidget {
  const AppSheetDetailRow({super.key, required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: UiSpacing.sheetMenuInset, vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        Expanded(child: Text(label, style: theme.textTheme.bodySmall?.copyWith(height: 1.4))),
        Expanded(flex: 2, child: Text(value, textAlign: TextAlign.end,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4, color: theme.colorScheme.onSurfaceVariant))),
      ]),
    );
  }
}

/// Compact shared sheet action with a stable icon/text inset and touch target.
class AppSheetActionRow extends StatelessWidget {
  const AppSheetActionRow({super.key, required this.icon, required this.title,
    required this.onTap, this.destructive = false, this.iconColor, this.trailing, this.leadingWidget});
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool destructive;
  final Color? iconColor;
  final Widget? trailing, leadingWidget;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 10),
      minTileHeight: UiSpacing.sheetActionHeight, minVerticalPadding: 2,
      visualDensity: VisualDensity.compact,
      leading: leadingWidget ?? Icon(icon, size: 21,
        color: destructive ? colors.error : iconColor ?? colors.onSurfaceVariant),
      title: Text(title, style: materialListTitleStyle(context)),
      trailing: trailing,
      onTap: onTap,
    );
  }
}
