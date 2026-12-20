import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../ui/widgets/ui_spacing.dart';

import 'focus_insights.dart' show usageTime;
import 'focus_tree.dart';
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
    appBar: AppBar(title: const Text('My grove'), backgroundColor: Colors.transparent,
      foregroundColor: Colors.white, surfaceTintColor: Colors.transparent),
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
          final high = (1 - top / h).clamp(.55, 1.0).toDouble();
          final initial = (high - .38).clamp(low + .09, high - .07).toDouble();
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
                Expanded(child: _Meter('Health', grove.health, colors.primary)),
                Expanded(child: _Meter('Water', grove.water, const Color(0xff499fd9))),
                Expanded(child: _Meter('Nutrients', grove.nutrients, const Color(0xffcc9741))),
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
              ClipRRect(borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: (grove.points / 120).clamp(0.0, 1.0).toDouble(),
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
            heading('How your grove grows'),
            const SizedBox(height: 12),
            const Text('Instagram, Snapchat and Facebook count twice. TikTok, X and Reddit '
              'count once. One regular minute equals one point, rounded up after adding the day’s usage.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text('Up to 60 points earns a tree when the day ends. Over 120 dries the leaves once that day. '
              'Open Focus Mode to catch up on up to seven days with available history.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text('A completed timer grows a tree. Ending early weakens the leaves. '
              'Each tree earns water and nutrients. Each use restores up to 25 points.',
              textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text('Stored on this device. Clearing app data or uninstalling removes the grove.',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            SizedBox(height: insets.bottom + 24),
          ]);
          return Stack(fit: StackFit.expand, children: [
            AnimatedBuilder(animation: panel, builder: (_, __) {
              final fraction = panel.isAttached ? panel.size : initial;
              final zoom = ((initial - fraction) / (initial - low)).clamp(0.0, 1.0).toDouble();
              final full = zoom > .998;
              final visible = math.max(0.0, h * (1 - fraction) - top);
              return ColoredBox(color: const Color(0xff123443), child: Stack(children: [
                Positioned(left: 0, right: 0, top: top, height: visible,
                  child: GestureDetector(
                    onVerticalDragEnd: (drag) {
                      if ((drag.primaryVelocity ?? 0) < 0 || full) {
                        _snap(initial);
                      } else {
                        _snap(low);
                      }
                    },
                    child: PageView.builder(
                      controller: pages, itemCount: grove.plots,
                      physics: full ? const NeverScrollableScrollPhysics() : null,
                      onPageChanged: (index) => plot.value = index,
                      itemBuilder: (_, index) {
                        final width = box.maxWidth * (1 + zoom * 1.2);
                        final art = SizedBox(width: width, height: visible,
                          child: FocusTree(
                            key: ValueKey((index, trees, grove.drops, grove.feed, grove.health, effect)),
                            progress: 1, count: grove.inPlot(index), landscape: true,
                            health: grove.health, effect: index == plot.value ? effect : null));
                        if (full) return _Panorama(key: ValueKey((index, box.maxWidth)),
                          offset: (width - box.maxWidth) / 2, child: art);
                        return ClipRect(child: OverflowBox(minWidth: width, maxWidth: width, child: art));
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
              maxChildSize: high, snap: true, snapSizes: [initial],
              shouldCloseOnMinExtent: false,
              builder: (_, scroll) => Material(color: theme.scaffoldBackgroundColor,
                child: SingleChildScrollView(controller: scroll, physics: const ClampingScrollPhysics(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    GestureDetector(key: const ValueKey('grove-handle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _snap(panel.size < initial - .01 ? initial : low),
                      child: SizedBox(height: 40, child: Center(child: Semantics(
                        button: true, label: 'Toggle grove details',
                        child: Container(width: 42, height: 5, decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6), color: colors.outline))),
                      ))),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: UiSpacing.rowOuter + UiSpacing.rowInner),
                      child: details),
                  ]))),
            ),
          ]);
        });
      },
    ),
  );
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
  const _Meter(this.label, this.amount, this.color);
  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(spacing: 6, children: [
    SizedBox.square(dimension: 74, child: Stack(alignment: Alignment.center, children: [
      Positioned.fill(child: TweenAnimationBuilder<double>(
        tween: Tween(end: amount / 100), duration: const Duration(milliseconds: 450),
        builder: (_, value, __) => CircularProgressIndicator(
          value: value, color: color, strokeWidth: 6, strokeCap: StrokeCap.round,
          backgroundColor: color.withValues(alpha: .15), semanticsLabel: label))),
      FittedBox(child: Text('$amount%', style: Theme.of(context).textTheme.titleSmall)),
    ])),
    Text(label, textAlign: TextAlign.center),
  ]);
}
