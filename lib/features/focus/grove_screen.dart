import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../ui/widgets/ui_spacing.dart';

import 'focus_insights.dart' show usageTime;
import 'focus_tree.dart';
import 'visible_progress.dart';
import '../../ui/screens/guide_screen.dart' show GuideStep;
import 'grove_state.dart';

class GroveScreen extends StatefulWidget {
  const GroveScreen({super.key, required this.state, required this.onCare});
  final ValueNotifier<GroveState> state;
  final Future<void> Function(String) onCare;

  @override
  State<GroveScreen> createState() => _GroveScreenState();
}

class _GroveScreenState extends State<GroveScreen> {
  final panel = DraggableScrollableController();
  late final pages = PageController(initialPage: widget.state.value.plots - 1);
  late final plot = ValueNotifier<int>(widget.state.value.plots - 1);
  double? dragStart;
  bool busy = false;
  String? effect;

  @override
  void dispose() {
    panel.dispose();
    pages.dispose();
    plot.dispose();
    super.dispose();
  }

  Future<void> _care(String action) async {
    if (busy) return;
    busy = true;
    final before = widget.state.value;
    if (action == 'water' ? !before.canWater : !before.canFeed) {
      busy = false;
      return;
    }
    try {
      await widget.onCare(action);
      if (!mounted) return;
      final after = widget.state.value;
      if (before.drops > after.drops || before.feed > after.feed) {
        setState(() => effect = action);
      }
    } finally {
      busy = false;
    }
  }

  void _move(int page) => pages.animateToPage(page,
    duration: const Duration(milliseconds: 300), curve: Curves.easeOut);

