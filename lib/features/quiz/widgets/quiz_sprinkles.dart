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
    required this.drag,
    required this.terminalVelocity,
    required this.delay,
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
  final double drag;
  final double terminalVelocity;
  final double delay;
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
    this.quantity = 130,
    this.duration = const Duration(milliseconds: 5000),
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
  double _lastElapsed = 0;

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
      _lastElapsed = 0;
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
      final mobile = w < 768;
      final angle = (mobile ? _rand(62, 24) : _rand(35, 45)) * (math.pi / 180);
      final speed = mobile ? _rand(40, 25) * (h / 800).clamp(0.8, 1.3).toDouble() : _rand(20, 25);
      final vx = math.cos(angle) * speed * (isLeft ? 1 : -1);
      final vy = -math.sin(angle) * speed;
      final r = _rng.nextDouble();
      final shape = r < 0.35 ? _Shape.circle : r < 0.8 ? _Shape.rect : _Shape.ribbon;

      list.add(
        _Particle(
          x: isLeft ? _rand(0, w * 0.35) : w - _rand(0, w * 0.35),
          y: h - 20 - _rand(0, 60),
          vx: vx,
          vy: vy,
          w: _rand(6, 7),
          h: _rand(8, 9),
          color: _sprinkleColors[_rng.nextInt(_sprinkleColors.length)],
          gravity: _rand(0.32, 0.14),
          drag: _rand(0.955, 0.015),
          terminalVelocity: _rand(3.5, 2.5),
          delay: _rng.nextInt(3) * 180.0 + _rand(0, 160),
          rot: _rand(0, math.pi * 2),
          rs: _rand(-6, 12) * math.pi / 180,
          wobble: _rand(0, math.pi * 2),
          ws: _rand(0.07, 0.08),
          shape: shape,
        ),
      );
    }
    _particles = list;
  }

  void _step() {
    final elapsed = _controller.value * widget.duration.inMilliseconds;
    final dt = ((elapsed - _lastElapsed) / 16.67).clamp(0.0, 2.0).toDouble();
    _lastElapsed = elapsed;
    for (final p in _particles) {
      if (elapsed < p.delay) continue;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      final drag = math.pow(p.drag, dt).toDouble();
      p.vx *= drag;
      p.vy = math.min(p.vy * drag + p.gravity * dt, p.terminalVelocity).toDouble();
      p.wobble += p.ws * dt;
      p.x += math.sin(p.wobble) * 1.8 * dt;
      p.rot += p.rs * dt;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) {
        _lastSize = constraints.biggest;
        if (_particles.isEmpty) return const SizedBox.shrink();
        return IgnorePointer(child: RepaintBoundary(child: CustomPaint(
          size: constraints.biggest,
          painter: _SprinklesPainter(particles: _particles, animation: _controller,
            duration: widget.duration),
        )));
      },
    );
  }
}

class _SprinklesPainter extends CustomPainter {
  _SprinklesPainter({required this.particles, required this.animation, required this.duration})
      : super(repaint: animation);

  final List<_Particle> particles;
  final Animation<double> animation;
  final Duration duration;

  @override
  void paint(Canvas canvas, Size size) {
    final elapsed = animation.value * duration.inMilliseconds;
    final opacity = (1.0 - (animation.value - 0.65).clamp(0.0, 0.35) / 0.35).clamp(0.0, 1.0).toDouble();
    final paint = Paint()..style = PaintingStyle.fill;
    for (final p in particles) {
      if (elapsed < p.delay || p.y > size.height + 80) continue;
      paint.color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(p.rot);
      canvas.scale(1, math.cos(p.wobble));
      switch (p.shape) {
        case _Shape.circle:
          canvas.drawCircle(Offset.zero, p.w * 0.5, paint);
        case _Shape.ribbon:
          canvas.drawRect(Rect.fromLTWH(-p.w / 2, -p.h, p.w * .75, p.h * 1.5), paint);
        case _Shape.rect:
          canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.w, height: p.h), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SprinklesPainter old) => !identical(old.particles, particles) ||
      old.animation != animation || old.duration != duration;
}
