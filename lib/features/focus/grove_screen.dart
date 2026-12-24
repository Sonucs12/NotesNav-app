import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;

import '../../ui/widgets/ui_spacing.dart';

import 'grove_details.dart';
import 'grove_scene.dart';
import 'grove_state.dart';

class GroveScreen extends StatefulWidget {
  const GroveScreen({super.key, required this.state, required this.onCare, this.growth});
  final ValueNotifier<GroveState> state;
  final Future<void> Function(String) onCare;
  final ValueListenable<int>? growth;

  @override
  State<GroveScreen> createState() => _GroveScreenState();
}

class _GroveScreenState extends State<GroveScreen> {
  final panel = DraggableScrollableController();
  GrovePresentation get presentation => GrovePresentation(widget.state.value,
    projectedMs: widget.growth?.value);
  late final pages = PageController(initialPage: presentation.plots - 1);
  late final plot = ValueNotifier<int>(presentation.plots - 1);
  double? dragStart;
  final caring = ValueNotifier(false);

  @override
  void dispose() {
    panel.dispose();
    pages.dispose();
    plot.dispose();
    caring.dispose();
    super.dispose();
  }

  Future<void> _care(String action) async {
    if (caring.value) return;
    final before = widget.state.value;
    if (action == 'water' ? !before.canWater : !before.canFeed) return;
    caring.value = true;
    try {
      await widget.onCare(action);
    } finally {
      if (mounted) caring.value = false;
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
    body: AnimatedBuilder(
      animation: Listenable.merge([widget.state, widget.growth]),
      builder: (context, _) {
        final current = presentation;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final insets = MediaQuery.paddingOf(context);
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
          final details = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            if (current.plots > 1)
              ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(tooltip: 'Previous plot', onPressed: index > 0 ? () => _move(index - 1) : null,
                    icon: const Icon(Icons.chevron_left)),
                  Text('Plot ${index + 1} of ${current.plots}'),
                  IconButton(tooltip: 'Next plot', onPressed: index + 1 < current.plots ? () => _move(index + 1) : null,
                    icon: const Icon(Icons.chevron_right)),
                ])),
            if (current.plots > 1)
              ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                index < current.plots - 1 ? Center(child: TextButton(
                  onPressed: () => _move(current.plots - 1),
                  child: const Text('Go to growing tree'))) : const SizedBox.shrink()),
            GroveDetails(presentation: current, caring: caring, onCare: _care),
            SizedBox(height: insets.bottom + 16),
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
                      controller: pages, itemCount: current.plots,
                      physics: full ? const NeverScrollableScrollPhysics() : null,
                      onPageChanged: (index) => plot.value = index,
                      itemBuilder: (_, index) {
                        final art = cachedIndex == index && cachedScene != null
                          ? cachedScene! : RepaintBoundary(child: SizedBox(width: width, height: sceneHeight,
                            child: GroveScene(presentation: current, plot: index,
                              canopy: canopy, viewportWidth: box.maxWidth)));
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
                if (full && current.plots > 1)
                  Positioned(top: top, left: 0, right: 0,
                    child: ValueListenableBuilder<int>(valueListenable: plot, builder: (_, index, __) =>
                      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        IconButton.filledTonal(tooltip: 'Earlier trees',
                          onPressed: index > 0 ? () => _move(index - 1) : null,
                          icon: const Icon(Icons.chevron_left)),
                        Text('Plot ${index + 1} of ${current.plots}', style: const TextStyle(color: Colors.white)),
                        IconButton.filledTonal(tooltip: 'Later trees',
                          onPressed: index + 1 < current.plots ? () => _move(index + 1) : null,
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