  void _snap(double extent) {
    if (panel.isAttached) {
      panel.animateTo(extent, duration: const Duration(milliseconds: 290),
        curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppBar(title: const Text('My grove'), forceMaterialTransparency: true,
      elevation: 0, scrolledUnderElevation: 0, foregroundColor: Colors.white,
      flexibleSpace: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0x6604121c), Colors.transparent]),
      )))),
    body: ValueListenableBuilder<GroveState>(
      valueListenable: widget.state, builder: (context, grove, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final trees = grove.trees;
        final insets = MediaQuery.paddingOf(context);
        Widget heading(String label) => Text(label, textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700));
        return LayoutBuilder(builder: (context, box) {
          final h = box.maxHeight;
          final top = MediaQuery.viewPaddingOf(context).top + kToolbarHeight;
          final low = ((insets.bottom + 44) / h).clamp(.05, .26).toDouble();
          const initial = .5;
          final high = (1 - (top + h * .5) / (2 * h)).clamp(.51, .75).toDouble();
          void step(double start, bool up) {
            _snap(up ? (start < initial - .01 ? initial : high)
                     : (start > initial + .01 ? initial : low));
          }
          void startDrag(DragStartDetails _) => dragStart = panel.size;
          void dragPanel(DragUpdateDetails drag) {
            final start = dragStart;
            if (start == null) return;
            final min = start > initial + .01 ? initial : low;
            final max = start < initial - .01 ? initial : high;
            panel.jumpTo((panel.size - drag.delta.dy / h).clamp(min, max).toDouble());
          }
          void endDrag(DragEndDetails drag) {
            final start = dragStart;
            dragStart = null;
            if (start == null || !panel.isAttached) return;
            final speed = drag.primaryVelocity ?? 0;
            if (speed.abs() < 100 && (start - panel.size).abs() < .035) {
              _snap(start);
              return;
            }
            step(start, speed.abs() > 100 ? speed < 0 : panel.size > start);
          }
          void cancelDrag() {
            // A horizontal pan can cancel the vertical recognizer before it starts.
            final start = dragStart;
            dragStart = null;
            if (start != null) _snap(start);
          }
          final sceneHeight = math.max(1.0, h * (1 - low));
          final canopy = math.max(1.0, h * (1 - initial));
          final width = box.maxWidth * 2.2;
          // Reuse the current plot while the sheet changes the clipping height.
          Widget? cachedScene;
          int? cachedIndex;
          final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (grove.plots > 1)
              ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Previous plot', onPressed: index > 0 ? () => _move(index - 1) : null,
                    icon: const Icon(Icons.chevron_left)),
                  Text('Plot ${index + 1} of ${grove.plots}'),
                  IconButton(tooltip: 'Next plot', onPressed: index + 1 < grove.plots ? () => _move(index + 1) : null,
                    icon: const Icon(Icons.chevron_right)),
                ])),
            Text('${trees == 1 ? '1 tree' : '$trees trees'} · ${grove.status}',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(grove.advice, textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.4, color: colors.onSurfaceVariant)),
            if (trees > 0) ...[
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: _Meter('Health', grove.health, colors.primary, panel)),
                Expanded(child: _Meter('Water', grove.water, const Color(0xff499fd9), panel)),
                Expanded(child: _Meter('Nutrients', grove.nutrients, const Color(0xffcc9741), panel)),
              ]),
              const SizedBox(height: 16),
              Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 4, children: [
                FilledButton.tonalIcon(onPressed: grove.canWater ? () => _care('water') : null,
                  icon: const Icon(Icons.water_drop_outlined), label: Text('Water · ${grove.drops} left')),
                FilledButton.tonalIcon(onPressed: grove.canFeed ? () => _care('feed') : null,
                  icon: const Icon(Icons.grass_rounded), label: Text('Add nutrients · ${grove.feed} left')),
              ]),
            ],
            const Divider(height: 36),
            heading('Social time today'),
            const SizedBox(height: 10),
            if (grove.tracked) ...[
              Text('${grove.points} points', textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: grove.points > 120 ? colors.error : colors.primary)),
              const SizedBox(height: 12),
              VisibleProgress(viewport: panel, value: (grove.points / 120).clamp(0.0, 1.0).toDouble(),
                builder: (_, value, __) => LinearProgressIndicator(value: value,
                  borderRadius: BorderRadius.circular(6),
                  minHeight: 6, color: grove.points > 120 ? colors.error : colors.primary,
                  semanticsLabel: 'Daily social time score')),
              const SizedBox(height: 10),
            ],
            Text(grove.outlook, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
            if (grove.tracked) ...[
              const SizedBox(height: 16),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, name) in ['Instagram', 'Snapchat', 'Facebook', 'Other'].indexed)
                  Expanded(child: _Stat(name, usageTime(grove.social[i]))),
              ]),
            ],
            const Divider(height: 36),
            heading('Lifetime progress'),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _Stat('Focus trees', '${grove.completed}')),
              Expanded(child: _Stat('Low-use trees', '${grove.greenDays}')),
              Expanded(child: _Stat('Ended early', '${grove.unfinished}')),
            ]),
            const Divider(height: 36),
            Text('How your grove grows', textAlign: TextAlign.start,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            const GuideStep(1, 'Plant a tree', 'Finish a focus session to grow one tree. Ending early weakens the leaves.'),
            const SizedBox(height: 14),
            const GuideStep(2, 'Track social time', 'Each minute on Instagram, Snapchat or Facebook counts as **2 points**. '
              'TikTok, X and Reddit count as **1 point** per minute. The daily total rounds up.'),
            const SizedBox(height: 14),
            const GuideStep(3, 'Earn a daily tree', 'Stay at **60 points or less** for a day to earn another tree. '
              'Above **120 points**, leaves dry out once that day. Open Focus Mode to catch up on up to seven days of available history.'),
            const SizedBox(height: 14),
            const GuideStep(4, 'Care for your grove', 'Every tree earns water and nutrients. Use either to restore up to **25 points**.'),
            const SizedBox(height: 14),
            Text('Your grove is saved on this device. Clearing app data or uninstalling removes it.',
              style: theme.textTheme.bodySmall),
            SizedBox(height: insets.bottom + 24),
          ]);
          return Stack(fit: StackFit.expand, children: [
            AnimatedBuilder(animation: panel, builder: (_, __) {
              final fraction = panel.isAttached ? panel.size : initial;
              final full = fraction <= low + .0001;
              final visible = math.max(0.0, h * (1 - fraction));
              return ColoredBox(color: const Color(0xff123443), child: Stack(children: [
                Positioned(left: 0, right: 0, top: 0, height: visible,
                  child: GestureDetector(
                    onVerticalDragStart: startDrag,
                    onVerticalDragUpdate: dragPanel,
                    onVerticalDragEnd: endDrag,
                    onVerticalDragCancel: cancelDrag,
                    child: PageView.builder(
                      controller: pages, itemCount: grove.plots,
                      physics: full ? const NeverScrollableScrollPhysics() : null,
                      onPageChanged: (index) => plot.value = index,
                      itemBuilder: (_, index) {
                        final art = cachedIndex == index && cachedScene != null
                          ? cachedScene! : RepaintBoundary(child: SizedBox(width: width, height: sceneHeight,
                          child: Stack(children: [
                            Positioned.fill(child: CustomPaint(painter: _Meadow(canopy, grove.health))),
                            Positioned(top: 0, left: 0, right: 0, height: canopy,
                              child: FocusTree(viewportWidth: box.maxWidth, skyInset: math.min(top, canopy * .5),
                            key: ValueKey((index, trees, grove.drops, grove.feed, grove.health, effect)),
                            progress: 1, count: grove.inPlot(index), landscape: true,
                            health: grove.health, effect: index == plot.value ? effect : null)),
                          ])));
                        if (index == plot.value) {
                          cachedIndex = index;
                          cachedScene = art;
                        }
                        return ClipRect(child: OverflowBox(
                          alignment: visible >= canopy ? Alignment.topCenter :
                            Alignment(0, -1 + 1.3 * (canopy - visible) / (sceneHeight - visible)),
                          minHeight: sceneHeight, maxHeight: sceneHeight,
                          minWidth: full ? box.maxWidth : width,
                          maxWidth: full ? box.maxWidth : width,
                          child: full ? _Panorama(key: ValueKey((index, box.maxWidth)),
                            offset: (width - box.maxWidth) / 2, child: art) : art));
                      },
                    ),
                  )),
                if (full && grove.plots > 1)
                  Positioned(top: top, left: 0, right: 0,
                    child: ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        IconButton.filledTonal(tooltip: 'Earlier trees',
                          onPressed: index > 0 ? () => _move(index - 1) : null,
                          icon: const Icon(Icons.chevron_left)),
                        Text('Plot ${index + 1} of ${grove.plots}', style: const TextStyle(color: Colors.white)),
                        IconButton.filledTonal(tooltip: 'Later trees',
                          onPressed: index + 1 < grove.plots ? () => _move(index + 1) : null,
                          icon: const Icon(Icons.chevron_right)),
                      ]))),
              ]));
            }),
            DraggableScrollableSheet(
              controller: panel, initialChildSize: initial, minChildSize: low,
              maxChildSize: high, snap: true, snapSizes: const [initial],
              shouldCloseOnMinExtent: false,
              builder: (_, scroll) => Material(color: theme.scaffoldBackgroundColor,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    GestureDetector(key: const ValueKey('grove-handle'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragStart: startDrag,
                      onVerticalDragUpdate: dragPanel,
                      onVerticalDragEnd: endDrag,
                      onVerticalDragCancel: cancelDrag,
                      onTap: () => step(panel.size, panel.size < initial - .01),
                      child: SizedBox(height: 40, child: Center(child: Semantics(
                        button: true, label: 'Toggle grove details',
                        child: Container(width: 42, height: 5, decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6), color: colors.outline))),
                      ))),
                    Expanded(child: SingleChildScrollView(controller: scroll, physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowOuter + UiSpacing.rowInner),
                      child: details)),
                  ])),
            ),
          ]);
        });
      },
    ),
  );
}

