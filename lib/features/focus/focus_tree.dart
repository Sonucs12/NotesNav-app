import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// One living oak, shared by the timer, the grove preview and a full plot.
/// Geometry is seeded, so the same branch/leaf survives every repaint.
class FocusTree extends StatefulWidget {
  const FocusTree({super.key, required this.progress, this.height = 100,
    this.health = 100, this.seed = 17, this.showGround = false});
  final double progress, height;
  final int health, seed;
  /// The countdown uses the original small meadow illustration beneath the oak.
  final bool showGround;

  @override
  State<FocusTree> createState() => _FocusTreeState();
}

class _FocusTreeState extends State<FocusTree> with SingleTickerProviderStateMixin {
  late final motion = AnimationController(vsync: this,
    duration: const Duration(milliseconds: 1350), value: 1);
  late double fromGrowth = widget.progress, toGrowth = widget.progress;
  late double fromHealth = widget.health.toDouble(), toHealth = widget.health.toDouble();
  double get phase => Curves.easeOutCubic.transform(motion.value);

  @override
  void didUpdateWidget(FocusTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress == oldWidget.progress && widget.health == oldWidget.health) return;
    final t = phase;
    fromGrowth = ui.lerpDouble(fromGrowth, toGrowth, t)!;
    fromHealth = ui.lerpDouble(fromHealth, toHealth, t)!;
    toGrowth = widget.progress;
    toHealth = widget.health.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.value = 1;
    } else {
      motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Semantics(label: 'Oak, ${(widget.progress * 100).round()}% grown, '
      '${widget.health}% health',
      child: SizedBox(height: widget.height, width: double.infinity,
        child: CustomPaint(painter: OakPainter(
          geometry: OakGeometry.forSeed(widget.seed),
          fromGrowth: fromGrowth, toGrowth: toGrowth,
          fromHealth: fromHealth, toHealth: toHealth, motion: motion,
          showGround: widget.showGround)))),
  );
}

/// Bounded, reusable geometry. A plot never constructs random trees inside paint.
class OakGeometry {
  OakGeometry._(int seed) {
    final random = math.Random(seed);
    Offset direction(double angle, double length) => Offset.fromDirection(angle, length);
    void branch(Offset start, double angle, double length, double width,
        double birth, int depth) {
      final end = start + direction(angle, length);
      final bend = (random.nextDouble() - .5) * length * .36;
      final control = Offset.lerp(start, end, .5)! + direction(angle + math.pi / 2, bend);
      branches.add(_Branch(start, control, end, width, birth, .12 + depth * .024));
      if (depth > 0) {
        final turn = .35 + random.nextDouble() * .38;
        branch(end, angle - turn, length * (.56 + random.nextDouble() * .13),
          width * .57, birth + .12, depth - 1);
        branch(end, angle + turn * .82, length * (.54 + random.nextDouble() * .15),
          width * .54, birth + .13, depth - 1);
        if (depth == 2 && random.nextBool()) {
          branch(end, angle + (random.nextDouble() - .5) * .28, length * .55,
            width * .45, birth + .16, depth - 1);
        }
      } else {
        clumps.add(_Foliage(end, 12 + random.nextDouble() * 8, birth + .09, random));
      }
    }

    const spine = [
      Offset(0, 0), Offset(-3, -23), Offset(1, -48), Offset(-2, -73),
      Offset(3, -96), Offset(-1, -115),
    ];
    for (var i = 0; i < spine.length - 1; i++) {
      final a = spine[i], b = spine[i + 1];
      branches.add(_Branch(a, Offset.lerp(a, b, .5)! + Offset(i.isEven ? -2 : 2, 0),
        b, [12.0, 9.4, 7.0, 4.5, 2.7][i], i * .052, .12));
    }
    branch(spine[1], -2.42, 36, 6.6, .10, 2);
    branch(spine[2], -.67, 46, 7.0, .14, 2);
    branch(spine[2], -2.27, 48, 6.2, .16, 2);
    branch(spine[3], -.85, 38, 5.0, .20, 2);
    branch(spine[3], -2.08, 37, 4.9, .22, 2);
    branch(spine[4], -1.14, 30, 3.6, .26, 2);
    branch(spine[4], -2.03, 27, 3.4, .28, 2);
    branch(spine.last, -math.pi / 2, 21, 2.3, .33, 2);

    // The very first pair of leaves gives an empty new plot a living seedling.
    clumps.add(_Foliage(const Offset(-10, -29), 7, .04, random));
    clumps.add(_Foliage(const Offset(9, -25), 6, .02, random));
    // The trunk and lower branches have living foliage from the beginning,
    // rather than looking bare until the final branch-tip clumps appear.
    clumps.add(_Foliage(const Offset(-16, -38), 12, .13, random));
    clumps.add(_Foliage(const Offset(14, -43), 12, .14, random));
    clumps.add(_Foliage(const Offset(-23, -55), 13, .18, random));
    clumps.add(_Foliage(const Offset(21, -61), 13, .20, random));
    clumps.add(_Foliage(const Offset(-8, -66), 12, .22, random));
    clumps.add(_Foliage(const Offset(7, -82), 12, .27, random));
    clumps.sort((a, b) => a.center.dy.compareTo(b.center.dy));
  }

