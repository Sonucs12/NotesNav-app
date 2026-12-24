import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'focus_tree.dart';
import 'grove_state.dart';

/// The background and each tree have separate repaint boundaries. Opening or
/// dragging the existing panel clips the scenery without rebuilding its geometry.
class GroveScene extends StatelessWidget {
  const GroveScene({super.key, required this.presentation, required this.plot,
    required this.canopy, required this.viewportWidth});
  final GrovePresentation presentation;
  final int plot;
  final double canopy, viewportWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final center = box.maxWidth / 2;
    final mature = presentation.inPlot(plot);
    final growing = presentation.growingInPlot(plot);
    final treeWidth = math.min(viewportWidth * .61, canopy * .86);
    final h = math.min(canopy * .75, treeWidth * 1.01);
    Widget tree(int i, double offset, double depth, double height,
        double progress, int health) => Positioned(
      left: center + offset * viewportWidth - treeWidth / 2,
      top: canopy * depth - height,
      width: treeWidth, height: height,
      child: FocusTree(key: ValueKey((plot, i)), progress: progress,
        health: health, height: height, seed: plot * 3 + i + 17));
    return Stack(fit: StackFit.expand, children: [
      RepaintBoundary(child: CustomPaint(painter: MeadowPainter(canopy))),
      if (mature == 1) tree(0, growing ? -.25 : 0, .88, h, 1, 100),
      if (mature >= 2) ...[
        tree(0, -.32, .85, h * .91, 1, 100),
        tree(1, .32, .87, h, 1, 100),
      ],
      if (mature == 3) tree(2, 0, .95, h * 1.05, 1, 100),
      if (growing) tree(mature, mature == 1 ? .23 : 0, .96,
        h * 1.04, presentation.fraction, presentation.state.health),
    ]);
  });
}

/// A layered, slightly textured landscape with atmospheric perspective.
/// This painter has no clock, animation, network image or random frame state.
class MeadowPainter extends CustomPainter {
  const MeadowPainter(this.canopy);
  final double canopy;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final horizon = (canopy * .59).clamp(1.0, h).toDouble();
    final bounds = Offset.zero & size;
    final paint = Paint()..isAntiAlias = true;
    canvas.drawRect(bounds, paint..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xff6897b4), Color(0xffd2e3d5), Color(0xffe5dfb7)],
      stops: [0, .47, 1]).createShader(Rect.fromLTWH(0, 0, w, horizon)));
    paint.shader = null;
    final glow = Rect.fromCircle(center: Offset(w * .25, horizon * .30), radius: horizon * .54);
    canvas.drawCircle(glow.center, glow.width / 2, paint..shader = const RadialGradient(
      colors: [Color(0x69fff5c5), Color(0x00fff5c5)]).createShader(glow));
    paint.shader = null;

    final random = math.Random(991);
    for (var i = 0; i < 16; i++) {
      final x = random.nextDouble() * w;
      final y = horizon * (.14 + random.nextDouble() * .42);
      final width = 35 + random.nextDouble() * 100;
      final height = 3 + random.nextDouble() * 10;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: width, height: height),
        paint..color = const Color(0x16ffffff));
    }

    void ridge(double baseline, double peak, Color color, int seed) {
      final r = math.Random(seed);
      final path = Path()..moveTo(0, baseline);
      final count = math.max(8, (w / 44).ceil());
      var py = baseline - peak * .3;
      for (var i = 1; i <= count; i++) {
        final x = w * i / count;
        final next = baseline - peak * (.26 + r.nextDouble() * .74);
        path.quadraticBezierTo(x - w / count * .45, py, x, next);
        py = next;
      }
      path.lineTo(w, horizon + 2); path.lineTo(0, horizon + 2); path.close();
      canvas.drawPath(path, paint..color = color);
    }
    ridge(horizon, horizon * .36, const Color(0xff9bb6ae), 29);
    ridge(horizon, horizon * .23, const Color(0xff769d8c), 74);
    ridge(horizon + 1, horizon * .13, const Color(0xff527a60), 42);

    // Foreground meadow: distant fine grass, nearer textured blades and
    // occasional earthy highlights, without decorative UI or external assets.
    final grass = Rect.fromLTRB(0, horizon, w, h);
    canvas.drawRect(grass, paint..shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0xff91a66b), Color(0xff657f43), Color(0xff324f2f)],
      stops: [0, .30, 1]).createShader(grass));
    paint.shader = null;
    final blades = math.min(2400, (w * (h - horizon) / 215).round());
    for (var i = 0; i < blades; i++) {
      final z = random.nextDouble();
      final y = horizon + (h - horizon) * z;
      final x = random.nextDouble() * w;
      final length = .8 + z * (2 + random.nextDouble() * 7);
      final slant = (random.nextDouble() - .5) * length * .8;
      paint..style = PaintingStyle.stroke..strokeWidth = .45 + z * .65
        ..strokeCap = StrokeCap.round
        ..color = [const Color(0x626d8a48), const Color(0x50bac580),
          const Color(0x63415532), const Color(0x33d2c68c)][i % 4];
      canvas.drawLine(Offset(x, y), Offset(x + slant, y - length), paint);
    }
    paint.style = PaintingStyle.fill;
  }

  @override
  bool shouldRepaint(MeadowPainter old) => canopy != old.canopy;
}