// The sheet uncovers the foreground without changing the scale of the trees.
class _Meadow extends CustomPainter {
  const _Meadow(this.top, this.health);
  final double top;
  final int health;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height - top;
    if (h <= 0) return;
    final dry = ((90 - health) / 75).clamp(0.0, 1.0).toDouble();
    final paint = Paint();
    canvas.save();
    canvas.translate(0, top);
    canvas.clipRect(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [
        Color.lerp(const Color(0xff195643), const Color(0xff966b42), dry)!,
        Color.lerp(const Color(0xff0b3936), const Color(0xff634933), dry)!,
      ]).createShader(Rect.fromLTWH(0, 0, w, h)));
    for (var i = 0; i < 140; i++) {
      final x = w * ((i * 73) % 149) / 149;
      final y = h * (.05 + .95 * ((i * 37) % 139) / 139);
      final r = 2 + 5 * y / h;
      paint.color = Color.lerp(const Color(0xff398365), const Color(0xffbe9757), dry)!;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r), paint);
      if (i % 4 == 0 && health > 45) {
        canvas.drawCircle(Offset(x, y - r), r * .45, paint..color =
          i % 8 == 0 ? const Color(0xffffd580) : const Color(0xffffb4a1));
      }
    }
    final stream = Path()..moveTo(0, h * .10)
      ..cubicTo(w * .34, h * .06, w * .85, h * .24, w * .46, h * .52)
      ..cubicTo(w * .21, h * .70, w * .54, h * .87, w, h * .60)
      ..lineTo(w, h * .88)
      ..cubicTo(w * .54, h * 1.12, w * .10, h * .77, w * .40, h * .45)
      ..cubicTo(w * .69, h * .20, w * .27, h * .16, 0, h * .15)..close();
    canvas.drawPath(stream, paint..style = PaintingStyle.stroke..strokeWidth = 7
      ..color = const Color(0x55479678));
    canvas.drawPath(stream, paint..style = PaintingStyle.fill
      ..color = Color.lerp(const Color(0xff348a93), const Color(0xff84775d), dry)!);
    for (var i = 0; i < 5; i++) {
      canvas.drawOval(Rect.fromCenter(center: Offset(w * (.445 + .027 * i), h * (.79 + .011 * i)),
        width: 10 + i * 2.0, height: 2), paint..color = const Color(0x88a4e4d2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Meadow old) => top != old.top || health != old.health;
}

class _Panorama extends StatefulWidget {
  const _Panorama({super.key, required this.offset, required this.child});
  final double offset;
  final Widget child;

  @override
  State<_Panorama> createState() => _PanoramaState();
}

class _PanoramaState extends State<_Panorama> {
  late final scroll = ScrollController(initialScrollOffset: widget.offset, keepScrollOffset: false);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: const ValueKey('grove-panorama'), controller: scroll,
    scrollDirection: Axis.horizontal, child: widget.child,
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(spacing: 4, children: [
    Text(value, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
    Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
  ]);
}

class _Meter extends StatelessWidget {
  const _Meter(this.label, this.amount, this.color, this.viewport);
  final Listenable viewport;
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(spacing: 6, children: [
    SizedBox.square(dimension: 74, child: Stack(alignment: Alignment.center, children: [
      Positioned.fill(child: VisibleProgress(viewport: viewport, value: amount / 100,
        builder: (_, value, __) => CircularProgressIndicator(
          value: value, color: color, strokeWidth: 6, strokeCap: StrokeCap.round,
          backgroundColor: color.withValues(alpha: .15), semanticsLabel: label))),
      FittedBox(child: Text('$amount%', style: Theme.of(context).textTheme.titleSmall)),
    ])),
    Text(label, textAlign: TextAlign.center),
  ]);
}
