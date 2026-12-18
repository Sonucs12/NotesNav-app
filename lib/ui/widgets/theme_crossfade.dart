import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Switch the real theme once, then fade a transient image of the old frame.
/// Avoid interpolating ThemeData (and rebuilding its dependants) on every tick.
/// The snapshot stays in memory, is never saved, and is released after the fade.
class ThemeCrossfade extends StatefulWidget {
  const ThemeCrossfade({super.key, required this.mode, required this.child});
  final ValueListenable<String> mode;
  final Widget child;

  @override
  State<ThemeCrossfade> createState() => _ThemeCrossfadeState();
}

class _ThemeCrossfadeState extends State<ThemeCrossfade>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _boundary = GlobalKey();
  late final _fade = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 240))..addStatusListener(_status);
  late final Animation<double> _opacity = ReverseAnimation(
    CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic));
  ui.Image? _previous;
  Brightness? _brightness;
  int _revision = 0;

  Brightness _effective() => switch (widget.mode.value) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => View.of(context).platformDispatcher.platformBrightness,
  };

  @override
  void initState() {
    super.initState();
    widget.mode.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _brightness ??= _effective();
  }

  @override
  void didUpdateWidget(covariant ThemeCrossfade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      oldWidget.mode.removeListener(_changed);
      widget.mode.addListener(_changed);
      _brightness = _effective();
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) _changed();
  }

  void _changed() {
    if (!mounted) return;
    final next = _effective();
    if (_brightness == next) return;
    _brightness = next;
    final view = View.of(context);
    if (view.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _clear();
      return;
    }
    ui.Image? image;
    try {
      final boundary = _boundary.currentContext?.findRenderObject();
      if (boundary is RenderRepaintBoundary && boundary.hasSize &&
          !boundary.size.isEmpty) {
        // Limit temporary GPU memory even on high-DPI phones.
        final ratio = math.min(view.devicePixelRatio, 1.5);
        image = boundary.toImageSync(pixelRatio: ratio);
      }
    } catch (_) { /* No snapshot available: apply the theme immediately. */ }
    if (image == null) {
      _clear();
      return;
    }
    final revision = ++_revision;
    _fade.stop();
    _fade.value = 0;
    final old = _previous;
    setState(() => _previous = image);
    _release(old);
    // Begin only after the frame containing the new theme has been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && revision == _revision) _fade.forward();
    });
  }

  void _release(ui.Image? image) {
    if (image == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
  }

  void _clear() {
    ++_revision;
    _fade.stop();
    final old = _previous;
    if (old != null) {
      setState(() => _previous = null);
      _release(old);
    }
  }

  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) _clear();
  }

  @override
  void dispose() {
    widget.mode.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _fade.dispose();
    _previous?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    textDirection: TextDirection.ltr,
    children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (_previous != null)
        Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(
          child: FadeTransition(opacity: _opacity, child: RepaintBoundary(
            child: RawImage(image: _previous, fit: BoxFit.fill,
              filterQuality: FilterQuality.low),
          )),
        ))),
    ],
  );
}
