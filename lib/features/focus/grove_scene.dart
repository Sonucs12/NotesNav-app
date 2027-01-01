import 'dart:math' as math;
import 'package:flutter/material.dart';

import 'focus_tree.dart';
import 'grove_state.dart';

/// Local clock only: no weather service, location permission or network call.
enum GroveDayPhase { dawn, day, dusk, night }

class GroveLighting {
  const GroveLighting(this.hour, this.heat);
  factory GroveLighting.from(DateTime time, GroveState state) {
    final minutes = state.socialMs ~/ 60000;
    return GroveLighting(time.hour, !state.tracked || minutes <= 120 ? 0 :
      minutes <= 180 ? .55 : 1);
  }
  final int hour;
  final double heat;
  GroveDayPhase get phase => hour < 5 || hour >= 19 ? GroveDayPhase.night :
      hour < 7 ? GroveDayPhase.dawn : hour < 17 ? GroveDayPhase.day : GroveDayPhase.dusk;
  bool get isNight => phase == GroveDayPhase.night;
  @override
  bool operator ==(Object other) => other is GroveLighting && other.hour == hour && other.heat == heat;
  @override
  int get hashCode => Object.hash(hour, heat);
}

/// The background and each tree have separate repaint boundaries. Opening or
/// dragging the existing panel clips the scenery without rebuilding its geometry.
class GroveScene extends StatelessWidget {
  const GroveScene({super.key, required this.presentation, required this.plot,
    required this.canopy, required this.viewportWidth, this.localTime});
  final GrovePresentation presentation;
  final int plot;
  final double canopy, viewportWidth;
  final DateTime? localTime;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final lighting = GroveLighting.from(localTime ?? DateTime.now(), presentation.state);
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
      RepaintBoundary(child: CustomPaint(painter: MeadowPainter(canopy, lighting: lighting))),
      if (mature == 1) tree(0, growing ? -.25 : 0, .88, h, 1, 100),
      if (mature >= 2) ...[
        tree(0, -.32, .85, h * .91, 1, 100),
        tree(1, .32, .87, h, 1, 100),
      ],
      if (mature == 3) tree(2, 0, .95, h * 1.05, 1, 100),
      if (growing) tree(mature, mature == 1 ? .23 : 0, .96,
        h * 1.04, presentation.fraction, presentation.state.health),
      if (lighting.isNight || lighting.heat > 0)
        Positioned.fill(child: IgnorePointer(child: ColoredBox(
          color: lighting.isNight ? const Color(0x36132145) :
            const Color(0xffeaaa53).withValues(alpha: lighting.heat * .075)))),
    ]);
  });
}

