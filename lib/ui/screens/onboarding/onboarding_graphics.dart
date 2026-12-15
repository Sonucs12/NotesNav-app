import 'dart:math' as math;

import 'package:flutter/gestures.dart' show Velocity;
import 'package:flutter/material.dart';

import '../../widgets/notesnav_logo.dart';

class TourFeature {
  const TourFeature(this.icon, this.label, this.color);
  final IconData icon;
  final String label;
  final Color color;
}

/// Real scalable Flutter vector artwork. No screenshot or raster hero asset.
/// The logo is the existing painter derived from NotesNav's SVG.
class OnboardingGraphics extends StatefulWidget {
  const OnboardingGraphics({
    super.key, required this.features, this.centerIcon, this.compact = false,
  });
  final List<TourFeature> features;
  final IconData? centerIcon;
  final bool compact;

  @override
  State<OnboardingGraphics> createState() => _OnboardingGraphicsState();
}

class _OnboardingGraphicsState extends State<OnboardingGraphics>
    with TickerProviderStateMixin {
  static const _turn = 2 * math.pi;
  static const _tilt = -.24;
  late final AnimationController _entrance = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 1250),
  );
  late final AnimationController _rotation = AnimationController.unbounded(
    vsync: this, animationBehavior: AnimationBehavior.preserve,
  );
  bool _started = false;
  bool _reduceMotion = false;
  Offset? _previous;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _entrance.value = 1;
      _rotation.stop();
    } else if (!_started) {
      _entrance.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _entrance.dispose();
    _rotation.dispose();
    super.dispose();
  }

  // Normalize into the ellipse's own coordinate space. One full drag around
  // its path makes one full turn, regardless of screen size or aspect ratio.
  Offset _rotate(Offset point, double angle) => Offset(
    point.dx * math.cos(angle) - point.dy * math.sin(angle),
    point.dx * math.sin(angle) + point.dy * math.cos(angle),
  );

  Offset _normalizeVector(Offset vector, Rect orbit) {
    final flat = _rotate(vector, -_tilt);
    return Offset(flat.dx * 2 / orbit.width, flat.dy * 2 / orbit.height);
  }

  Offset _normalized(Offset point, Rect orbit) =>
      _normalizeVector(point - orbit.center, orbit);

  void _stopGlide() {
    _rotation.stop();
    _rotation.value %= _turn;
  }

  void _startDrag(Offset position, Rect orbit) {
    _stopGlide();
    _dragging = true;
    _previous = _normalized(position, orbit);
  }

  void _updateDrag(Offset position, Rect orbit) {
    final current = _normalized(position, orbit);
    final previous = _previous;
    _previous = current;
    if (!_dragging || previous == null) return;
    // Crossing the hub is not a half-turn gesture. Ignore that dead zone.
    if (current.distance < .25 || previous.distance < .25) return;
    var delta = math.atan2(current.dy, current.dx) -
        math.atan2(previous.dy, previous.dx);
    if (delta > math.pi) delta -= _turn;
    if (delta < -math.pi) delta += _turn;
    _rotation.value += delta;
  }

  void _endDrag(Velocity velocity, Rect orbit) {
    final point = _previous;
    _previous = null;
    _dragging = false;
    if (_reduceMotion || point == null || point.distance < .25) return;
    final v = _normalizeVector(velocity.pixelsPerSecond, orbit);
    final vx = v.dx;
    final vy = v.dy;
    // The angular component of the actual fling, not the radial component.
    final omega = ((point.dx * vy - point.dy * vx) /
        point.distanceSquared).clamp(-10.0, 10.0).toDouble();
    if (omega.abs() < .12) return;
    final seconds = (.38 + omega.abs() * .12).clamp(.38, 1.58).toDouble();
    // This cubic has initial slope 3 and final slope 0, so this travel
    // begins at the release speed and arrives at a genuine smooth stop.
    _rotation.animateTo(
      _rotation.value + omega * seconds / 3,
      duration: Duration(milliseconds: (seconds * 1000).round()),
      curve: const Cubic(1 / 3, 1, 2 / 3, 1),
    );
  }

  void _cancelDrag() {
    _previous = null;
    _dragging = false;
    _stopGlide();
  }

  double _entry(int index) {
    final delay = index * .055;
    final progress = ((_entrance.value - delay) / .78).clamp(0.0, 1.0).toDouble();
    return Curves.easeInOutCubic.transform(progress);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, widget.compact ? 250.0 : 380.0);
        if (width <= 0) return const SizedBox.shrink();
        final height = width * (widget.compact ? .90 : .98);
        final tile = width * .25;
        final tileHeight = math.max(tile * .88, 60.0);
        final hub = width * (widget.compact ? .30 : .32);
        final center = Offset(width / 2, height / 2);
        final orbit = Rect.fromCenter(
          center: center,
          width: math.max(width - tile - 16, 1.0),
          height: math.max(width * .52, 1.0),
        );
        final count = widget.features.length;
        final directions = [
          Offset(-width * .58, 0),
          Offset(0, -height * .65),
          Offset(width * .58, 0),
          Offset(0, height * .65),
          Offset(-width * .46, height * .42),
        ];
        return Center(
          child: Semantics(
            label: 'Feature illustration',
            hint: 'Drag around the logo to rotate the feature cards',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (_) => _stopGlide(),
              onPanStart: (details) => _startDrag(details.localPosition, orbit),
              onPanUpdate: (details) => _updateDrag(details.localPosition, orbit),
              onPanEnd: (details) => _endDrag(details.velocity, orbit),
              onPanCancel: _cancelDrag,
              child: SizedBox(
                key: const ValueKey('onboarding-orbit'),
                width: width,
                height: height,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_entrance, _rotation]),
                  builder: (context, _) {
                    final hubEntry = Curves.easeInOutCubic.transform(_entrance.value);
                    final order = List<int>.generate(count, (i) => i)
                      ..sort((a, b) => _depth(a, count).compareTo(_depth(b, count)));
                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _OrbitPainter(colors.primary, orbit, _rotation.value, hubEntry, _tilt),
                          ),
                        ),
                        for (final i in order)
                          if (_depth(i, count) < 0)
                            _orbitTile(i, count, orbit, tile, tileHeight,
                                directions[i % directions.length]),
                        Positioned(
                          left: center.dx - hub / 2,
                          top: center.dy - hub / 2,
                          child: Opacity(
                            opacity: hubEntry,
                            child: Transform.scale(
                              scale: .78 + .22 * hubEntry,
                              child: Transform.rotate(
                                angle: -.07,
                                child: Container(
                                  width: hub, height: hub,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(hub * .24),
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft, end: Alignment.bottomRight,
                                      colors: [colors.primaryContainer, colors.surfaceContainerHigh],
                                    ),
                                    border: Border.all(color: colors.primary.withValues(alpha: .75), width: 1.5),
                                    boxShadow: [BoxShadow(
                                      color: colors.primary.withValues(alpha: .26),
                                      blurRadius: 24, spreadRadius: 2,
                                    )],
                                  ),
                                  child: Center(
                                    child: widget.centerIcon == null
                                        ? NotesNavLogo(size: hub * .82)
                                        : Icon(widget.centerIcon, size: hub * .48, color: colors.primary),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        for (final i in order)
                          if (_depth(i, count) >= 0)
                            _orbitTile(i, count, orbit, tile, tileHeight,
                                directions[i % directions.length]),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  double _theta(int index, int count) =>
      -math.pi / 2 - math.pi / count + _turn * index / count + _rotation.value;

  double _depth(int index, int count) => math.sin(_theta(index, count));

  Widget _orbitTile(int index, int count, Rect orbit, double tile,
      double tileHeight, Offset direction) {
    // Evenly spaced cards keep their order and their distance around the hub.
    final theta = _theta(index, count);
    final entry = _entry(index);
    final depth = (math.sin(theta) + 1) / 2;
    final scale = .85 + .15 * depth;
    final position = orbit.center + _rotate(Offset(
      orbit.width / 2 * math.cos(theta),
      orbit.height / 2 * math.sin(theta),
    ), _tilt) + direction * (1 - entry);
    return Positioned(
      key: ValueKey('orbit-position-$index'),
      left: position.dx - tile / 2,
      top: position.dy - tileHeight / 2,
      child: Opacity(
        opacity: entry,
        child: Transform.scale(
          scale: scale * (.94 + .06 * entry),
          child: Transform.rotate(
            angle: .10 * math.cos(theta),
            child: _FeatureTile(
              key: ValueKey('onboarding-feature-$index'),
              feature: widget.features[index], width: tile, height: tileHeight,
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({super.key, required this.feature, required this.width, required this.height});
  final TourFeature feature;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = Color.alphaBlend(feature.color.withValues(alpha: .15), colors.surfaceContainerHigh);
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: feature.color.withValues(alpha: .45)),
        boxShadow: [BoxShadow(color: feature.color.withValues(alpha: .12), blurRadius: 10, offset: const Offset(0, 5))],
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: math.max(width - 12, 1.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Icon(feature.icon, size: width * .32, color: feature.color),
              Text(feature.label, textAlign: TextAlign.center, maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurface, fontWeight: FontWeight.w600, height: 1.2,
                )),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.color, this.orbit, this.angle, this.entrance, this.tilt);
  final Color color;
  final Rect orbit;
  final double angle;
  final double entrance;
  final double tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Rect.fromCircle(center: orbit.center, radius: size.width * .5);
    canvas.drawRect(Offset.zero & size, Paint()..shader = RadialGradient(
      colors: [color.withValues(alpha: .19 * entrance), color.withValues(alpha: 0)],
    ).createShader(glow));
    canvas.save();
    canvas.translate(orbit.center.dx, orbit.center.dy);
    canvas.rotate(tilt);
    final ellipse = orbit.shift(-orbit.center);
    canvas.drawOval(ellipse, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color.withValues(alpha: .35 * entrance));
    canvas.drawArc(ellipse, .3 + angle, 1.4, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .8 * entrance));
    canvas.restore();
    for (final point in [const Offset(.13, .40), const Offset(.88, .35), const Offset(.28, .77), const Offset(.58, .08)]) {
      final x = point.dx * size.width;
      final y = point.dy * size.height;
      final r = 4 + entrance * 2;
      final star = Path()
        ..moveTo(x, y-r*2)..lineTo(x+r*.6, y-r*.6)..lineTo(x+r*2,y)
        ..lineTo(x+r*.6,y+r*.6)..lineTo(x,y+r*2)..lineTo(x-r*.6,y+r*.6)
        ..lineTo(x-r*2,y)..lineTo(x-r*.6,y-r*.6)..close();
      canvas.drawPath(star, Paint()..color = color.withValues(alpha: .7 * entrance));
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.orbit != orbit ||
      oldDelegate.angle != angle || oldDelegate.entrance != entrance || oldDelegate.tilt != tilt;
}
