import 'dart:math' as math;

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
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this, duration: const Duration(milliseconds: 3000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  static const _positions = [
    (0.02, 0.10, -0.14),
    (0.70, 0.04, 0.13),
    (0.01, 0.55, 0.10),
    (0.72, 0.57, -0.12),
    (0.38, 0.77, 0.07),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RepaintBoundary(
      child: LayoutBuilder(builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, widget.compact ? 250.0 : 380.0);
        final height = width * (widget.compact ? .72 : .91);
        return Center(
          child: SizedBox(
            width: width,
            height: height,
            child: AnimatedBuilder(
              animation: _motion,
              builder: (context, _) {
                final t = Curves.easeInOut.transform(_motion.value);
                final tile = width * .27;
                final hub = width * .40;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _OrbitPainter(colors.primary, t)),
                    ),
                    Positioned(
                      left: (width - hub) / 2,
                      top: height * .25 + 5 * t,
                      child: Transform.rotate(
                        angle: -.07 + .025 * t,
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
                    for (var i = 0; i < widget.features.length && i < _positions.length; i++)
                      Positioned(
                        left: width * _positions[i].$1,
                        top: height * _positions[i].$2 +
                            (i.isEven ? -6 : 6) * (t - .5),
                        child: Transform.rotate(
                          angle: _positions[i].$3,
                          child: _FeatureTile(feature: widget.features[i], width: tile),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      }),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({required this.feature, required this.width});
  final TourFeature feature;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tint = Color.alphaBlend(feature.color.withValues(alpha: .15), colors.surfaceContainerHigh);
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: feature.color.withValues(alpha: .45)),
        boxShadow: [BoxShadow(color: feature.color.withValues(alpha: .12), blurRadius: 10, offset: const Offset(0, 5))],
      ),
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
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.color, this.motion);
  final Color color;
  final double motion;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .5, size.height * .48);
    final glow = Rect.fromCircle(center: center, radius: size.width * .5);
    canvas.drawRect(Offset.zero & size, Paint()..shader = RadialGradient(
      colors: [color.withValues(alpha: .19), color.withValues(alpha: 0)],
    ).createShader(glow));
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.24);
    final orbit = Rect.fromCenter(center: Offset.zero,
      width: size.width * .92, height: size.height * .48);
    canvas.drawOval(orbit, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color.withValues(alpha: .35));
    canvas.drawArc(orbit, .3 + motion * .5, 1.4, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .8));
    canvas.restore();
    for (final point in [const Offset(.13, .40), const Offset(.88, .35), const Offset(.28, .77), const Offset(.58, .08)]) {
      final x = point.dx * size.width;
      final y = point.dy * size.height;
      final r = 4 + motion * 2;
      final star = Path()
        ..moveTo(x, y-r*2)..lineTo(x+r*.6, y-r*.6)..lineTo(x+r*2,y)
        ..lineTo(x+r*.6,y+r*.6)..lineTo(x,y+r*2)..lineTo(x-r*.6,y+r*.6)
        ..lineTo(x-r*2,y)..lineTo(x-r*.6,y-r*.6)..close();
      canvas.drawPath(star, Paint()..color = color.withValues(alpha: .7));
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.motion != motion;
}
