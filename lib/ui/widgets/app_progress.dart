import 'package:flutter/material.dart';

/// Shared indeterminate loading icon. Native animation stays inside its own
/// paint boundary; the parent and nearby text need not rebuild on ticks.
class AppLoadingIndicator extends StatelessWidget {
  const AppLoadingIndicator({super.key, this.strokeWidth = 4,
    this.backgroundColor, this.strokeCap});
  final double strokeWidth;
  final Color? backgroundColor;
  final StrokeCap? strokeCap;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CircularProgressIndicator(
      value: MediaQuery.disableAnimationsOf(context) ? .25 : null,
      strokeWidth: strokeWidth, backgroundColor: backgroundColor,
      strokeCap: strokeCap,
    ),
  );
}


/// Animate from the currently painted value to each real progress update.
class AppLinearProgress extends StatelessWidget {
  const AppLinearProgress({super.key, required this.value, this.height = 6, this.animate = true});
  final double? value;
  final double height;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final target = value;
    Widget bar(double? fraction) => ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(value: fraction, minHeight: height,
        borderRadius: BorderRadius.circular(height / 2),
        trackGap: 0, stopIndicatorRadius: 0),
    );
    return RepaintBoundary(child: target == null || !animate ? bar(target) :
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target.clamp(0.0, 1.0).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, fraction, child) => bar(fraction),
      ));
  }
}

/// Same smooth determinate progress for circular download controls.
class AppCircularProgress extends StatelessWidget {
  const AppCircularProgress({super.key, required this.value,
    this.strokeWidth = 2, this.backgroundColor, this.animate = true});
  final double? value;
  final double strokeWidth;
  final Color? backgroundColor;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final target = value;
    Widget ring(double? fraction) => CircularProgressIndicator(
      value: fraction, strokeWidth: strokeWidth,
      backgroundColor: backgroundColor, strokeCap: StrokeCap.round,
    );
    if (target == null) return AppLoadingIndicator(strokeWidth: strokeWidth,
      backgroundColor: backgroundColor, strokeCap: StrokeCap.round);
    if (!animate) return RepaintBoundary(child: ring(target.clamp(0.0, 1.0).toDouble()));
    return RepaintBoundary(child:
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target.clamp(0.0, 1.0).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (context, fraction, child) => ring(fraction),
      ));
  }
}