  static final _cache = <int, OakGeometry>{};
  static OakGeometry forSeed(int seed) {
    final key = seed % 12;
    return _cache.putIfAbsent(key, () => OakGeometry._(key + 139));
  }

  final branches = <_Branch>[];
  final clumps = <_Foliage>[];
}

class _Branch {
  const _Branch(this.start, this.control, this.end, this.width, this.birth, this.span);
  final Offset start, control, end;
  final double width, birth, span;
}

class _Foliage {
  _Foliage(this.center, this.radius, this.birth, math.Random random)
      : shade = random.nextDouble(),
        survival = random.nextDouble(),
        leaves = List.generate(14, (i) {
          final angle = i * 2.399963 + random.nextDouble() * .28;
          final d = math.sqrt((i + .5) / 14) * radius;
          return _Leaf(Offset.fromDirection(angle, d), angle + random.nextDouble(),
            2.0 + random.nextDouble() * 2.3, random.nextDouble(), random.nextDouble());
        });
  final Offset center;
  final double radius, birth, shade, survival;
  final List<_Leaf> leaves;
}

class _Leaf {
  const _Leaf(this.offset, this.angle, this.size, this.tint, this.survival);
  final Offset offset;
  final double angle, size, tint, survival;
}

class OakPainter extends CustomPainter {
  OakPainter({required this.geometry, required this.fromGrowth, required this.toGrowth,
    required this.fromHealth, required this.toHealth, required this.motion,
    this.showGround = false})
      : super(repaint: motion);
  final OakGeometry geometry;
  final double fromGrowth, toGrowth, fromHealth, toHealth;
  final Animation<double> motion;
  final bool showGround;

