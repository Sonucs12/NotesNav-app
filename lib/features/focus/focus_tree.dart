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
            duration: const Duration(milliseconds: 1300), curve: Curves.easeOut,
            tween: Tween<double>(begin: 0, end: 1),
            builder: (_, t, __) => CustomPaint(painter: _Leaves(health, count, effect, t, viewportWidth, skyInset))),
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
      if (dry > .15) {
        for (final side in [-1.0, 1.0]) {
          canvas.drawLine(Offset(0, -trunk * .49), Offset(side * 15, -trunk * .85),
            Paint()..strokeWidth = 2..color = const Color(0xffa66c43));
        }
      }
      canvas.drawPath(Path()..moveTo(-3, 0)..lineTo(-1, -trunk)
        ..lineTo(1, -trunk)..lineTo(3, 0)..close(), paint..color = const Color(0xffbd8153));
      oval(-crown * .62, -trunk + 2, crown * 1.32, crown, shade);
      oval(crown * .62, -trunk, crown * 1.36, crown * 1.1, 0xff39b77e);
      if (stage > .15) {
        oval(0, -trunk - crown * .55, crown * 1.55, crown * 1.56, 0xff69cf88);
        oval(-crown * .22, -trunk - crown, crown * .78, crown * .46, 0xffa8e995);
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
      for (var i = 0; i < (dry * 18).ceil(); i++) {
        final x = ((i * 43) % 115).toDouble() - 57;
        final t = (time * 1.5 - i * .025).clamp(0.0, 1.0).toDouble();
        canvas.save();
        canvas.translate(x + 6 * math.sin(t * 7 + i), -12.0 + t * (45 + i % 8));
        canvas.rotate(i.toDouble() + t * 4.0);
        oval(0, 0, 6, 2.8, 0xffe9ad52);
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
