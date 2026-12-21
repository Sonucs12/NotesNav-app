import 'dart:math' as math;

import 'package:flutter/material.dart';

class FocusTree extends StatelessWidget {
  const FocusTree({super.key, required this.progress, this.count = 1, this.height = 100,
    this.health = 100, this.landscape = false, this.skyInset = 0, this.viewportWidth, this.effect});
  final double progress, height;
  final double? viewportWidth;
  final double skyInset;
  final int count, health;
  final bool landscape;
  final String? effect;

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: Semantics(
    label: count == 0 ? 'An empty meadow' : count > 1 ? 'Your grove of $count trees' : 'Tree growth ${(progress * 100).round()} percent',
    child: SizedBox(height: height, width: double.infinity,
      child: Stack(fit: StackFit.expand, children: [
        RepaintBoundary(child: CustomPaint(painter: _Grove(progress, count, health, landscape, viewportWidth, skyInset))),
        if (effect != null || (health < 90 && count > 0))
          TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 1800), curve: Curves.linear,
            tween: Tween<double>(begin: 0, end: 1),
            builder: (_, t, __) => RepaintBoundary(child: CustomPaint(
              painter: _Leaves(health, count, effect, t, viewportWidth, skyInset)))),
      ]),
    ),
  ));
}

class _Grove extends CustomPainter {
  const _Grove(this.growth, this.count, this.health, this.landscape, this.viewportWidth, this.skyInset);
  final double? viewportWidth;
  final double skyInset;
  final int health;
  final bool landscape;
  final double growth;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min((viewportWidth ?? size.width) / 210, (size.height - skyInset) / 100);
    final dry = ((90 - health) / 75).clamp(0.0, 1.0).toDouble();
    final paint = Paint()..isAntiAlias = true;
    if (landscape) {
      final sky = Offset.zero & size;
      canvas.drawRect(sky, Paint()..shader = LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [const Color(0xff123443), Color.lerp(const Color(0xff74c7ae),
          const Color(0xffe6aa69), dry)!],
      ).createShader(sky));
      for (var i = 0; i < 16; i++) {
        canvas.drawCircle(Offset(size.width * ((i * 31) % 97) / 97,
          size.height * ((i * 13) % 36) / 100), i.isEven ? 1.2 : .7,
          paint..color = const Color(0x99ffffff));
      }
      for (var i = 0; i < 3; i++) {
        final y = skyInset + (size.height - skyInset) * (.58 + .115 * i);
        final hill = Path()..moveTo(0, y)
          ..quadraticBezierTo(size.width * .24, y - 32, size.width * .48, y)
          ..quadraticBezierTo(size.width * .82, y + 26, size.width, y - 15)
          ..lineTo(size.width, size.height)..lineTo(0, size.height)..close();
        canvas.drawPath(hill, paint..color = Color.lerp(
          const [Color(0xff518e81), Color(0xff357964), Color(0xff195643)][i],
          const Color(0xff966b42), dry)!);
      }
    }
    canvas.save();
    canvas.translate(size.width / 2, (size.height + skyInset) / 2);
    canvas.scale(scale);
    void oval(double x, double y, double w, double h, int color) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          paint..color = ((color >> 8) & 255) > ((color >> 16) & 255)
              ? Color.lerp(Color(color), const Color(0xffb57838), dry)! : Color(color));
    }
    oval(46, -21, 38, 38, 0x26ffc967);
    oval(46, -21, 24, 24, 0xffffd486);
    oval(-39, 25, 115, 25, 0xff408f80);
    oval(37, 26, 120, 25, 0xff4ca58a);
    oval(0, 32, 172, 24, 0xff206752);
    void tree(double x, double y, double factor, double stage, int shade) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(factor);
      oval(0, 1, 36, 7, 0x4205342a);
      final trunk = 12 + stage * 35;
      final crown = (5 + 20 * stage) * (1 - .68 * dry);
      final bark = Paint()
        ..color = const Color(0xff986242)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(Path()
        ..moveTo(0, -2)
        ..cubicTo(-2, -trunk * .34, 2, -trunk * .72, 0, -trunk),
        bark..strokeWidth = 5.2);
      for (final side in [-1.0, 1.0]) {
        final branchY = -trunk * (side < 0 ? .62 : .72);
        final branchX = side * crown * .86;
        canvas.drawPath(Path()
          ..moveTo(0, branchY + 7)
          ..quadraticBezierTo(side * crown * .45, branchY - 2,
            branchX, branchY - crown * .35),
          bark..strokeWidth = 2.7);
      }
      final leafGreen = Color.lerp(const Color(0xff267c58),
        const Color(0xffad864b), dry)!;
      final leafLight = Color.lerp(const Color(0xff67bb77),
        const Color(0xffc2a165), dry)!;
      if (stage > .12 && crown > 2) {
        for (var leaf = 0; leaf < 24; leaf++) {
          final angle = leaf * 2.399963229728653;
          final radius = math.sqrt((leaf + .5) / 24);
          final cx = math.cos(angle) * crown * .99 * radius;
          final cy = -trunk - crown * .30 +
            math.sin(angle) * crown * .65 * radius;
          if (dry > .12 && leaf % 7 < (dry * 6).round()) continue;
          final leafPaint = Paint()..color =
            leaf.isEven ? leafGreen : leafLight;
          canvas.save();
          canvas.translate(cx, cy);
          canvas.rotate(angle * .35);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero,
            width: math.max(2.4, crown * .29),
            height: math.max(1.5, crown * .16)), leafPaint);
          canvas.restore();
        }
      }
      if (stage > .72 && health >= 85) {
        oval(-12, -trunk + 1, 5, 5, 0xffffdc82);
        oval(9, -trunk - 11, 6, 6, 0xffffc86c);
        if (stage >= .99) oval(17, -trunk + 4, 5, 5, 0xffffdc82);
      }
      canvas.restore();
    }
    for (var i = 1; i < math.min(count, 9); i++) {
      final side = i.isOdd ? -1.0 : 1.0;
      final tier = (i - 1) ~/ 2;
      tree(side * [44, 72, 25, 59][tier], [28.0, 24.0, 18.0, 34.0][tier],
        [.77, .56, .6, .38][tier], 1, 0xff208369);
    }
    if (count > 0) tree(0, 35, 1, growth, 0xff239d70);
    for (final x in [-38.0, -30.0, 29.0, 47.0]) {
      oval(x, 34 + x % 5, 3, 3, 0xfff5dc8e);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Grove old) => growth != old.growth || count != old.count ||
      health != old.health || landscape != old.landscape || viewportWidth != old.viewportWidth || skyInset != old.skyInset;
}

