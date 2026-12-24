import 'package:flutter/material.dart';

enum ToolKind { studio, search, extension, focus, workspace }

class ToolIllustration extends StatelessWidget {
  const ToolIllustration({super.key, required this.kind, this.width = 108, this.height = 100});
  final ToolKind kind;
  final double width, height;

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: SizedBox(
    width: width, height: height,
    child: CustomPaint(painter: _ToolPainter(kind, Theme.of(context).colorScheme)),
  ));
}

class _ToolPainter extends CustomPainter {
  const _ToolPainter(this.kind, this.colors);
  final ToolKind kind;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 120).clamp(0.0, size.height / 104).toDouble();
    canvas.save();
    canvas.translate((size.width - 120 * scale) / 2, (size.height - 104 * scale) / 2);
    canvas.scale(scale);
    final accent = switch (kind) {
      ToolKind.studio => colors.primary,
      ToolKind.search => colors.tertiary,
      ToolKind.focus => colors.primary,
      ToolKind.extension => colors.secondary,
      ToolKind.workspace => colors.secondary,
    };
    final ink = colors.onSurface;
    final p = Paint()..isAntiAlias = true;
    void fill(Rect r, Color color, [double radius = 8]) {
      p..color = color..style = PaintingStyle.fill;
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), p);
    }
    void border(Rect r, [double radius = 8]) {
      p..color = colors.outlineVariant..style = PaintingStyle.stroke..strokeWidth = 1;
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), p);
      p.style = PaintingStyle.fill;
    }
    void line(double x, double y, double x2, double y2, Color color, [double width = 2]) {
      p..color = color..style = PaintingStyle.stroke..strokeWidth = width..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(x,y), Offset(x2,y2), p);
      p.style = PaintingStyle.fill;
    }
    void circle(double x, double y, double radius, Color color, {bool outline = false}) {
      p.color = color;
      p.style = outline ? PaintingStyle.stroke : PaintingStyle.fill;
      p.strokeWidth = 2;
      canvas.drawCircle(Offset(x,y), radius, p);
      p.style = PaintingStyle.fill;
    }
    void text(String value, double x, double y, Color color, double fontSize) {
      final painter = TextPainter(text: TextSpan(text: value, style: TextStyle(
        color: color, fontSize: fontSize, fontWeight: FontWeight.w700, letterSpacing: 0)),
        textDirection: TextDirection.ltr)..layout();
      painter.paint(canvas, Offset(x,y));
      painter.dispose();
    }
    void document(Rect rect, {bool label = false}) {
      fill(rect, colors.surface, 7); border(rect, 7);
      line(rect.left + 9, rect.top + 12, rect.right - 9, rect.top + 12, accent, 3);
      for (final offset in [23.0, 31.0, 39.0]) {
        if (offset > rect.height - 8) continue;
        line(rect.left + 9, rect.top + offset, rect.right - (offset == 39 && rect.width > 42 ? 22 : 9),
          rect.top + offset, colors.outlineVariant, 2.5);
      }
      if (label) {
        fill(Rect.fromLTWH(rect.left + 9, rect.bottom - 23, 30, 15), colors.error, 4);
        text('PDF', rect.left + 13, rect.bottom - 21, colors.onError, 9);
      }
    }
    circle(60, 52, 48, accent.withValues(alpha: .11));
    switch (kind) {
      case ToolKind.focus:
        fill(const Rect.fromLTWH(51, 10, 18, 8), accent);
        line(60, 18, 60, 24, accent, 5);
        line(82, 33, 88, 26, accent, 6);
        circle(60, 57, 35, accent);
        circle(60, 57, 30, colors.surface);
        canvas.drawArc(const Rect.fromLTWH(36, 33, 48, 48), -1.57, 4.6, true,
          Paint()..color = accent.withValues(alpha: .19));
        line(60, 57, 74, 42, ink, 4);
        circle(60, 57, 4, accent);
      case ToolKind.studio:
        document(const Rect.fromLTWH(22, 13, 60, 77), label: true);
        canvas.save();
        canvas.translate(87, 55); canvas.rotate(.65);
        fill(const Rect.fromLTWH(-5, -23, 10, 40), accent, 3);
        final tip = Path()..moveTo(-5,17)..lineTo(5,17)..lineTo(0,25)..close();
        p..color = ink..style = PaintingStyle.fill; canvas.drawPath(tip,p);
        canvas.restore();
        line(93, 18, 93, 30, accent, 2); line(87, 24, 99, 24, accent, 2);
        break;
      case ToolKind.search:
        fill(const Rect.fromLTWH(11, 15, 83, 65), colors.surface, 9);
        border(const Rect.fromLTWH(11, 15, 83, 65), 9);
        for (final x in [19.0,25.0,31.0]) { circle(x, 23, 1.6, colors.outline); }
        line(39,23,82,23,colors.outlineVariant,3);
        circle(43, 49, 16, accent, outline: true);
        line(27,49,59,49,accent,1.5); line(43,33,43,65,accent,1.5);
        document(const Rect.fromLTWH(70, 39, 38, 53), label: false);
        circle(65, 77, 12, colors.surface); circle(65,77,9,accent,outline:true);
        line(72,84,83,95,accent,4);
        break;
      case ToolKind.workspace:
        // Folder and two documents, using the same theme-aware drawing helpers.
        fill(const Rect.fromLTWH(15, 24, 39, 20), accent, 6);
        fill(const Rect.fromLTWH(15, 32, 90, 53), accent, 8);
        document(const Rect.fromLTWH(29, 17, 40, 55));
        document(const Rect.fromLTWH(59, 23, 34, 49));
        fill(const Rect.fromLTWH(15, 51, 90, 36), colors.secondaryContainer, 8);
        border(const Rect.fromLTWH(15, 51, 90, 36), 8);
        line(33, 68, 61, 68, colors.onSecondaryContainer, 3);
        circle(84, 69, 10, accent);
        line(80, 69, 83, 72, colors.onSecondary, 2);
        line(83, 72, 88, 66, colors.onSecondary, 2);
        break;
      case ToolKind.extension:
        fill(const Rect.fromLTWH(10, 15, 100, 75), colors.surface, 9);
        border(const Rect.fromLTWH(10, 15, 100, 75), 9);
        for (final x in [18.0,24.0,30.0]) { circle(x, 24, 1.6, colors.outline); }
        line(38,24,100,24,colors.outlineVariant,3);
        fill(const Rect.fromLTWH(18,34,46,13), colors.surfaceContainerHighest,5);
        fill(const Rect.fromLTWH(25,51,39,13), accent.withValues(alpha: .16),5);
        fill(const Rect.fromLTWH(18,68,46,12), colors.surfaceContainerHighest,5);
        line(23,39,53,39,colors.outline,1.5); line(30,56,56,56,accent,1.5);
        document(const Rect.fromLTWH(70,33,32,49));
        circle(84,81,13,accent);
        text('PDF',73,76,kind == ToolKind.extension ? colors.onSecondary : colors.onPrimary,9);
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToolPainter oldDelegate) =>
    oldDelegate.kind != kind || oldDelegate.colors != colors;
}
