import 'package:flutter/material.dart';

/// Small vector Google G for the sign-in button; no image dependency.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: const _GoogleLogoPainter(),
  );
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final paint = Paint()..isAntiAlias = true;

    final yellow = Path()
      ..moveTo(6.3, 14.69)
      ..cubicTo(4.83, 17.45, 4, 20.63, 4, 24)
      ..cubicTo(4, 27.25, 4.79, 30.32, 6.18, 33.03)
      ..lineTo(12.7, 28.01)
      ..cubicTo(12.24, 26.76, 12, 25.4, 12, 24)
      ..cubicTo(12, 22.42, 12.31, 20.9, 12.87, 19.51)
      ..close();
    canvas.drawPath(yellow, paint..color = const Color(0xFFFBBC05));

    final red = Path()
      ..moveTo(6.3, 14.69)
      ..lineTo(12.87, 19.51)
      ..cubicTo(14.65, 15.1, 18.96, 12, 24, 12)
      ..cubicTo(27.06, 12, 29.84, 13.15, 31.96, 15.04)
      ..lineTo(37.62, 9.38)
      ..cubicTo(34.05, 6.05, 29.27, 4, 24, 4)
      ..cubicTo(16.32, 4, 9.66, 8.34, 6.3, 14.69)
      ..close();
    canvas.drawPath(red, paint..color = const Color(0xFFEA4335));

    final green = Path()
      ..moveTo(24, 44)
      ..cubicTo(29.17, 44, 33.86, 42.02, 37.41, 38.81)
      ..lineTo(31.22, 33.57)
      ..cubicTo(29.21, 35.09, 26.71, 36, 24, 36)
      ..cubicTo(18.79, 36, 14.36, 32.67, 12.7, 28.01)
      ..lineTo(6.18, 33.03)
      ..cubicTo(9.5, 39.53, 16.23, 44, 24, 44)
      ..close();
    canvas.drawPath(green, paint..color = const Color(0xFF34A853));

    final blue = Path()
      ..moveTo(43.61, 20.46)
      ..lineTo(43.5, 20)
      ..lineTo(24, 20)
      ..lineTo(24, 28)
      ..lineTo(35.3, 28)
      ..cubicTo(34.51, 30.24, 33.07, 32.18, 31.22, 33.57)
      ..lineTo(37.41, 38.81)
      ..cubicTo(41.5, 35, 44, 30, 44, 24)
      ..cubicTo(44, 22.66, 43.86, 21.36, 43.61, 20.46)
      ..close();
    canvas.drawPath(blue, paint..color = const Color(0xFF4285F4));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