/// A layered, slightly textured landscape with atmospheric perspective.
/// This painter has no clock, animation, network image or random frame state.
class MeadowPainter extends CustomPainter {
  const MeadowPainter(this.canopy, {this.lighting = const GroveLighting(12, 0)});
  final double canopy;
  final GroveLighting lighting;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width, h = size.height;
    final horizon = (canopy * .59).clamp(1.0, h).toDouble();
    final bounds = Offset.zero & size;
    final paint = Paint()..isAntiAlias = true;
    final night = lighting.isNight;
    final warm = lighting.phase == GroveDayPhase.dawn || lighting.phase == GroveDayPhase.dusk;
    final heat = night ? 0.0 : lighting.heat;
    final sky = night
        ? const [Color(0xff101c3b), Color(0xff304665), Color(0xff617580)]
        : warm ? const [Color(0xff52738e), Color(0xffe2b4a0), Color(0xffffd6a4)]
        : [Color.lerp(const Color(0xff4f91ba), const Color(0xff85a7bd), heat)!,
           Color.lerp(const Color(0xffc0dfe3), const Color(0xfff4d8a0), heat)!,
           Color.lerp(const Color(0xffe8efd2), const Color(0xfffbe2a2), heat)!];
    canvas.drawRect(bounds, paint..shader = LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: sky, stops: const [0, .56, 1])
        .createShader(Rect.fromLTWH(0, 0, w, horizon)));
    paint.shader = null;

    // Draw the celestial body in the initial, centred viewport, rather than
    // far outside the visible part of the wide panorama.
    final position = night ? .64 : .34 + ((lighting.hour - 6) / 12).clamp(0.0, 1.0) * .30;
    final altitude = night ? .28 : warm ? .54 : .19 + .13 * ((lighting.hour - 12).abs() / 6).clamp(0.0, 1.0);
    final center = Offset(w * position, horizon * altitude);
    final radius = (horizon * (night ? .068 : .070 + heat * .027)).clamp(8.0, 32.0).toDouble();
    final halo = Rect.fromCircle(center: center, radius: radius * (night ? 3 : 4 + heat * 2));
    final haloColor = night ? const Color(0xffb6d9ff) : const Color(0xffffd76a);
    canvas.drawCircle(center, halo.width / 2, paint..shader = RadialGradient(
      colors: [haloColor.withValues(alpha: night ? .22 : .35 + heat * .27),
        haloColor.withValues(alpha: 0)]).createShader(halo));
    paint.shader = null;
    final random = math.Random(991);
    if (night) {
      for (var i = 0; i < 100; i++) {
        final at = Offset(random.nextDouble() * w, random.nextDouble() * horizon * .74);
        if ((at - center).distance < radius * 1.5) continue;
        final brightness = .24 + random.nextDouble() * .58;
        canvas.drawCircle(at, .45 + random.nextDouble() * .75,
          paint..color = const Color(0xffe3edff).withValues(alpha: brightness));
      }
      final moon = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
      final cut = Path()..addOval(Rect.fromCircle(center: center + Offset(radius * .44, -radius * .25), radius: radius * .90));
      canvas.drawPath(Path.combine(PathOperation.difference, moon, cut),
        paint..color = const Color(0xffeef2de));
    } else {
      final disk = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(center, radius, paint..shader = const RadialGradient(
        colors: [Color(0xfffffff0), Color(0xffffe498), Color(0xffffbf58)],
        stops: [0, .8, 1]).createShader(disk));
      paint.shader = null;
      if (heat > 0) {
        for (var i = 0; i < 12; i++) {
          final direction = Offset.fromDirection(i * math.pi / 6);
          final a = center + direction * radius * 1.16;
          final b = center + direction * radius * (1.7 + heat * .38);
          canvas.drawLine(a, b, paint..color = const Color(0xffffe3a2).withValues(alpha: heat * .28)
            ..strokeWidth = 1.5..strokeCap = StrokeCap.round);
        }
      }
    }
    // Soft, layered clouds; a hot day has fewer clouds and more golden haze.
    for (var i = 0; i < 16; i++) {
      final x = random.nextDouble() * w;
      final y = horizon * (.14 + random.nextDouble() * .42);
      final width = 35 + random.nextDouble() * 100;
      final height = 3 + random.nextDouble() * 10;
      if (!night && heat > .5 && i % 2 == 0) continue;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: width, height: height),
        paint..color = (night ? const Color(0xff94a9c4) : Colors.white)
          .withValues(alpha: night ? .055 : .11 - heat * .04));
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
    Color lit(Color day, Color dark, Color hot) =>
      night ? dark : Color.lerp(day, hot, heat)!;
    ridge(horizon, horizon * .36, lit(const Color(0xff9bb6ae), const Color(0xff536781), const Color(0xffb5b59b)), 29);
    ridge(horizon, horizon * .23, lit(const Color(0xff769d8c), const Color(0xff384f64), const Color(0xff9c9d70)), 74);
    ridge(horizon + 1, horizon * .13, lit(const Color(0xff527a60), const Color(0xff263f4d), const Color(0xff78804c)), 42);

    // Foreground meadow: distant fine grass, nearer textured blades and
    // occasional earthy highlights, without decorative UI or external assets.
    final grass = Rect.fromLTRB(0, horizon, w, h);
    canvas.drawRect(grass, paint..shader = LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [lit(const Color(0xff91a66b), const Color(0xff4b645b), const Color(0xffb4a16b)),
        lit(const Color(0xff657f43), const Color(0xff304d45), const Color(0xff8e8050)),
        lit(const Color(0xff324f2f), const Color(0xff152c33), const Color(0xff524a31))],
      stops: const [0, .30, 1]).createShader(grass));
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
  bool shouldRepaint(MeadowPainter old) => canopy != old.canopy || lighting != old.lighting;
}
