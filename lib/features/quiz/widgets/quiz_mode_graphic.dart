import 'package:flutter/material.dart';

/// Lightweight, theme-aware vector art, drawn without network or image assets.
class QuizModeGraphic extends StatelessWidget {
  const QuizModeGraphic({super.key, required this.isFun, required this.accent});
  final bool isFun;
  final Color accent;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 116, height: 76,
    child: RepaintBoundary(child: CustomPaint(
      painter: _ModePainter(isFun, accent, Theme.of(context).colorScheme.surface),
    )),
  );
}

class _ModePainter extends CustomPainter {
  const _ModePainter(this.fun, this.accent, this.surface);
  final bool fun;
  final Color accent, surface;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 116, size.height / 76);
    Paint fill(Color c) => Paint()..color = c;
    Paint line(Color c, [double width = 1.8]) => Paint()
      ..color = c..style = PaintingStyle.stroke..strokeWidth = width
      ..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    void segment(double x, double y, double x2, double y2, Color c, [double w = 1.8]) =>
        canvas.drawLine(Offset(x, y), Offset(x2, y2), line(c, w));
    void star(double x, double y, Color c) {
      final p = Path()..moveTo(x, y-5)..lineTo(x+2, y-2)..lineTo(x+5, y)
        ..lineTo(x+2,y+2)..lineTo(x,y+5)..lineTo(x-2,y+2)
        ..lineTo(x-5,y)..lineTo(x-2,y-2)..close();
      canvas.drawPath(p, fill(c));
    }
    canvas.drawCircle(const Offset(56,38), 35, fill(accent.withValues(alpha: .10)));
    canvas.drawCircle(const Offset(56,38), 30, line(accent.withValues(alpha: .23), 1));
    if (fun) {
      final card = RRect.fromRectAndRadius(const Rect.fromLTWH(24,15,65,47), const Radius.circular(9));
      canvas.drawRRect(card, fill(Color.alphaBlend(accent.withValues(alpha:.18), surface)));
      canvas.drawRRect(card, line(accent));
      canvas.drawCircle(const Offset(56,38), 18, fill(accent));
      final ink = const Color(0xFF59421C);
      for (final x in [49.0,63.0]) {
        final eye = Path()..moveTo(x-3,35)..quadraticBezierTo(x,30,x+3,35);
        canvas.drawPath(eye, line(ink,2));
      }
      canvas.drawPath(Path()..moveTo(48,40)..quadraticBezierTo(56,52,65,40)
        ..close(), fill(ink));
      canvas.drawCircle(const Offset(88,58), 11, fill(const Color(0xFF168A66)));
      canvas.drawPath(Path()..moveTo(83,58)..lineTo(87,62)..lineTo(94,54),line(Colors.white,2));
      star(13,16,accent); star(100,13,accent);
      star(18,59,const Color(0xFFA78BFA));
    } else {
      canvas.save();
      canvas.translate(49,37); canvas.rotate(-.10); canvas.translate(-49,-37);
      final paper = RRect.fromRectAndRadius(const Rect.fromLTWH(30,9,43,57), const Radius.circular(6));
      canvas.drawRRect(paper, fill(Color.alphaBlend(accent.withValues(alpha:.16),surface)));
      canvas.drawRRect(paper,line(accent));
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(42,5,20,9),
        const Radius.circular(3)),fill(accent));
      for (final y in [24.0,36.0,48.0]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(37,y,7,7),
          const Radius.circular(1.5)),line(accent,1.2));
        canvas.drawPath(Path()..moveTo(38,y+3)..lineTo(40,y+5)..lineTo(44,y),line(accent,1.2));
        segment(49,y+3,64,y+3,accent.withValues(alpha:.65));
      }
      canvas.restore();
      canvas.drawCircle(const Offset(83,53),15,fill(surface));
      canvas.drawCircle(const Offset(83,53),15,line(accent,2));
      segment(83,44,83,53,accent,2); segment(83,53,89,57,accent,2);
      segment(79,34,87,34,accent,2);
      star(16,18,accent.withValues(alpha:.8)); star(101,23,accent.withValues(alpha:.8));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ModePainter old) =>
      old.fun != fun || old.accent != accent || old.surface != surface;
}