class _Leaves extends CustomPainter {
  const _Leaves(this.health, this.count, this.effect, this.time, this.viewportWidth, this.skyInset);
  final double? viewportWidth;
  final double skyInset;
  final int health, count;
  final String? effect;
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final dry = ((90 - health) / 75).clamp(0.0, 1.0).toDouble();
    final paint = Paint();
    void oval(double x, double y, double w, double h, int color) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h), paint..color = Color(color));
    }
    canvas.save();
    canvas.translate(size.width / 2, (size.height + skyInset) / 2);
    canvas.scale(math.min((viewportWidth ?? size.width) / 210, (size.height - skyInset) / 100));
    if (count > 0 && dry > 0) {
      final falling = (dry * 13).ceil();
      for (var i = 0; i < falling; i++) {
        final delay = i * .035;
        final phase = ((time - delay) / (1 - delay)).clamp(0.0, 1.0).toDouble();
        if (phase <= 0) continue;
        final seed = i * 2.399963229728653;
        final startX = math.cos(seed) * (7 + i % 18);
        final startY = -22.0 - (i * 11 % 22);
        final groundY = 32.0 + i % 4;
        // Acceleration keeps the leaf near its branch before it settles.
        final y = math.min(groundY, startY + (groundY - startY) * phase * phase);
        final drift = math.sin(phase * 9 + seed) * 2.2 + phase * (i.isEven ? 3 : -3);
        canvas.save();
        canvas.translate(startX + drift, y);
        canvas.rotate(seed + phase * 2);
        oval(0, 0, 5.2, 2.5, i.isEven ? 0xffd99648 : 0xffe9ad52);
        canvas.restore();
      }
    }
    if (effect != null && time < 1) {
      for (var i = 0; i < 26; i++) {
        final t = (time * 1.8 - i * .03);
        if (t <= 0 || t >= 1) continue;
        final x = ((i * 37) % 158).toDouble() - 79;
        if (effect == 'water') {
          oval(x, -46.0 + t * 80, 2.2, 6, 0xff97e8ff);
        } else {
          oval(x, 32.0 - t * 60, 3.5, 3.5, 0xffffdd72);
        }
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Leaves old) => count != old.count ||
      health != old.health || time != old.time || effect != old.effect || viewportWidth != old.viewportWidth || skyInset != old.skyInset;
}