  /// Original compact illustration's sun, grass islands, and ground flowers.
  /// Only the countdown enables it; full Grove scenery continues to use MeadowPainter.
  double _timerGround(Canvas canvas, Size size, double dry) {
    final scale = math.min(size.width / 210, size.height / 100);
    final paint = Paint()..isAntiAlias = true;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    void oval(double x, double y, double w, double h, Color color) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h),
        paint..color = color);
    }
    Color grass(Color color) => Color.lerp(color, const Color(0xffb57838), dry)!;
    oval(46, -21, 38, 38, const Color(0x26ffc967));
    oval(46, -21, 24, 24, const Color(0xffffd486));
    oval(-39, 25, 115, 25, grass(const Color(0xff408f80)));
    oval(37, 26, 120, 25, grass(const Color(0xff4ca58a)));
    oval(0, 32, 172, 24, grass(const Color(0xff206752)));
    for (final x in [-38.0, -30.0, 29.0, 47.0]) {
      oval(x, 34 + x % 5, 3, 3, const Color(0xfff5dc8e));
    }
    canvas.restore();
    return size.height / 2 + 35 * scale;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = Curves.easeOutCubic.transform(motion.value);
    final growth = ui.lerpDouble(fromGrowth, toGrowth, t)!.clamp(0.0, 1.0).toDouble();
    final health = ui.lerpDouble(fromHealth, toHealth, t)!.clamp(0.0, 100.0).toDouble();
    final dry = (1 - health / 100).clamp(0.0, 1.0).toDouble();
    final maturity = .20 + .80 * growth;
    final baseline = showGround ? _timerGround(canvas, size, dry) : size.height * .95;
    final treeHeight = showGround ? math.max(0.0, baseline - size.height * .06) : size.height;
    final scale = math.min(size.width / 205, treeHeight / 191) *
      (.55 + .45 * math.sqrt(growth));
    if (scale <= 0) return;

    canvas.save();
    canvas.translate(size.width / 2, baseline);
    canvas.scale(scale);
    final paint = Paint()..isAntiAlias = true;
    final shadow = Rect.fromCenter(center: const Offset(11, -1), width: 90, height: 14);
    canvas.drawOval(shadow, paint..shader = const RadialGradient(
      colors: [Color(0x480B1611), Color(0x000B1611)]).createShader(shadow));
    paint.shader = null;

    // Root flares ground the tree; long, tapered curved branches expose the
    // silhouette when foliage dries rather than replacing the tree.
    for (final side in [-1.0, 1.0]) {
      final root = Path()..moveTo(side * 4, -5)
        ..quadraticBezierTo(side * 8, -1, side * 20, 2)
        ..quadraticBezierTo(side * 8, 2, side * 3, 0)..close();
      canvas.drawPath(root, paint..color = const Color(0xff59402b));
    }
    for (final branch in geometry.branches) {
      final amount = ((maturity - branch.birth) / branch.span).clamp(0.0, 1.0).toDouble();
      if (amount <= 0) continue;
      final p = Offset.lerp(branch.start, branch.control, amount)!;
      final q = Offset.lerp(branch.control, branch.end, amount)!;
      final end = Offset.lerp(p, q, amount)!;
      final delta = end - branch.start;
      if (delta.distance < .05) continue;
      final normal = Offset(-delta.dy, delta.dx) / delta.distance;
      final width = branch.width * (.5 + .5 * math.sqrt(amount));
      final a = normal * (width * .5);
      final b = normal * (width * .18);
      final path = Path()..moveTo(branch.start.dx + a.dx, branch.start.dy + a.dy)
        ..quadraticBezierTo(p.dx + a.dx * .6, p.dy + a.dy * .6, end.dx + b.dx, end.dy + b.dy)
        ..lineTo(end.dx - b.dx, end.dy - b.dy)
        ..quadraticBezierTo(p.dx - a.dx * .6, p.dy - a.dy * .6,
          branch.start.dx - a.dx, branch.start.dy - a.dy)..close();
      final bounds = path.getBounds().inflate(.5);
      canvas.drawPath(path, paint..shader = const LinearGradient(
        begin: Alignment.centerLeft, end: Alignment.centerRight,
        colors: [Color(0xffa1845d), Color(0xff6b4932), Color(0xff3f2e24)],
        stops: [0, .45, 1]).createShader(bounds));
      paint.shader = null;
      if (width > 3.5) {
        final bark = Path()..moveTo(branch.start.dx + a.dx * .4, branch.start.dy + a.dy * .4)
          ..quadraticBezierTo(p.dx + a.dx * .25, p.dy + a.dy * .25,
            end.dx + b.dx * .35, end.dy + b.dy * .35);
        canvas.drawPath(bark, paint..style = PaintingStyle.stroke
          ..strokeWidth = .6..color = const Color(0x77503726));
        paint.style = PaintingStyle.fill;
      }
    }

    // A dry tree loses individual clumps and leaves using stable ranks. The
    // remaining canopy shifts from cool deep greens to warm, weathered ochre.
    for (final clump in geometry.clumps) {
      final grown = ((maturity - clump.birth) / .17).clamp(0.0, 1.0).toDouble();
      if (grown <= 0 || clump.survival < dry * .42) continue;
      final r = clump.radius * grown * (1 - dry * .27);
      final center = clump.center + Offset(0, dry * 4);
      final shaded = Color.lerp(const Color(0xff254c2b), const Color(0xff856340), dry)!;
      final lit = Color.lerp(const Color(0xff8eae59), const Color(0xffc2a276), dry)!;
      final base = Color.lerp(shaded, lit, .16 + clump.shade * .36)!;
      final points = List.generate(8, (i) {
        final angle = i * math.pi / 4;
        return center + Offset(math.cos(angle) * r * (i.isEven ? 1 : .82),
          math.sin(angle) * r * .76 * (i.isEven ? .91 : 1));
      });
      final first = Offset.lerp(points.last, points.first, .5)!;
      final shape = Path()..moveTo(first.dx, first.dy);
      for (var i = 0; i < points.length; i++) {
        final point = points[i];
        final next = Offset.lerp(point, points[(i + 1) % points.length], .5)!;
        shape.quadraticBezierTo(point.dx, point.dy, next.dx, next.dy);
      }
      shape.close();
      canvas.drawPath(shape, paint..color = base.withValues(alpha: .84 - dry * .23));
      for (final leaf in clump.leaves) {
        if (leaf.survival < dry * .68) continue;
        final at = center + leaf.offset * grown * (1 - dry * .18);
        final tone = Color.lerp(shaded, lit, .24 + leaf.tint * .72)!;
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(leaf.angle + dry * .38);
        final h = leaf.size * grown * (1 - dry * .22);
        final leafPath = Path()..moveTo(-h, 0)
          ..quadraticBezierTo(-h * .2, -h * .63, h, 0)
          ..quadraticBezierTo(h * .22, h * .56, -h, 0)..close();
        canvas.drawPath(leafPath, paint..color = tone);
        canvas.restore();
      }
    }

    // The same seeded leaves that disappear from the canopy fall to the
    // ground. Their resting positions are deterministic, so reopening the
    // screen shows the fallen leaves without a perpetual animation or writes.
    final previousDry = (1 - fromHealth / 100).clamp(0.0, 1.0).toDouble();
    final targetDry = (1 - toHealth / 100).clamp(0.0, 1.0).toDouble();
    var landed = 0;
    var leafIndex = 0;
    for (final clump in geometry.clumps) {
      final grown = ((maturity - clump.birth) / .17).clamp(0.0, 1.0).toDouble();
      for (final leaf in clump.leaves) {
        final index = leafIndex++;
        if (grown <= .16 || landed >= 48) continue;
        final threshold = math.min(clump.survival / .42, leaf.survival / .68);
        if (dry <= threshold) continue;
        // Spread around the roots and vary depth/rotation without randomness
        // inside paint. Keep all leaves inside the available ground area.
        final x = math.sin(index * 2.399963) * (15 + index % 39);
        final y = 1.0 + (index * 7 % 8);
        final rest = Offset(x, y);
        final start = clump.center + leaf.offset * grown;
        var fall = 1.0;
        if (targetDry > previousDry && threshold >= previousDry && motion.value < 1) {
          final detach = ((threshold - previousDry) / (targetDry - previousDry)).clamp(0.0, .98).toDouble();
          fall = ((t - detach) / (1 - detach)).clamp(0.0, 1.0).toDouble();
        }
        final at = Offset(
          ui.lerpDouble(start.dx, rest.dx, fall)! + math.sin(fall * math.pi * 3) * 5 * (1 - fall),
          ui.lerpDouble(start.dy, rest.dy, fall * fall)!,
        );
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(leaf.angle + fall * (index.isEven ? 3.2 : -3.2));
        final h = (leaf.size * grown).clamp(1.5, 4.0).toDouble();
        final shape = Path()..moveTo(-h, 0)
          ..quadraticBezierTo(0, -h * .8, h, 0)
          ..quadraticBezierTo(0, h * .6, -h, 0)..close();
        canvas.drawPath(shape, paint..color = Color.lerp(
          const Color(0xffbb934d), const Color(0xff80552e), leaf.tint)!);
        canvas.drawLine(Offset(-h * .65, 0), Offset(h * .65, 0),
          paint..color = const Color(0xff684c2f)..strokeWidth = .35);
        canvas.restore();
        landed++;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(OakPainter old) => old.geometry != geometry ||
      old.fromGrowth != fromGrowth || old.toGrowth != toGrowth ||
      old.fromHealth != fromHealth || old.toHealth != toHealth || old.motion != motion ||
      old.showGround != showGround;
}
