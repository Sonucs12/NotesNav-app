import 'dart:math' as math;

import 'package:flutter/material.dart';

class FocusTree extends StatelessWidget {
  const FocusTree({super.key, required this.progress, this.count = 1, this.height = 100});
  final double progress, height;
  final int count;

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: Semantics(
    label: count > 1 ? 'Your grove of $count trees' : 'Tree growth ${(progress * 100).round()} percent',
    child: SizedBox(height: height, width: double.infinity,
      child: TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 700), curve: Curves.easeOut,
        tween: Tween(end: progress),
        builder: (_, growth, __) => CustomPaint(painter: _Grove(growth, count)),
      )),
  ));
}

class _Grove extends CustomPainter {
  const _Grove(this.growth, this.count);
  final double growth;
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 210, size.height / 100);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    final paint = Paint()..isAntiAlias = true;
    void oval(double x, double y, double w, double h, int color) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          paint..color = Color(color));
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
      final crown = 5 + 20 * stage;
      canvas.drawPath(Path()..moveTo(-3, 0)..lineTo(-1, -trunk)
        ..lineTo(1, -trunk)..lineTo(3, 0)..close(), paint..color = const Color(0xffbd8153));
      oval(-crown * .62, -trunk + 2, crown * 1.32, crown, shade);
      oval(crown * .62, -trunk, crown * 1.36, crown * 1.1, 0xff39b77e);
      if (stage > .15) {
        oval(0, -trunk - crown * .55, crown * 1.55, crown * 1.56, 0xff69cf88);
        oval(-crown * .22, -trunk - crown, crown * .78, crown * .46, 0xffa8e995);
      }
      if (stage > .72) {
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
    tree(0, 35, 1, growth, 0xff239d70);
    for (final x in [-38.0, -30.0, 29.0, 47.0]) {
      oval(x, 34 + x % 5, 3, 3, 0xfff5dc8e);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Grove old) => growth != old.growth || count != old.count;
}
