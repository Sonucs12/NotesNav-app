import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

typedef ThemeTransitionBuilder = Widget Function(
  BuildContext context, Brightness brightness, Duration animationDuration,
  Widget? child,
);

/// Own the effective brightness so the old frame is captured before the real
/// theme changes, including changes to the device's system theme.
class ThemeCrossfade extends StatefulWidget {
  const ThemeCrossfade({super.key, required this.mode, required this.builder,
    this.child, this.captureFrame});
  final ValueListenable<String> mode;
  final ThemeTransitionBuilder builder;
  final Widget? child;

  /// Optional capture override for deterministic tests of both paths.
  @visibleForTesting
  final ui.Image? Function(RenderRepaintBoundary boundary, double pixelRatio)? captureFrame;

  static const duration = Duration(milliseconds: 350);
  static const curve = Curves.easeInOutCubic;

  @override
  State<ThemeCrossfade> createState() => _ThemeCrossfadeState();
}

class _ThemeCrossfadeState extends State<ThemeCrossfade>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _boundary = GlobalKey();
  final _previous = ValueNotifier<ui.Image?>(null);
  late final _fade = AnimationController(vsync: this,
    duration: ThemeCrossfade.duration)..addStatusListener(_status);
  late final Animation<double> _opacity = ReverseAnimation(
    _fade.drive(CurveTween(curve: ThemeCrossfade.curve)));
  Brightness? _brightness;
  Duration _themeDuration = Duration.zero;
  int _revision = 0;

  Brightness _effective() => switch (widget.mode.value) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => View.of(context).platformDispatcher.platformBrightness,
  };

  bool get _reduceMotion =>
      View.of(context).platformDispatcher.accessibilityFeatures.disableAnimations;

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
      _changed();
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) _changed();
  }

  @override
  void didChangeAccessibilityFeatures() {
    if (mounted && _reduceMotion) _clear();
  }

  ui.Image? _capture() {
    try {
      final boundary = _boundary.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary || !boundary.hasSize ||
          boundary.size.isEmpty) return null;
      // Cap temporary image memory to roughly 5 MB. Capture the composited
      // frame (including an interrupted fade) to avoid flashing on fast taps.
      final area = boundary.size.width * boundary.size.height;
      final ratio = math.min(math.min(View.of(context).devicePixelRatio, 1.25),
        math.sqrt(1250000 / area));
      final override = widget.captureFrame;
      return override != null ? override(boundary, ratio) :
        boundary.toImageSync(pixelRatio: ratio);
    } catch (_) {
      // Some renderers/platform views cannot capture a frame. Use the native
      // animated theme in that case instead of switching without a transition.
      return null;
    }
  }

  void _changed() {
    if (!mounted) return;
    final next = _effective();
    if (_brightness == next) return;
    final reduced = _reduceMotion;
    final image = reduced ? null : _capture();
    final revision = ++_revision;
    _fade.stop();
    _fade.value = 0;
    _replaceImage(image);
    setState(() {
      _brightness = next;
      _themeDuration = image == null && !reduced
          ? ThemeCrossfade.duration : Duration.zero;
    });
    if (image != null) {
      // Start after the first new-theme frame, with the old frame fully opaque.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && revision == _revision) _fade.forward();
      });
    }
  }

  void _replaceImage(ui.Image? image) {
    final old = _previous.value;
    _previous.value = image;
    if (old != null && !identical(old, image)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void _clear() {
    ++_revision;
    _fade.stop();
    _replaceImage(null);
  }

  void _status(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) _clear();
  }

  @override
  void dispose() {
    widget.mode.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    _fade.dispose();
    _previous.value?.dispose();
    _previous.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    key: _boundary,
    child: Stack(
      fit: StackFit.expand,
      textDirection: TextDirection.ltr,
      children: [
        RepaintBoundary(child: widget.builder(context, _brightness!,
          _themeDuration, widget.child)),
        Positioned.fill(child: IgnorePointer(child: ExcludeSemantics(
          child: ValueListenableBuilder<ui.Image?>(
            valueListenable: _previous,
            builder: (_, image, __) => image == null ? const SizedBox.shrink() :
              FadeTransition(opacity: _opacity, child: RepaintBoundary(
                child: RawImage(key: const ValueKey('theme-transition-frame'),
                  image: image, fit: BoxFit.fill, filterQuality: FilterQuality.low),
              )),
          ),
        ))),
      ],
    ),
  );
}
