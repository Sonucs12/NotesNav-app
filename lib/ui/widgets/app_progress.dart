import 'package:flutter/material.dart';

/// Animate from the currently painted value to each real progress update.
class AppLinearProgress extends StatelessWidget {
  const AppLinearProgress({super.key, required this.value, this.height = 6});
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final target = value;
    Widget bar(double? fraction) => ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(value: fraction, minHeight: height,
        borderRadius: BorderRadius.circular(height / 2),
        trackGap: 0, stopIndicatorRadius: 0),
    );
    return RepaintBoundary(child: target == null ? bar(null) :
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target.clamp(0.0, 1.0).toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (_, fraction, _) => bar(fraction),
      ));
  }
}
