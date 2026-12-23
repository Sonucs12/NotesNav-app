import 'package:flutter/material.dart';

/// Shared app-header wordmark. Keep the logo size and typography identical
/// on the home and sign-in screens; colors follow the surrounding theme.
class NotesNavBrand extends StatelessWidget {
  const NotesNavBrand({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 0,
    children: [
      const NotesNavLogo(size: 32),
      Flexible(
        child: Text(
          'NotesNav',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 20,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// Vector rendition of NotesNav's `public/logo.svg` (open book with gradient pages).
class NotesNavLogo extends StatelessWidget {
  const NotesNavLogo({super.key, this.size = 26});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: const _NotesNavLogoPainter(),
    );
  }
}

class _NotesNavLogoPainter extends CustomPainter {
  const _NotesNavLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 128.0;
    canvas.save();
    canvas.scale(s, s);

    final pagePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xE64285F4), Color(0xE61E40AF)],
      ).createShader(const Rect.fromLTWH(20, 24, 88, 80));

    final leftPage = Path()
      ..moveTo(20, 40)
      ..quadraticBezierTo(20, 24, 32, 24)
      ..lineTo(60, 24)
      ..lineTo(60, 104)
      ..lineTo(32, 104)
      ..quadraticBezierTo(20, 104, 20, 92)
      ..close();
    canvas.drawPath(leftPage, pagePaint);

    final rightPage = Path()
      ..moveTo(108, 40)
      ..quadraticBezierTo(108, 24, 96, 24)
      ..lineTo(68, 24)
      ..lineTo(68, 104)
      ..lineTo(96, 104)
      ..quadraticBezierTo(108, 104, 108, 92)
      ..close();
    canvas.drawPath(rightPage, pagePaint);

    canvas.drawRect(
      const Rect.fromLTWH(62, 24, 4, 80),
      Paint()..color = const Color(0xFF1E40AF),
    );

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    for (final (y, x2) in [(40.0, 56.0), (56.0, 52.0), (72.0, 56.0), (88.0, 52.0)]) {
      canvas.drawLine(Offset(28, y), Offset(x2, y), linePaint);
    }
    for (final (y, x1) in [(40.0, 72.0), (56.0, 76.0), (72.0, 72.0), (88.0, 76.0)]) {
      canvas.drawLine(Offset(x1, y), Offset(100, y), linePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
