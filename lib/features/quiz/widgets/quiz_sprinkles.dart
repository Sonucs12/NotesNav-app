import 'dart:math' as math;

import 'package:flutter/material.dart';

const _sprinkleColors = [
  Color(0xFF10B981),
  Color(0xFF3B82F6),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFF06B6D4),
  Color(0xFFF43F5E),
  Color(0xFFFBBF24),
  Color(0xFF6366F1),
  Color(0xFF14B8A6),
  Color(0xFFFB923C),
];

enum _Shape { rect, circle, ribbon }

class _Particle {
  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.w,
    required this.h,
    required this.color,
    required this.gravity,
    required this.rot,
    required this.rs,
    required this.wobble,
    required this.ws,
    required this.shape,
  });

  double x;
  double y;
  double vx;
  double vy;
  final double w;
  final double h;
  final Color color;
  final double gravity;
  double rot;
  final double rs;
  double wobble;
  final double ws;
  final _Shape shape;
}

/// Confetti burst overlay matching the web app's `<Sprinkles />` effect
/// (particles launch from bottom-left and bottom-right corners).
class QuizSprinklesOverlay extends StatefulWidget {
  const QuizSprinklesOverlay({
    super.key,
    required this.burstKey,
    this.quantity = 48,
    this.duration = const Duration(milliseconds: 2200),
  });

  /// Increment or change this value to trigger a new burst.
  final int burstKey;
  final int quantity;
  final Duration duration;

  @override
  State<QuizSprinklesOverlay> createState() => _QuizSprinklesOverlayState();
}

class _QuizSprinklesOverlayState extends State<QuizSprinklesOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _rng = math.Random();
  List<_Particle> _particles = const [];
  Size _lastSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration)
      ..addListener(_step)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _particles = const []);
        }
      });
  }

  @override
  void didUpdateWidget(QuizSprinklesOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.burstKey != oldWidget.burstKey && widget.burstKey > 0) {
      _spawn(_lastSize);
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _rand(double min, double range) => min + _rng.nextDouble() * range;

  void _spawn(Size size) {
    final w = size.width > 0 ? size.width : 400.0;
    final h = size.height > 0 ? size.height : 700.0;
    final list = <_Particle>[];
    for (var i = 0; i < widget.quantity; i++) {
      final isLeft = i % 2 == 0;
      final angle = _rand(60, 26) * (math.pi / 180);
      final speed = _rand(18, 16) * (h / 700).clamp(0.8, 1.35);
      final vx = math.cos(angle) * speed * (isLeft ? 1 : -1);
      final vy = -math.sin(angle) * speed;
      final r = _rng.nextDouble();
      final shape = r < 0.25
          ? _Shape.circle
          : r < 0.55
              ? _Shape.ribbon
              : _Shape.rect;

      list.add(
        _Particle(
          x: isLeft ? _rand(0, w * 0.28) : w - _rand(0, w * 0.28),
          y: h - 20 - _rand(0, 50),
          vx: vx,
          vy: vy,
          w: shape == _Shape.ribbon ? _rand(4, 3) : _rand(6, 5),
          h: shape == _Shape.ribbon ? _rand(14, 10) : _rand(6, 6),
          color: _sprinkleColors[i % _sprinkleColors.length],
          gravity: _rand(0.45, 0.25),
          rot: _rand(0, math.pi * 2),
          rs: _rand(-0.18, 0.36),
          wobble: _rand(0, math.pi * 2),
          ws: _rand(0.08, 0.12),
          shape: shape,
        ),
      );
    }
    _particles = list;
  }

  void _step() {
    for (final p in _particles) {
      p.vx *= 0.985;
      p.vy = (p.vy * 0.985) + p.gravity;
      p.wobble += p.ws;
      p.x += p.vx + math.sin(p.wobble) * 0.8;
      p.y += p.vy;
      p.rot += p.rs;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) {
        _lastSize = constraints.biggest;
        if (_particles.isEmpty) return const SizedBox.shrink();
        return IgnorePointer(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, __) => CustomPaint(
              size: constraints.biggest,
              painter: _SprinklesPainter(
                particles: _particles,
                opacity: (1.0 - (_controller.value - 0.7).clamp(0.0, 0.3) / 0.3)
                    .clamp(0.0, 1.0),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SprinklesPainter extends CustomPainter {
  const _SprinklesPainter({
    required this.particles,
    required this.opacity,
  });

  final List<_Particle> particles;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final p in particles) {
      if (p.y > size.height + 30) continue;
      paint.color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(p.rot);
      switch (p.shape) {
        case _Shape.circle:
          canvas.drawCircle(Offset.zero, p.w * 0.5, paint);
        case _Shape.rect:
        case _Shape.ribbon:
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h),
              const Radius.circular(1.5),
            ),
            paint,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SprinklesPainter old) => true;
}
