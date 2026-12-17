import 'package:flutter/material.dart';

/// Filled bookshelf for the offline library, following the active theme.
class LibraryShelfIcon extends StatelessWidget {
  const LibraryShelfIcon({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _LibraryShelfPainter(colors.primary, colors.onPrimary)),
    );
  }
}

class _LibraryShelfPainter extends CustomPainter {
  const _LibraryShelfPainter(this.color, this.detail);
  final Color color, detail;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final fill = Paint()..color = color;
    final line = Paint()..color = detail.withValues(alpha: .8)
      ..strokeWidth = 2..strokeCap = StrokeCap.round;
    void book(double x, double y, double w, double h) {
      canvas.drawRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h), const Radius.circular(2.5)), fill);
      canvas.drawLine(Offset(x + 3, y + 7), Offset(x + w - 3, y + 7), line);
      canvas.drawLine(Offset(x + 3, y + h - 8), Offset(x + w - 3, y + h - 8), line);
    }
    book(5, 7, 10, 31);
    book(18, 7, 10, 31);
    canvas.save();
    canvas.translate(36.5, 23);
    canvas.rotate(-.20944);
    canvas.translate(-36.5, -23);
    book(32, 8, 9, 30);
    canvas.restore();
    canvas.drawRRect(RRect.fromRectAndRadius(
      const Rect.fromLTWH(3, 41, 42, 3), const Radius.circular(1.5)), fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LibraryShelfPainter oldDelegate) =>
      color != oldDelegate.color || detail != oldDelegate.detail;
}
